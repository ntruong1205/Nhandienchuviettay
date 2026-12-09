import 'dart:math' as math;
import 'dart:typed_data';

import 'package:image/image.dart' as img;

final class LineBox {
  const LineBox({
    required this.left,
    required this.top,
    required this.right,
    required this.bottom,
  });

  final int left;
  final int top;
  final int right;
  final int bottom;

  int get width => right - left;
  int get height => bottom - top;

  LineBox clampTo(int maxWidth, int maxHeight) {
    final l = left.clamp(0, maxWidth);
    final t = top.clamp(0, maxHeight);
    final r = right.clamp(l, maxWidth);
    final b = bottom.clamp(t, maxHeight);
    return LineBox(left: l, top: t, right: r, bottom: b);
  }

  @override
  bool operator ==(Object other) {
    return other is LineBox &&
        other.left == left &&
        other.top == top &&
        other.right == right &&
        other.bottom == bottom;
  }

  @override
  int get hashCode => Object.hash(left, top, right, bottom);

  @override
  String toString() => 'LineBox($left, $top, $right, $bottom)';
}

final class PreprocessedPage {
  const PreprocessedPage({
    required this.detInput,
    required this.cleanDark,
    required this.detWidth,
    required this.detHeight,
    required this.workRgb,
    required this.workWidth,
    required this.workHeight,
  });

  /// NCHW `[1, 3, detHeight, detWidth]` ImageNet-normalized tensor for DBNet.
  final Float32List detInput;

  /// Grid-suppressed darkness `[detHeight * detWidth]` in `[0..255]`.
  final Float32List cleanDark;

  final int detWidth;
  final int detHeight;

  /// Original un-suppressed RGB bytes `[workHeight * workWidth * 3]` for VietOCR crops.
  final Uint8List workRgb;

  final int workWidth;
  final int workHeight;
}

abstract final class HandwritingImagePreprocessor {
  static const int _maxWorkSide = 1280;
  static const int _maxDetSide = 960;
  static const int _bgRadius = 24;
  static const int _lineRadius = 35;

  static PreprocessedPage? preprocess(Uint8List imageBytes) {
    final decoded = img.decodeImage(imageBytes);
    if (decoded == null || decoded.width <= 0 || decoded.height <= 0) {
      return null;
    }

    final oriented = img.bakeOrientation(decoded);
    final orientedRgb = _extractRgbBytes(oriented);
    final origW = oriented.width;
    final origH = oriented.height;
    final largest = math.max(origW, origH);

    late final Uint8List workRgb;
    late final int workW;
    late final int workH;
    if (largest <= _maxWorkSide) {
      workW = origW;
      workH = origH;
      workRgb = orientedRgb;
    } else {
      final scale = _maxWorkSide / largest;
      workW = math.max(1, (origW * scale).round());
      workH = math.max(1, (origH * scale).round());
      workRgb = _resizeRgbAntialiasedBicubic(
        srcRgb: orientedRgb,
        srcWidth: origW,
        srcHeight: origH,
        dstWidth: workW,
        dstHeight: workH,
      );
    }

    final detRatio = math.min(1.0, _maxDetSide / math.max(workW, workH));
    final detW = math.max(32, ((workW * detRatio) / 32.0).round() * 32);
    final detH = math.max(32, ((workH * detRatio) / 32.0).round() * 32);

    final detRgb = (detW == workW && detH == workH)
        ? workRgb
        : _resizeRgbAntialiasedBicubic(
            srcRgb: workRgb,
            srcWidth: workW,
            srcHeight: workH,
            dstWidth: detW,
            dstHeight: detH,
          );

    final count = detW * detH;
    final gray = Float32List(count);
    for (var i = 0; i < count; i++) {
      final base = i * 3;
      gray[i] =
          0.299 * detRgb[base] +
          0.587 * detRgb[base + 1] +
          0.114 * detRgb[base + 2];
    }

    final cleanDark = suppressGridAndNoise(gray, detW, detH);
    final detInput = _buildDetInput(cleanDark, detW, detH);

    return PreprocessedPage(
      detInput: detInput,
      cleanDark: cleanDark,
      detWidth: detW,
      detHeight: detH,
      workRgb: workRgb,
      workWidth: workW,
      workHeight: workH,
    );
  }

