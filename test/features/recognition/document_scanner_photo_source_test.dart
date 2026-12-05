import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:nhandienchuviettay/features/recognition/data/document_scanner_photo_source.dart';
import 'package:nhandienchuviettay/features/recognition/domain/photo_text_recognizer.dart';

void main() {
  test(
    'Normalizes file:// URI returned by Android ML Kit Document Scanner',
    () async {
      final source = DocumentScannerPhotoSource(
        fallback: const _FakeFallback(captured: 'fallback.jpg'),
        scanImages: () async => ['file:///data/user/0/app/cache/page1.jpg'],
      );

      final path = await source.takePhoto();
      expect(path, '/data/user/0/app/cache/page1.jpg');
    },
  );

  test('Returns null when user cancels document scan via null or Operation cancelled exception', () async {
    final fallback = _CountingFallback();
    final nullSource = DocumentScannerPhotoSource(
      fallback: fallback,
      scanImages: () async => null,
    );
    expect(await nullSource.takePhoto(), isNull);
    expect(fallback.takeCalls, 0);

    final cancelExSource = DocumentScannerPhotoSource(
      fallback: fallback,
      scanImages: () async => throw PlatformException(
        code: 'DocumentScanner',
        message: 'Operation cancelled',
      ),
    );
    expect(await cancelExSource.takePhoto(), isNull);
    expect(fallback.takeCalls, 0);
  });

  test(
    'Falls back to ImagePickerPhotoSource on non-cancel PlatformException',
    () async {
      final fallback = _CountingFallback(captured: 'camera_fallback.jpg');
      final source = DocumentScannerPhotoSource(
        fallback: fallback,
        scanImages: () async => throw PlatformException(
          code: 'DocumentScanner',
          message: 'Failed to start document scanner',
        ),
      );

      expect(await source.takePhoto(), 'camera_fallback.jpg');
      expect(fallback.takeCalls, 1);
    },
  );

  test('Delegates recoverPhoto to fallback source', () async {
    final source = DocumentScannerPhotoSource(
      fallback: const _FakeFallback(recovered: 'lost.jpg'),
      scanImages: () async => null,
    );

    expect(await source.recoverPhoto(), 'lost.jpg');
  });
}

final class _FakeFallback implements PhotoSource {
  const _FakeFallback({this.captured, this.recovered});
  final String? captured;
  final String? recovered;
  @override
  Future<String?> takePhoto() async => captured;
  @override
  Future<String?> recoverPhoto() async => recovered;
}

final class _CountingFallback implements PhotoSource {
  _CountingFallback({this.captured});
  final String? captured;
  int takeCalls = 0;
  @override
  Future<String?> takePhoto() async {
    takeCalls++;
    return captured;
  }

  @override
  Future<String?> recoverPhoto() async => null;
}
