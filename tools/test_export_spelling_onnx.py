import json
import os
import sys
import unittest
import numpy as np

TOOLS_DIR = os.path.dirname(os.path.abspath(__file__))
REPO_ROOT = os.path.dirname(TOOLS_DIR)
SPELL_REPO = r"d:\projectcode\vietnamese_spell_correction"
sys.path.insert(0, TOOLS_DIR)
sys.path.insert(0, SPELL_REPO)

from export_spelling_onnx import export_model  # noqa: E402


class TestExportSpellingOnnx(unittest.TestCase):
    def test_exported_int8_model_matches_pytorch_and_meets_size_budget(self):
        out_dir = os.path.join(REPO_ROOT, "assets", "models")
        result = export_model(out_dir=out_dir)

        onnx_path = result["onnx_path"]
        word_vocab_path = result["word_vocab_path"]
        char_vocab_path = result["char_vocab_path"]

        self.assertTrue(os.path.exists(onnx_path))
        size_mb = os.path.getsize(onnx_path) / (1024 * 1024)
        self.assertLess(size_mb, 55.0, f"INT8 model too large: {size_mb:.1f} MB")

        with open(word_vocab_path, encoding="utf-8") as f:
            word_list = json.load(f)
        with open(char_vocab_path, encoding="utf-8") as f:
            char_list = json.load(f)
        self.assertEqual(word_list[0], "<pad>")
        self.assertEqual(word_list[1], "<unk>")
        self.assertEqual(char_list[0], "<pad>")
        self.assertEqual(char_list[1], "<unk>")

        import onnxruntime as ort
        sess = ort.InferenceSession(onnx_path, providers=["CPUExecutionProvider"])
        in_names = [i.name for i in sess.get_inputs()]
        out_names = [o.name for o in sess.get_outputs()]
        self.assertEqual(in_names, ["word_ids", "char_ids"])
        self.assertEqual(out_names, ["err_probs", "corr_ids"])

        # Verify correction on a known noisy Vietnamese sentence
        w2i = {w: i for i, w in enumerate(word_list)}
        c2i = {c: i for i, c in enumerate(char_list)}
        tokens = ["tôi", "đi", "hocj", "."]
        w_ids = np.array([[w2i.get(t, 1) for t in tokens]], dtype=np.int64)
        max_c = max(len(t) for t in tokens)
        c_ids = np.zeros((1, len(tokens), max_c), dtype=np.int64)
        for i, tok in enumerate(tokens):
            for j, ch in enumerate(tok):
                c_ids[0, i, j] = c2i.get(ch, 1)

        err_probs, corr_ids = sess.run(None, {"word_ids": w_ids, "char_ids": c_ids})
        self.assertEqual(err_probs.shape, (1, 4))
        self.assertEqual(corr_ids.shape, (1, 4))
        self.assertGreater(float(err_probs[0, 2]), 0.5)
        self.assertEqual(word_list[int(corr_ids[0, 2])], "học")
        self.assertLess(float(err_probs[0, 0]), 0.5)

        # Verify warmup shape (1, 1, 1) matching FlutterOnnxSpellingRuntime
        ep_warm, ci_warm = sess.run(
            None,
            {
                "word_ids": np.array([[1]], dtype=np.int64),
                "char_ids": np.array([[[1]]], dtype=np.int64),
            },
        )
        self.assertEqual(ep_warm.shape, (1, 1))
        self.assertEqual(ci_warm.shape, (1, 1))

        # Verify dynamic W and C axes on a longer sentence with multiple errors
        tokens2 = ["cơn", "bảo", "dag", "đổ", "bôj", "vào", "đất", "lền", "."]
        w2 = np.array([[w2i.get(t, 1) for t in tokens2]], dtype=np.int64)
        max_c2 = max(len(t) for t in tokens2)
        c2 = np.zeros((1, len(tokens2), max_c2), dtype=np.int64)
        for i, tok in enumerate(tokens2):
            for j, ch in enumerate(tok):
                c2[0, i, j] = c2i.get(ch, 1)
        ep2, ci2 = sess.run(None, {"word_ids": w2, "char_ids": c2})
        self.assertEqual(ep2.shape, (1, 9))
        self.assertEqual(ci2.shape, (1, 9))
        self.assertGreater(float(ep2[0, 1]), 0.5)
        self.assertEqual(word_list[int(ci2[0, 1])], "bão")
        self.assertGreater(float(ep2[0, 4]), 0.5)


if __name__ == "__main__":
    unittest.main()