  static Float32List suppressGridAndNoise(
    Float32List gray,
    int width,
    int height,
  ) {
    final count = width * height;
    final tmp = Float32List(count);
    final bg = Float32List(count);

    // Separable O(W*H) local background estimation (radius = 24, window = 49).
    const bgDiv = 49.0;
    _boxSumHorizontal(gray, tmp, width, height, _bgRadius, scale: 1.0 / bgDiv);
    _boxSumVertical(tmp, bg, width, height, _bgRadius, scale: 1.0 / bgDiv);

    final dark = Float32List(count);
    for (var i = 0; i < count; i++) {
      final d = bg[i] - gray[i];
      dark[i] = d > 0.0 ? d : 0.0;
    }

    // Horizontal grid estimation: 5-row vertical max -> 71px horizontal sliding sum.
    final dHMax = Float32List(count);
    final hMask = Float32List(count);
    final hProd = Float32List(count);
    for (var y = 0; y < height; y++) {
      final y0 = math.max(0, y - 2);
      final y1 = math.min(height - 1, y + 2);
      final rowOff = y * width;
      for (var x = 0; x < width; x++) {
        var m = 0.0;
        for (var yy = y0; yy <= y1; yy++) {
          final v = dark[yy * width + x];
          if (v > m) m = v;
        }
        final idx = rowOff + x;
        dHMax[idx] = m;
        if (m > 18.0) {
          hMask[idx] = 1.0;
          hProd[idx] = m;
        }
      }
    }
    final hCnt = Float32List(count);
    final hSum = Float32List(count);
    _boxSumHorizontal(hMask, hCnt, width, height, _lineRadius);
    _boxSumHorizontal(hProd, hSum, width, height, _lineRadius);

    // Vertical grid estimation: 5-col horizontal max -> 71px vertical sliding sum.
    final dVMax = Float32List(count);
    final vMask = Float32List(count);
    final vProd = Float32List(count);
    for (var y = 0; y < height; y++) {
      final rowOff = y * width;
      for (var x = 0; x < width; x++) {
        final x0 = math.max(0, x - 2);
        final x1 = math.min(width - 1, x + 2);
        var m = 0.0;
        for (var xx = x0; xx <= x1; xx++) {
          final v = dark[rowOff + xx];
          if (v > m) m = v;
        }
        final idx = rowOff + x;
        dVMax[idx] = m;
        if (m > 18.0) {
          vMask[idx] = 1.0;
          vProd[idx] = m;
        }
      }
    }
    final vCnt = Float32List(count);
    final vSum = Float32List(count);
    _boxSumVertical(vMask, vCnt, width, height, _lineRadius);
    _boxSumVertical(vProd, vSum, width, height, _lineRadius);

    // Subtract grid map and prepare 3x3 despeckle mask.
    final noGrid = Float32List(count);
    final nbMask = Float32List(count);
    for (var i = 0; i < count; i++) {
      final hLine = hCnt[i] >= 48.0 ? hSum[i] / hCnt[i] : 0.0;
      final vLine = vCnt[i] >= 48.0 ? vSum[i] / vCnt[i] : 0.0;
      final grid = hLine > vLine ? hLine : vLine;
      final ng = dark[i] - grid * 1.15;
      if (ng > 0.0) {
        noGrid[i] = ng;
        if (ng > 20.0) {
          nbMask[i] = 1.0;
        }
      }
    }

    final nbTmp = Float32List(count);
    final nbCnt = Float32List(count);
    _boxSumHorizontal(nbMask, nbTmp, width, height, 1);
    _boxSumVertical(nbTmp, nbCnt, width, height, 1);

    final cleanDark = Float32List(count);
    for (var i = 0; i < count; i++) {
      if (nbCnt[i] >= 5.0 || noGrid[i] > 130.0) {
        cleanDark[i] = noGrid[i];
      }
    }
    return cleanDark;
  }

