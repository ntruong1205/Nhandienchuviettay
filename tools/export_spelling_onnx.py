"""Export HierarchicalSC (best_327000.pt) to a mobile-ready INT8 ONNX model
with in-graph softmax/argmax and index-aligned JSON vocabularies.
"""

from __future__ import annotations

import argparse
import json
import os
import sys
import tempfile
import time

import numpy as np
import torch
import torch.nn as nn

TOOLS_DIR = os.path.dirname(os.path.abspath(__file__))
REPO_ROOT = os.path.dirname(TOOLS_DIR)
DEFAULT_SPELL_REPO = os.path.abspath(
    os.path.join(REPO_ROOT, "..", "vietnamese_spell_correction")
)
if os.path.isdir(DEFAULT_SPELL_REPO) and DEFAULT_SPELL_REPO not in sys.path:
    sys.path.insert(0, DEFAULT_SPELL_REPO)

from model import HierarchicalSC  # noqa: E402


class OnnxInferenceWrapper(nn.Module):
    """Wrap HierarchicalSC so softmax and argmax run inside the ONNX graph,
    shrinking FFI output payload from ~23 MB to ~2.3 KB per sentence."""

    def __init__(self, model: HierarchicalSC):
        super().__init__()
        self.model = model

    def forward(self, word_ids: torch.Tensor, char_ids: torch.Tensor):
        det_logits, corr_logits = self.model(word_ids, char_ids)
        err_probs = torch.softmax(det_logits, dim=-1)[..., 1]
        corr_ids = torch.argmax(corr_logits, dim=-1)
        return err_probs, corr_ids


def resolve_checkpoint(checkpoint: str | None = None) -> str:
    if checkpoint and os.path.exists(checkpoint):
        return checkpoint
    candidates = [
        os.path.join(REPO_ROOT, ".superpowers", "best_327000.pt"),
        os.path.join(DEFAULT_SPELL_REPO, "spelling_corr", "best_327000.pt"),
    ]
    for candidate in candidates:
        if os.path.exists(candidate):
            return candidate
    from huggingface_hub import hf_hub_download

    return hf_hub_download(
        repo_id="ANZ-Innovation/spell_correction_v1",
        filename="best_327000.pt",
    )


def _vocab_to_list(vocab) -> list[str]:
    return [vocab.id2word[i] for i in range(len(vocab))]


def export_model(
    checkpoint: str | None = None,
    out_dir: str = "assets/models",
    opset: int = 18,
) -> dict:
    os.makedirs(out_dir, exist_ok=True)
    ckpt_path = resolve_checkpoint(checkpoint)
    model, word_vocab, char_vocab = HierarchicalSC.load(
        ckpt_path, map_location="cpu"
    )
    model.eval()
    wrapper = OnnxInferenceWrapper(model).eval()

    word_vocab_path = os.path.join(out_dir, "word_vocab.json")
    char_vocab_path = os.path.join(out_dir, "char_vocab.json")
    with open(word_vocab_path, "w", encoding="utf-8") as f:
        json.dump(_vocab_to_list(word_vocab), f, ensure_ascii=False)
    with open(char_vocab_path, "w", encoding="utf-8") as f:
        json.dump(_vocab_to_list(char_vocab), f, ensure_ascii=False)

    dummy_w = torch.tensor(
        [[word_vocab["tôi"], word_vocab["đi"], word_vocab["hocj"], word_vocab["."]]],
        dtype=torch.long,
    )
    dummy_c = torch.zeros((1, 4, 4), dtype=torch.long)
    for i, tok in enumerate(["tôi", "đi", "hocj", "."]):
        for j, ch in enumerate(tok):
            dummy_c[0, i, j] = char_vocab[ch]

    int8_path = os.path.join(out_dir, "spelling_best_int8.onnx")

    with tempfile.TemporaryDirectory() as tmpdir:
        fp32_path = os.path.join(tmpdir, "spelling_best_fp32.onnx")
        prev_fastpath = torch.backends.mha.get_fastpath_enabled()
        torch.backends.mha.set_fastpath_enabled(False)
        try:
            dim_w = torch.export.Dim("W", min=1, max=model.max_len)
            dim_c = torch.export.Dim("C", min=1, max=model.config["max_word_len"])
            with torch.no_grad():
                torch.onnx.export(
                    wrapper,
                    (dummy_w, dummy_c),
                    fp32_path,
                    opset_version=opset,
                    do_constant_folding=True,
                    dynamo=True,
                    external_data=False,
                    input_names=["word_ids", "char_ids"],
                    output_names=["err_probs", "corr_ids"],
                    dynamic_shapes={
                        "word_ids": {1: dim_w},
                        "char_ids": {1: dim_w, 2: dim_c},
                    },
                )
        finally:
            torch.backends.mha.set_fastpath_enabled(prev_fastpath)
        fp32_mb = os.path.getsize(fp32_path) / (1024 * 1024)

        from onnxruntime.quantization import QuantType, quantize_dynamic

        quantize_dynamic(
            model_input=fp32_path,
            model_output=int8_path,
            weight_type=QuantType.QUInt8,
            op_types_to_quantize=["MatMul", "Gemm", "Gather"],
        )

    int8_mb = os.path.getsize(int8_path) / (1024 * 1024)

    import onnxruntime as ort

    sess = ort.InferenceSession(int8_path, providers=["CPUExecutionProvider"])
    feed = {
        "word_ids": dummy_w.numpy().astype(np.int64),
        "char_ids": dummy_c.numpy().astype(np.int64),
    }
    with torch.no_grad():
        pt_probs, pt_ids = wrapper(dummy_w, dummy_c)
    ort_probs, ort_ids = sess.run(None, feed)

    max_prob_diff = float(np.max(np.abs(pt_probs.numpy() - ort_probs)))

    # Quick CPU latency measurement (100 runs after warmup)
    for _ in range(5):
        sess.run(None, feed)
    t0 = time.perf_counter()
    for _ in range(100):
        sess.run(None, feed)
    avg_ms = (time.perf_counter() - t0) * 1000.0 / 100.0

    print(
        f"[export] FP32={fp32_mb:.2f} MB -> INT8={int8_mb:.2f} MB | "
        f"max_prob_diff={max_prob_diff:.4f} | cpu_avg={avg_ms:.2f} ms/sent"
    )

    return {
        "onnx_path": int8_path,
        "word_vocab_path": word_vocab_path,
        "char_vocab_path": char_vocab_path,
        "fp32_mb": fp32_mb,
        "int8_mb": int8_mb,
        "max_prob_diff": max_prob_diff,
        "cpu_avg_ms": avg_ms,
        "pt_corr_ids": pt_ids.tolist(),
        "ort_corr_ids": ort_ids.tolist(),
    }


def main():
    parser = argparse.ArgumentParser()
    parser.add_argument("--checkpoint", default=None)
    parser.add_argument("--out-dir", default=os.path.join(REPO_ROOT, "assets", "models"))
    parser.add_argument("--opset", type=int, default=18)
    args = parser.parse_args()
    export_model(checkpoint=args.checkpoint, out_dir=args.out_dir, opset=args.opset)


if __name__ == "__main__":
    main()
