import 'package:flutter/services.dart';
import 'package:google_mlkit_document_scanner/google_mlkit_document_scanner.dart';

import '../domain/photo_text_recognizer.dart';

typedef ScanDocumentFn = Future<List<String>?> Function();

final class DocumentScannerPhotoSource implements PhotoSource {
  DocumentScannerPhotoSource({
    required this.fallback,
    ScanDocumentFn? scanImages,
  }) : _scanImages = scanImages ?? _defaultScanImages;

  final PhotoSource fallback;
  final ScanDocumentFn _scanImages;

  static Future<List<String>?> _defaultScanImages() async {
    final scanner = DocumentScanner(
      options: DocumentScannerOptions(
        documentFormats: const {DocumentFormat.jpeg},
        pageLimit: 1,
        mode: ScannerMode.full,
        isGalleryImport: true,
      ),
    );
    try {
      final result = await scanner.scanDocument();
      return result.images;
    } finally {
      await scanner.close();
    }
  }

  static String normalizeImagePath(String rawPath) {
    final trimmed = rawPath.trim();
    if (trimmed.startsWith('file://')) {
      return Uri.parse(trimmed).toFilePath(windows: false);
    }
    return trimmed;
  }

  @override
  Future<String?> takePhoto() async {
    try {
      final images = await _scanImages();
      if (images == null || images.isEmpty) {
        return null;
      }
      final normalized = normalizeImagePath(images.first);
      return normalized.isEmpty ? null : normalized;
    } on PlatformException catch (e) {
      final msg = '${e.code} ${e.message ?? ''}'.toLowerCase();
      if (msg.contains('cancel')) {
        return null;
      }
      return fallback.takePhoto();
    } catch (_) {
      return fallback.takePhoto();
    }
  }

  @override
  Future<String?> recoverPhoto() => fallback.recoverPhoto();
}