  static List<LineBox> extractLineBoxes({
    required Float32List probMap,
    required int detWidth,
    required int detHeight,
    required Float32List cleanDark,
    required int workWidth,
    required int workHeight,
    int maxLines = 40,
  }) {
    final total = detWidth * detHeight;
    if (probMap.length < total || cleanDark.length < total || maxLines <= 0) {
      return const [];
    }

    final visited = Uint8List(total);
    final queue = Int32List(total);
    final rawBoxes = <({double x0, double y0, double x1, double y1})>[];

    for (var start = 0; start < total; start++) {
      if (visited[start] != 0 || probMap[start] <= 0.3) {
        continue;
      }
      var head = 0;
      var tail = 0;
      queue[tail++] = start;
      visited[start] = 1;

      final sy = start ~/ detWidth;
      final sx = start - sy * detWidth;
      var minX = sx;
      var maxX = sx;
      var minY = sy;
      var maxY = sy;
      var area = 0;
      var scoreSum = 0.0;

      while (head < tail) {
        final cur = queue[head++];
        final cy = cur ~/ detWidth;
        final cx = cur - cy * detWidth;
        area++;
        scoreSum += probMap[cur];
        if (cx < minX) minX = cx;
        if (cx > maxX) maxX = cx;
        if (cy < minY) minY = cy;
        if (cy > maxY) maxY = cy;

        if (cy > 0) {
          final up = cur - detWidth;
          if (visited[up] == 0 && probMap[up] > 0.3) {
            visited[up] = 1;
            queue[tail++] = up;
          }
        }
        if (cy + 1 < detHeight) {
          final down = cur + detWidth;
          if (visited[down] == 0 && probMap[down] > 0.3) {
            visited[down] = 1;
            queue[tail++] = down;
          }
        }
        if (cx > 0) {
          final left = cur - 1;
          if (visited[left] == 0 && probMap[left] > 0.3) {
            visited[left] = 1;
            queue[tail++] = left;
          }
        }
        if (cx + 1 < detWidth) {
          final right = cur + 1;
          if (visited[right] == 0 && probMap[right] > 0.3) {
            visited[right] = 1;
            queue[tail++] = right;
          }
        }
      }

      final meanScore = scoreSum / area;
      final bw = maxX - minX + 1;
      final bh = maxY - minY + 1;
      if (meanScore < 0.5 || math.min(bw, bh) < 4 || area < 20) {
        continue;
      }

      final d = (bw * bh) * 1.7 / (2.0 * (bw + bh));
      rawBoxes.add((
        x0: math.max(0.0, minX - d),
        y0: math.max(0.0, minY - d * 1.25),
        x1: math.min(detWidth.toDouble(), maxX + 1 + d),
        y1: math.min(detHeight.toDouble(), maxY + 1 + d * 1.25),
      ));
    }

    if (rawBoxes.isEmpty) {
      return _singleLineFallback(
        cleanDark: cleanDark,
        detWidth: detWidth,
        detHeight: detHeight,
        workWidth: workWidth,
        workHeight: workHeight,
      );
    }

    rawBoxes.sort((a, b) {
      final ay = (a.y0 + a.y1) * 0.5;
      final by = (b.y0 + b.y1) * 0.5;
      final cmp = ay.compareTo(by);
      return cmp != 0 ? cmp : a.x0.compareTo(b.x0);
    });

    final merged = <({double x0, double y0, double x1, double y1})>[];
    for (final box in rawBoxes) {
      var placed = false;
      for (var i = 0; i < merged.length; i++) {
        final m = merged[i];
        final overlapY = math.min(box.y1, m.y1) - math.max(box.y0, m.y0);
        final minH = math.min(box.y1 - box.y0, m.y1 - m.y0);
        if (minH > 0 && overlapY >= minH * 0.35) {
          merged[i] = (
            x0: math.min(m.x0, box.x0),
            y0: math.min(m.y0, box.y0),
            x1: math.max(m.x1, box.x1),
            y1: math.max(m.y1, box.y1),
          );
          placed = true;
          break;
        }
      }
      if (!placed) {
        merged.add(box);
      }
    }

    merged.sort((a, b) => a.y0.compareTo(b.y0));

    final scaleX = workWidth / detWidth;
    final scaleY = workHeight / detHeight;
    final colInk = Int32List(detWidth);
    final finalBoxes = <LineBox>[];

    for (final m in merged) {
      final lh = math.max(12.0, m.y1 - m.y0);
      var cy0 = math.max(0, (m.y0 - lh * 0.40).round());
      var cy1 = math.min(detHeight, (m.y1 + lh * 0.40).round());

      colInk.fillRange(0, detWidth, 0);
      for (var y = cy0; y < cy1; y++) {
        final rowOff = y * detWidth;
        for (var x = 0; x < detWidth; x++) {
          if (cleanDark[rowOff + x] > 35.0) {
            colInk[x]++;
          }
        }
      }

      final maxGap = math.max(20, (lh * 1.8).round());
      var nx0 = m.x0.round().clamp(0, detWidth);
      var gap = 0;
      for (var x = nx0 - 1; x >= 0; x--) {
        if (colInk[x] >= 3) {
          nx0 = x;
          gap = 0;
        } else {
          gap++;
          if (gap > maxGap) break;
        }
      }

      var nx1 = m.x1.round().clamp(0, detWidth);
      gap = 0;
      for (var x = nx1; x < detWidth; x++) {
        if (colInk[x] >= 3) {
          nx1 = x + 1;
          gap = 0;
        } else {
          gap++;
          if (gap > maxGap) break;
        }
      }

      var ty0 = -1;
      var ty1 = -1;
      for (var y = cy0; y < cy1; y++) {
        final rowOff = y * detWidth;
        var rowCount = 0;
        for (var x = nx0; x < nx1; x++) {
          if (cleanDark[rowOff + x] > 35.0) {
            rowCount++;
            if (rowCount >= 2) break;
          }
        }
        if (rowCount >= 2) {
          if (ty0 == -1) ty0 = y;
          ty1 = y + 1;
        }
      }

      if (ty0 != -1 && ty1 > ty0) {
        final tlh = math.max(12, ty1 - ty0);
        final vPad = math.max(4, (tlh * 0.14).round());
        cy0 = math.max(0, ty0 - vPad);
        cy1 = math.min(detHeight, ty1 + vPad);
      }

      final hPad = math.max(6, (lh * 0.25).round());
      nx0 = math.max(0, nx0 - hPad);
      nx1 = math.min(detWidth, nx1 + hPad);

      final box = LineBox(
        left: (nx0 * scaleX).round(),
        top: (cy0 * scaleY).round(),
        right: (nx1 * scaleX).round(),
        bottom: (cy1 * scaleY).round(),
      ).clampTo(workWidth, workHeight);

      if (box.width >= 8 && box.height >= 8) {
        finalBoxes.add(box);
      }
    }

    return _suppressContainedBoxes(finalBoxes, maxLines);
  }

