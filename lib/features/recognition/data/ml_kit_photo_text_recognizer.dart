import 'dart:math' as math;
import 'dart:ui';

import 'package:flutter/foundation.dart';
import 'package:google_mlkit_text_recognition/google_mlkit_text_recognition.dart';

import '../domain/photo_text_recognizer.dart';

final class MlKitPhotoTextRecognizer implements PhotoTextRecognizer {
  MlKitPhotoTextRecognizer();

  TextRecognizer? _recognizer;

  TextRecognizer _ensureRecognizer() {
    return _recognizer ??= TextRecognizer(script: TextRecognitionScript.latin);
  }

  @override
  Future<String> recognize(String imagePath) async {
    final input = InputImage.fromFilePath(imagePath);
    final result = await _ensureRecognizer().processImage(input);
    final lines = [
      for (final block in result.blocks)
        for (final line in block.lines)
          (text: line.text, boundingBox: line.boundingBox),
    ];
    final assembled = assembleLines(lines);
    return assembled.isNotEmpty ? assembled : result.text;
  }

  @visibleForTesting
  static String assembleLines(List<({String text, Rect boundingBox})> lines) {
    final items = [
      for (final line in lines)
        if (line.text.trim().isNotEmpty)
          (text: line.text.trim(), box: line.boundingBox),
    ];
    if (items.isEmpty) {
      return '';
    }

    items.sort((a, b) {
      final ay = a.box.top + a.box.height * 0.5;
      final by = b.box.top + b.box.height * 0.5;
      final cmp = ay.compareTo(by);
      return cmp != 0 ? cmp : a.box.left.compareTo(b.box.left);
    });

    final rows = <List<({String text, Rect box})>>[];
    final rowBounds = <({double top, double bottom})>[];

    for (final item in items) {
      var placed = false;
      for (var i = 0; i < rows.length; i++) {
        final bounds = rowBounds[i];
        final overlap =
            math.min(item.box.bottom, bounds.bottom) -
            math.max(item.box.top, bounds.top);
        final minH = math.min(item.box.height, bounds.bottom - bounds.top);
        if (minH > 0 && overlap >= minH * 0.4) {
          rows[i].add(item);
          rowBounds[i] = (
            top: math.min(bounds.top, item.box.top),
            bottom: math.max(bounds.bottom, item.box.bottom),
          );
          placed = true;
          break;
        }
      }
      if (!placed) {
        rows.add([item]);
        rowBounds.add((top: item.box.top, bottom: item.box.bottom));
      }
    }

    final indexedRows = [
      for (var i = 0; i < rows.length; i++)
        (top: rowBounds[i].top, items: rows[i]),
    ]..sort((a, b) => a.top.compareTo(b.top));

    final outLines = <String>[];
    for (final row in indexedRows) {
      row.items.sort((a, b) => a.box.left.compareTo(b.box.left));
      outLines.add(row.items.map((e) => e.text).join(' '));
    }
    return outLines.join('\n');
  }

  Future<void> dispose() async {
    final recognizer = _recognizer;
    _recognizer = null;
    if (recognizer != null) {
      await recognizer.close();
    }
  }
}
