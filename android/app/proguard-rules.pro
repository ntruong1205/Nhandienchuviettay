# Preserve ONNX Runtime Java/JNI bindings used by flutter_onnxruntime
-keep class ai.onnxruntime.** { *; }

# Suppress R8 warnings for optional ML Kit text scripts (CJK/Devanagari) not bundled
-dontwarn com.google.mlkit.vision.text.**