  static List<LineBox> _suppressContainedBoxes(
    List<LineBox> boxes,
    int maxLines,
  ) {
    if (boxes.isEmpty || maxLines <= 0) {
      return const [];
    }
    final byAreaDesc = List<LineBox>.from(boxes)
      ..sort((a, b) => (b.width * b.height).compareTo(a.width * a.height));

    final kept = <LineBox>[];
    for (final candidate in byAreaDesc) {
      final candidateArea = candidate.width * candidate.height;
      var contained = false;
      for (final parent in kept) {
        final interW = math.max(
          0,
          math.min(parent.right, candidate.right) -
              math.max(parent.left, candidate.left),
        );
        final interH = math.max(
          0,
          math.min(parent.bottom, candidate.bottom) -
              math.max(parent.top, candidate.top),
        );
        final interArea = interW * interH;
        if (interArea >= 0.70 * candidateArea) {
          contained = true;
          break;
        }
      }
      if (!contained) {
        kept.add(candidate);
      }
    }

    kept.sort((a, b) {
      final cmp = a.top.compareTo(b.top);
      return cmp != 0 ? cmp : a.left.compareTo(b.left);
    });
    return kept.length > maxLines ? kept.sublist(0, maxLines) : kept;
  }

  /// Mirrors `split_wide_boxes` in tools/ocr_benchmark_runner.py.
  ///
  /// A box with width > maxAspect * height is cut at a blank column (no ink in
  /// the box's full height) inside a blank run of at least 0.6 * height columns,
  /// nearest to the ideal equal division point. Each piece is at least
  /// 2 * height wide, so tiny pieces (dots, single strokes) are never produced.
  /// Pieces keep the box's top and bottom. Boxes that cannot be cut are kept
  /// whole. maxAspect <= 0 is off.
  static List<LineBox> splitWideBoxes({
    required List<LineBox> boxes,
    required Float32List cleanDark,
    required int detWidth,
    required int detHeight,
    required int workWidth,
    required int workHeight,
    required int maxAspect,
  }) {
    if (maxAspect <= 0) {
      return List<LineBox>.of(boxes);
    }
    final out = <LineBox>[];
    for (final box in boxes) {
      if (box.width <= maxAspect * box.height) {
        out.add(box);
        continue;
      }
      final r0 = (box.top * detHeight) ~/ workHeight;
      final r1 = math.min(
        detHeight,
        math.max(
          r0 + 1,
          (box.bottom * detHeight + workHeight - 1) ~/ workHeight,
        ),
      );
      final colInk = List<bool>.filled(detWidth, false);
      for (var y = r0; y < r1; y++) {
        final rowOff = y * detWidth;
        for (var x = 0; x < detWidth; x++) {
          if (cleanDark[rowOff + x] > 35.0) {
            colInk[x] = true;
          }
        }
      }
      bool blank(int x) =>
          !colInk[math.min(detWidth - 1, (x * detWidth) ~/ workWidth)];
      out.addAll(_splitBoxAtGaps(box, blank, maxAspect));
    }
    return out;
  }

