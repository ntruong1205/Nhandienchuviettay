abstract interface class PhotoSource {
  /// Returns the temporary file path, or null if the user cancels.
  Future<String?> takePhoto();

  /// Recovers a photo after Android recreates the activity.
  Future<String?> recoverPhoto();
}

abstract interface class PhotoTextRecognizer {
  Future<String> recognize(String imagePath);
}
