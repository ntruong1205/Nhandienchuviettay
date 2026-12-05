import 'package:flutter/foundation.dart';
import 'package:image_picker/image_picker.dart';

import '../domain/photo_text_recognizer.dart';

final class ImagePickerPhotoSource implements PhotoSource {
  final ImagePicker _picker = ImagePicker();

  @override
  Future<String?> takePhoto() async {
    final photo = await _picker.pickImage(source: ImageSource.camera);
    return photo?.path;
  }

  @override
  Future<String?> recoverPhoto() async {
    if (defaultTargetPlatform != TargetPlatform.android) {
      return null;
    }

    final response = await _picker.retrieveLostData();
    final error = response.exception;
    if (error != null) {
      throw error;
    }
    return response.file?.path;
  }
}