  static const int _minPieceAspect = 2;

  static List<LineBox> _splitBoxAtGaps(
    LineBox box,
    bool Function(int x) blank,
    int maxAspect,
  ) {
    final h = box.height;
    final w = box.width;
    if (h <= 0 || w <= maxAspect * h) {
      return [box];
    }
    final d = maxAspect * h;
    final n = (w + d - 1) ~/ d;
    final ideal = box.left + w ~/ n;
    final lo = box.left + 1;
    final hi = box.right - 1;
    final minPiece = _minPieceAspect * h;
    final cutLo = box.left + minPiece;
    final cutHi = box.right - minPiece;
    int? bestCut;
    var bestDist = 0;
    int? runStart;
    for (var x = lo; x <= hi + 1; x++) {
      final isBlank = x <= hi && blank(x);
      if (isBlank && runStart == null) {
        runStart = x;
      } else if (!isBlank && runStart != null) {
        final runEnd = x - 1;
        final a = math.max(runStart, cutLo);
        final b = math.min(runEnd, cutHi);
        if ((runEnd - runStart + 1) * 5 >= 3 * h && a <= b) {
          final cut = math.min(math.max(ideal, a), b);
          final dist = (cut - ideal).abs();
          if (bestCut == null || dist < bestDist) {
            bestCut = cut;
            bestDist = dist;
          }
        }
        runStart = null;
      }
    }
    final cut = bestCut;
    if (cut == null) {
      return [box];
    }
    return [
      ..._splitBoxAtGaps(
        LineBox(left: box.left, top: box.top, right: cut, bottom: box.bottom),
        blank,
        maxAspect,
      ),
      ..._splitBoxAtGaps(
        LineBox(left: cut, top: box.top, right: box.right, bottom: box.bottom),
        blank,
        maxAspect,
      ),
    ];
  }

  static ({Float32List tensor, int width}) prepareLineTensor({
    required Uint8List workRgb,
    required int workWidth,
    required int workHeight,
    required LineBox box,
  }) {
    final clamped = box.clampTo(workWidth, workHeight);
    final cropW = math.max(1, clamped.width);
    final cropH = math.max(1, clamped.height);

    const targetH = 32;
    final targetW = (32.0 * cropW / cropH).round().clamp(32, 1024);
    final resizedRgb = _resizeRgbAntialiasedBicubic(
      srcRgb: workRgb,
      srcWidth: workWidth,
      srcHeight: workHeight,
      dstWidth: targetW,
      dstHeight: targetH,
      cropLeft: clamped.left,
      cropTop: clamped.top,
      cropWidth: cropW,
      cropHeight: cropH,
    );

    final planeSize = targetH * targetW;
    final tensor = Float32List(3 * planeSize);
    for (var i = 0; i < planeSize; i++) {
      final base = i * 3;
      tensor[i] = resizedRgb[base] / 255.0;
      tensor[planeSize + i] = resizedRgb[base + 1] / 255.0;
      tensor[2 * planeSize + i] = resizedRgb[base + 2] / 255.0;
    }

    return (tensor: tensor, width: targetW);
  }

