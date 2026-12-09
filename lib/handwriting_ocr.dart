/// Public surface for embedding the handwriting OCR page in another Flutter app.
///
/// [HandwritingOcrPage] does not create a [MaterialApp]. Place it under a
/// [MaterialApp], or under an ancestor that provides [ScaffoldMessenger] and
/// [Theme], because the copy action calls `ScaffoldMessenger.of(context)`.
library;

export 'app/handwriting_app.dart' show HandwritingOcrPage;
export 'app/handwriting_ocr_dependencies.dart' show HandwritingOcrDependencies;
export 'features/live_ocr/domain/live_camera_source.dart'
    show LiveCameraSource, LumaFrame;
export 'features/recognition/data/ml_kit_photo_text_recognizer.dart'
    show MlKitPhotoTextRecognizer;
export 'features/recognition/data/ocr_pipeline_options.dart'
    show OcrPipelineOptions;
export 'features/recognition/data/ocr_timing_metrics.dart'
    show OcrTimingSnapshot;
export 'features/recognition/data/serialized_photo_text_recognizer.dart'
    show SerializedPhotoTextRecognizer;
export 'features/recognition/data/vietocr_onnx_engine.dart'
    show VietOcrOnnxRuntime;
export 'features/recognition/data/vietocr_photo_text_recognizer.dart'
    show OcrMetricsCallback, VietOcrPhotoTextRecognizer;
export 'features/recognition/domain/photo_text_recognizer.dart'
    show PhotoSource, PhotoTextRecognizer;
export 'features/spelling/domain/spelling_corrector.dart'
    show SpellingCorrector, SpellingSuggestion;
export 'features/translation/domain/text_translator.dart'
    show
        TextTranslator,
        TranslationFailed,
        TranslationNeedsModelDownload,
        TranslationOk,
        TranslationResult;
