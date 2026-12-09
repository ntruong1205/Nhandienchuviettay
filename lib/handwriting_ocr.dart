/// Public surface for embedding the handwriting OCR page in another Flutter app.
library;

export 'app/handwriting_app.dart' show HandwritingOcrPage;
export 'app/handwriting_ocr_dependencies.dart' show HandwritingOcrDependencies;
export 'features/recognition/data/ml_kit_photo_text_recognizer.dart'
    show MlKitPhotoTextRecognizer;
export 'features/recognition/data/ocr_pipeline_options.dart'
    show OcrPipelineOptions;
export 'features/recognition/data/vietocr_photo_text_recognizer.dart'
    show VietOcrPhotoTextRecognizer;
export 'features/recognition/domain/photo_text_recognizer.dart'
    show PhotoSource, PhotoTextRecognizer;
export 'features/spelling/domain/spelling_corrector.dart'
    show SpellingCorrector;