  static List<LineBox> _singleLineFallback({
    required Float32List cleanDark,
    required int detWidth,
    required int detHeight,
    required int workWidth,
    required int workHeight,
  }) {
    if (workWidth / workHeight < 2.2) {
      return const [];
    }
    var minX = detWidth;
    var maxX = -1;
    var minY = detHeight;
    var maxY = -1;
    var inkCount = 0;

    for (var y = 0; y < detHeight; y++) {
      final rowOff = y * detWidth;
      for (var x = 0; x < detWidth; x++) {
        if (cleanDark[rowOff + x] > 35.0) {
          inkCount++;
          if (x < minX) minX = x;
          if (x > maxX) maxX = x;
          if (y < minY) minY = y;
          if (y > maxY) maxY = y;
        }
      }
    }

    if (inkCount < 40 || maxX <= minX || maxY <= minY) {
      return const [];
    }

    final bw = maxX - minX + 1;
    final bh = maxY - minY + 1;
    final padX = math.max(6, (bw * 0.05).round());
    final padY = math.max(4, (bh * 0.12).round());
    final scaleX = workWidth / detWidth;
    final scaleY = workHeight / detHeight;

    final box = LineBox(
      left: ((minX - padX) * scaleX).round(),
      top: ((minY - padY) * scaleY).round(),
      right: ((maxX + 1 + padX) * scaleX).round(),
      bottom: ((maxY + 1 + padY) * scaleY).round(),
    ).clampTo(workWidth, workHeight);

    return box.width >= 8 && box.height >= 8 ? [box] : const [];
  }

  static ({
    Int32List starts,
    Int32List counts,
    Int32List offsets,
    Float32List weights,
  })
  _buildBicubicKernelTable(int srcLen, int dstLen) {
    final scale = srcLen / dstLen;
    final fscale = math.max(1.0, scale);
    final support = 2.0 * fscale;
    final starts = Int32List(dstLen);
    final counts = Int32List(dstLen);
    final offsets = Int32List(dstLen);

    var totalTaps = 0;
    for (var i = 0; i < dstLen; i++) {
      final center = (i + 0.5) * scale;
      final left = math.max(0, (center - support).floor());
      final right = math.min(srcLen, (center + support).ceil());
      final count = math.max(1, right - left);
      starts[i] = math.min(left, srcLen - 1);
      counts[i] = count;
      offsets[i] = totalTaps;
      totalTaps += count;
    }

    final weights = Float32List(totalTaps);
    for (var i = 0; i < dstLen; i++) {
      final center = (i + 0.5) * scale;
      final start = starts[i];
      final count = counts[i];
      final off = offsets[i];
      var wSum = 0.0;
      for (var k = 0; k < count; k++) {
        final x = ((start + k + 0.5) - center) / fscale;
        final ax = x < 0 ? -x : x;
        final double w;
        if (ax < 1.0) {
          w = (1.5 * ax - 2.5) * ax * ax + 1.0;
        } else if (ax < 2.0) {
          w = ((-0.5 * ax + 2.5) * ax - 4.0) * ax + 2.0;
        } else {
          w = 0.0;
        }
        weights[off + k] = w;
        wSum += w;
      }
      if (wSum > 0.0) {
        final inv = 1.0 / wSum;
        for (var k = 0; k < count; k++) {
          weights[off + k] *= inv;
        }
      } else {
        weights[off] = 1.0;
      }
    }

    return (starts: starts, counts: counts, offsets: offsets, weights: weights);
  }

