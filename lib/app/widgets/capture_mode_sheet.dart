// Lỗi đang báo là deprecation của 'package:flutter/material.dart' (cùng kết quả với các file lib, nằm trong cơ sở 16 cảnh báo của analyze).
// ignore: deprecated_member_use
import 'package:flutter/material.dart';

/// Cách lấy chữ từ camera: chụp một ảnh hoặc quét trực tiếp.
enum CaptureMode { capture, live }

/// Mở bảng dưới cùng để chọn cách quét. Trả `null` khi người dùng đóng bảng mà không chọn.
Future<CaptureMode?> showCaptureModeSheet(BuildContext context) {
  // Chỉ nhận một lựa chọn: bảng còn đang đóng (hoạt ảnh) thì chạm thêm không được pop trang bên dưới.
  var chosen = false;
  void choose(BuildContext sheetContext, CaptureMode mode) {
    if (chosen) return;
    chosen = true;
    Navigator.of(sheetContext).pop(mode);
  }

  return showModalBottomSheet<CaptureMode>(
    context: context,
    showDragHandle: true,
    builder: (sheetContext) => SafeArea(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          ListTile(
            leading: const Icon(Icons.photo_camera_outlined),
            title: const Text('Chụp ảnh'),
            subtitle: const Text('Chụp một ảnh rồi nhận dạng và sửa chính tả'),
            onTap: () => choose(sheetContext, CaptureMode.capture),
          ),
          ListTile(
            leading: const Icon(Icons.videocam_outlined),
            title: const Text('Quét trực tiếp'),
            subtitle: const Text('Chĩa camera vào chữ, giữ yên máy để quét'),
            onTap: () => choose(sheetContext, CaptureMode.live),
          ),
        ],
      ),
    ),
  );
}