  /// Separable anti-aliased Bicubic resampling (Keys a=-0.5) matching Pillow.
  static Uint8List _resizeRgbAntialiasedBicubic({
    required Uint8List srcRgb,
    required int srcWidth,
    required int srcHeight,
    required int dstWidth,
    required int dstHeight,
    int cropLeft = 0,
    int cropTop = 0,
    int? cropWidth,
    int? cropHeight,
  }) {
    final cw = cropWidth ?? (srcWidth - cropLeft);
    final ch = cropHeight ?? (srcHeight - cropTop);
    if (cw == dstWidth && ch == dstHeight) {
      if (cropLeft == 0 && cropTop == 0 && cw == srcWidth && ch == srcHeight) {
        return srcRgb;
      }
      final copy = Uint8List(cw * ch * 3);
      for (var y = 0; y < ch; y++) {
        final srcStart = ((cropTop + y) * srcWidth + cropLeft) * 3;
        copy.setRange(y * cw * 3, (y + 1) * cw * 3, srcRgb, srcStart);
      }
      return copy;
    }

    final kx = _buildBicubicKernelTable(cw, dstWidth);
    final ky = _buildBicubicKernelTable(ch, dstHeight);

    final tmp = Float32List(ch * dstWidth * 3);
    for (var y = 0; y < ch; y++) {
      final srcRowBase = ((cropTop + y) * srcWidth + cropLeft) * 3;
      final tmpRowBase = y * dstWidth * 3;
      for (var dx = 0; dx < dstWidth; dx++) {
        final sx0 = kx.starts[dx];
        final cnt = kx.counts[dx];
        final wOff = kx.offsets[dx];
        var r = 0.0;
        var g = 0.0;
        var b = 0.0;
        for (var k = 0; k < cnt; k++) {
          final w = kx.weights[wOff + k];
          final pBase = srcRowBase + (sx0 + k) * 3;
          r += srcRgb[pBase] * w;
          g += srcRgb[pBase + 1] * w;
          b += srcRgb[pBase + 2] * w;
        }
        final outBase = tmpRowBase + dx * 3;
        tmp[outBase] = r;
        tmp[outBase + 1] = g;
        tmp[outBase + 2] = b;
      }
    }

    final out = Uint8List(dstHeight * dstWidth * 3);
    final rowStride = dstWidth * 3;
    for (var dy = 0; dy < dstHeight; dy++) {
      final sy0 = ky.starts[dy];
      final cnt = ky.counts[dy];
      final wOff = ky.offsets[dy];
      final outRowBase = dy * rowStride;
      for (var dx = 0; dx < dstWidth; dx++) {
        final colBase = dx * 3;
        var r = 0.0;
        var g = 0.0;
        var b = 0.0;
        for (var k = 0; k < cnt; k++) {
          final w = ky.weights[wOff + k];
          final tBase = (sy0 + k) * rowStride + colBase;
          r += tmp[tBase] * w;
          g += tmp[tBase + 1] * w;
          b += tmp[tBase + 2] * w;
        }
        final outBase = outRowBase + colBase;
        out[outBase] = r.round().clamp(0, 255);
        out[outBase + 1] = g.round().clamp(0, 255);
        out[outBase + 2] = b.round().clamp(0, 255);
      }
    }

    return out;
  }

  static Uint8List _extractRgbBytes(img.Image image) {
    final w = image.width;
    final h = image.height;
    final bytes = Uint8List(w * h * 3);
    var offset = 0;
    for (var y = 0; y < h; y++) {
      for (var x = 0; x < w; x++) {
        final px = image.getPixel(x, y);
        bytes[offset++] = px.r.toInt().clamp(0, 255);
        bytes[offset++] = px.g.toInt().clamp(0, 255);
        bytes[offset++] = px.b.toInt().clamp(0, 255);
      }
    }
    return bytes;
  }

  static Float32List _buildDetInput(
    Float32List cleanDark,
    int width,
    int height,
  ) {
    final planeSize = width * height;
    final out = Float32List(3 * planeSize);
    for (var i = 0; i < planeSize; i++) {
      final cleanVal = ((255.0 - cleanDark[i]).clamp(0.0, 255.0)) / 255.0;
      out[i] = (cleanVal - 0.485) / 0.229;
      out[planeSize + i] = (cleanVal - 0.456) / 0.224;
      out[2 * planeSize + i] = (cleanVal - 0.406) / 0.225;
    }
    return out;
  }

  static void _boxSumHorizontal(
    Float32List src,
    Float32List dst,
    int width,
    int height,
    int radius, {
    double scale = 1.0,
  }) {
    for (var y = 0; y < height; y++) {
      final rowOff = y * width;
      var sum = src[rowOff] * radius;
      for (var dx = 0; dx <= radius; dx++) {
        sum += src[rowOff + math.min(dx, width - 1)];
      }
      dst[rowOff] = sum * scale;

      for (var x = 1; x < width; x++) {
        final addIdx = math.min(x + radius, width - 1);
        final subIdx = math.max(x - radius - 1, 0);
        sum += src[rowOff + addIdx] - src[rowOff + subIdx];
        dst[rowOff + x] = sum * scale;
      }
    }
  }

  static void _boxSumVertical(
    Float32List src,
    Float32List dst,
    int width,
    int height,
    int radius, {
    double scale = 1.0,
  }) {
    for (var x = 0; x < width; x++) {
      var sum = src[x] * radius;
      for (var dy = 0; dy <= radius; dy++) {
        sum += src[math.min(dy, height - 1) * width + x];
      }
      dst[x] = sum * scale;

      for (var y = 1; y < height; y++) {
        final addY = math.min(y + radius, height - 1);
        final subY = math.max(y - radius - 1, 0);
        sum += src[addY * width + x] - src[subY * width + x];
        dst[y * width + x] = sum * scale;
      }
    }
  }
}
