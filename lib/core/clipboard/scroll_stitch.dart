import 'dart:math' as math;
import 'dart:typed_data';

/// Scroll-capture stitching. Checked against recorded sessions by
/// test/differential/scroll_stitch_oracle_test.dart.
///
/// Frames are raw 4-byte pixels (the first three channels are compared, so
/// RGBA and BGRA both work) straight from the screen: the thresholds are
/// absolute 8-bit channel deltas, so resampled or colour-managed pixels would
/// invalidate them.
abstract final class Stitch {
  static const captureIntervalMs = 250;
  static const maxHeight = 32000;
  static const autoStopThreshold = 25;
  static const minScrollRatio = 0.95;
  static const gapWarnThreshold = 3;
  static const gapReanchorThreshold = 8;
  static const stickySampleCount = 5;
  static const stickySampleRows = 80;
  static const stickySsdLimit = 10.0;
  static const scoreTolerance = 10;
  static const verifyTolerance = 15;
  static const scoreThreshold = 0.5;
  static const scoreSampleRows = 50;
  static const scoreMinInformative = 3;
  static const verifySampleRows = 30;
  static const verifyMinInformative = 3;
  static const verifyRowPct = 0.5;

  /// Sum of |channel deltas| above which a sampled pixel differs from its
  /// row's first sample; a row with too few is uninformative.
  static const divergenceLimit = 60;
  static const divergenceFloorDivisor = 10;
  static const divergenceFloorMin = 2;

  /// Every 4th pixel, for scoring, row SSD and row hashing.
  static const sampleStepBytes = 16;

  /// Every 64th pixel, for whole-frame duplicate hashing.
  static const frameHashStepBytes = 256;
  static const minContentSpanRows = 20;
  static const minOverlap = 20;
  static const minOverlapStickyMargin = 20;
  static const chainRefineWindow = 40;
  static const nearDupSamples = 500;
  static const nearDupRatio = 0.95;
  static const nearDupCenterStart = 0.3;
  static const nearDupCenterEnd = 0.7;
  static const columnMaskFrameCount = 15;
  static const columnMaskSampleRows = 40;
  static const columnMaskDiffLimit = 10;
  static const columnMaskScrollPct = 15;
  static const columnMaskMinPct = 10;
  static const columnMaskMaxPct = 90;
  static const locateMaxBucket = 8;
  static const locateMinVotes = 10;
  static const locateMinSpanRatio = 0.3;
  static const locateWinnerRatio = 3;
  static const voteMaxBucket = 8;
  static const voteMinVotes = 10;
  static const voteMinSpanRatio = 0.3;
  static const voteWinnerRatio = 3;

  /// The finished image: Skia's limit on either axis, and a pixel budget.
  static const maxStitchDimension = 32767;
  static const maxStitchPixels = 150000000;
}

/// One frame (or a band of one): [width] × [height] pixels of 4 bytes.
class StitchPlane {
  StitchPlane(this.width, this.height, this.data);
  final int width;
  final int height;
  final Uint8List data;
}

// ------------------------------------------------------------ frameMatch

bool sameGeometry(StitchPlane a, StitchPlane b) =>
    a.width == b.width && a.height == b.height;

int _rowStart(StitchPlane p, int row) => row * p.width * 4;

int _imul(int a, int b) => (a * b).toSigned(32);

int frameHash(StitchPlane frame) {
  final d = frame.data;
  var hash = 0;
  for (var i = 0; i + 2 < d.length; i += Stitch.frameHashStepBytes) {
    final v = (d[i] << 16) | (d[i + 1] << 8) | d[i + 2];
    hash = (_imul(hash, 31) + v).toSigned(32);
  }
  return hash;
}

int _fnvRow(Uint8List d, int start, int end) {
  var hash = 0x811c9dc5;
  for (var i = start; i + 2 < end; i += Stitch.sampleStepBytes) {
    hash = _imul(hash ^ d[i], 0x01000193);
    hash = _imul(hash ^ d[i + 1], 0x01000193);
    hash = _imul(hash ^ d[i + 2], 0x01000193);
  }
  return hash.toSigned(32);
}

int rowContentHash(StitchPlane plane, int row) {
  final start = _rowStart(plane, row);
  return _fnvRow(plane.data, start, start + plane.width * 4);
}

double rowSsd(StitchPlane a, int aRow, StitchPlane b, int bRow) {
  if (a.width != b.width || a.width == 0) return double.maxFinite;
  final ad = a.data, bd = b.data;
  final aStart = _rowStart(a, aRow), bStart = _rowStart(b, bRow);
  final rowBytes = a.width * 4;
  if (aStart + rowBytes > ad.length || bStart + rowBytes > bd.length) {
    return double.maxFinite;
  }
  var sum = 0, count = 0;
  for (var i = 0; i + 2 < rowBytes; i += Stitch.sampleStepBytes) {
    final d0 = ad[aStart + i] - bd[bStart + i];
    final d1 = ad[aStart + i + 1] - bd[bStart + i + 1];
    final d2 = ad[aStart + i + 2] - bd[bStart + i + 2];
    sum += d0 * d0 + d1 * d1 + d2 * d2;
    count++;
  }
  return count == 0 ? double.maxFinite : sum / count;
}

/// Share of sampled pixels in the two rows within [tolerance] on every
/// channel, or null when neither row varies enough to be evidence: uniform
/// rows match at any offset.
double? rowMatchInfo(
  StitchPlane a,
  int aRow,
  StitchPlane b,
  int bRow,
  int tolerance,
  Uint8List? mask,
) {
  final width = math.min(a.width, b.width);
  if (width == 0) return null;
  final ad = a.data, bd = b.data;
  final aStart = _rowStart(a, aRow), bStart = _rowStart(b, bRow);
  final rowBytes = width * 4;
  if (aStart < 0 ||
      bStart < 0 ||
      aStart + rowBytes > ad.length ||
      bStart + rowBytes > bd.length) {
    return null;
  }
  var matches = 0, total = 0;
  var aRef0 = -1, aRef1 = 0, aRef2 = 0, bRef0 = -1, bRef1 = 0, bRef2 = 0;
  var aDiverged = 0, bDiverged = 0;
  for (var i = 0; i + 2 < rowBytes; i += Stitch.sampleStepBytes) {
    if (mask != null && mask[i >> 2] == 0) continue;
    final a0 = ad[aStart + i], a1 = ad[aStart + i + 1], a2 = ad[aStart + i + 2];
    final b0 = bd[bStart + i], b1 = bd[bStart + i + 1], b2 = bd[bStart + i + 2];
    if ((a0 - b0).abs() <= tolerance &&
        (a1 - b1).abs() <= tolerance &&
        (a2 - b2).abs() <= tolerance) {
      matches++;
    }
    total++;
    if (aRef0 < 0) {
      aRef0 = a0;
      aRef1 = a1;
      aRef2 = a2;
    } else if ((a0 - aRef0).abs() + (a1 - aRef1).abs() + (a2 - aRef2).abs() >
        Stitch.divergenceLimit) {
      aDiverged++;
    }
    if (bRef0 < 0) {
      bRef0 = b0;
      bRef1 = b1;
      bRef2 = b2;
    } else if ((b0 - bRef0).abs() + (b1 - bRef1).abs() + (b2 - bRef2).abs() >
        Stitch.divergenceLimit) {
      bDiverged++;
    }
  }
  if (total == 0) return null;
  final floor = math.max(
    total ~/ Stitch.divergenceFloorDivisor,
    Stitch.divergenceFloorMin,
  );
  if (aDiverged < floor && bDiverged < floor) return null;
  return matches / total;
}

/// Exact-equality duplicate test over the centre 40 % of the width, which
/// skips dynamic sidebars and tickers.
bool isNearDuplicate(StitchPlane a, StitchPlane b) {
  if (!sameGeometry(a, b) || a.width == 0 || a.height == 0) return false;
  final colStart = (a.width * Stitch.nearDupCenterStart).floor();
  final colEnd = (a.width * Stitch.nearDupCenterEnd).floor();
  if (colEnd <= colStart) return false;
  final rows = math.max(1, math.sqrt(Stitch.nearDupSamples).floor());
  final cols = math.max(1, Stitch.nearDupSamples ~/ rows);
  final rowStep = math.max(1, a.height ~/ rows);
  final colStep = math.max(1, (colEnd - colStart) ~/ cols);
  var same = 0, total = 0;
  for (var row = 0; row < a.height; row += rowStep) {
    final base = _rowStart(a, row);
    for (var col = colStart; col < colEnd; col += colStep) {
      final i = base + col * 4;
      if (a.data[i] == b.data[i] &&
          a.data[i + 1] == b.data[i + 1] &&
          a.data[i + 2] == b.data[i + 2]) {
        same++;
      }
      total++;
    }
  }
  return total > 0 && same / total > Stitch.nearDupRatio;
}

/// Columns whose content actually moves, so static sidebars and fixed
/// widgets stop contributing to alignment scores; null when the split is
/// degenerate (≤ 10 % or ≥ 90 % moving).
Uint8List? detectScrollingColumns(StitchPlane early, StitchPlane later) {
  if (!sameGeometry(early, later) || early.width == 0 || early.height == 0) {
    return null;
  }
  final width = early.width;
  final rowStep = math.max(early.height ~/ Stitch.columnMaskSampleRows, 1);
  final mask = Uint8List(width);
  final diffCounts = Uint32List(width);
  var sampled = 0;
  for (var row = 0; row < early.height; row += rowStep) {
    final base = _rowStart(early, row);
    for (var col = 0; col < width; col++) {
      final i = base + col * 4;
      if ((early.data[i] - later.data[i]).abs() > Stitch.columnMaskDiffLimit ||
          (early.data[i + 1] - later.data[i + 1]).abs() >
              Stitch.columnMaskDiffLimit ||
          (early.data[i + 2] - later.data[i + 2]).abs() >
              Stitch.columnMaskDiffLimit) {
        diffCounts[col]++;
      }
    }
    sampled++;
  }
  if (sampled == 0) return null;
  final bar = sampled * Stitch.columnMaskScrollPct / 100;
  var scrolling = 0;
  for (var col = 0; col < width; col++) {
    if (diffCounts[col] > bar) {
      mask[col] = 1;
      scrolling++;
    }
  }
  final low = width * Stitch.columnMaskMinPct / 100;
  final high = width * Stitch.columnMaskMaxPct / 100;
  if (scrolling <= low || scrolling >= high) return null;
  return mask;
}

// ------------------------------------------------------------ overlapScan

({int start, int end})? _effectiveSpan(
  int overlap,
  int stickyHeader,
  int stickyFooter,
) {
  final start = stickyHeader;
  final end = overlap - stickyFooter;
  if (start >= end || end < 5) return null;
  return (start: start, end: end);
}

({int refRow, int frameRow}) _rowPair(
  StitchPlane ref,
  StitchPlane frame,
  int overlap,
  int offset,
  bool down,
) => down
    ? (refRow: ref.height - overlap + offset, frameRow: offset)
    : (refRow: offset, frameRow: frame.height - overlap + offset);

double overlapMatchScore(
  StitchPlane ref,
  StitchPlane frame,
  int overlap,
  bool down,
  int stickyHeader,
  int stickyFooter,
  Uint8List? mask,
) {
  final span = _effectiveSpan(overlap, stickyHeader, stickyFooter);
  if (span == null) return 0;
  final range = span.end - span.start;
  final samples = math.min(Stitch.scoreSampleRows, range);
  var sum = 0.0;
  var informative = 0;
  for (var i = 0; i < samples; i++) {
    final offset = span.start + (i * range) ~/ samples;
    final (:refRow, :frameRow) = _rowPair(ref, frame, overlap, offset, down);
    if (refRow < 0 ||
        frameRow < 0 ||
        refRow >= ref.height ||
        frameRow >= frame.height) {
      continue;
    }
    final pct = rowMatchInfo(
      ref,
      refRow,
      frame,
      frameRow,
      Stitch.scoreTolerance,
      mask,
    );
    if (pct != null) {
      sum += pct;
      informative++;
    }
  }
  if (informative < Stitch.scoreMinInformative) return 0;
  return sum / informative;
}

/// A second opinion on a winning candidate, looser and on other rows; a
/// candidate that fails is discarded.
bool verifyOverlap(
  StitchPlane ref,
  StitchPlane frame,
  int overlap,
  bool down,
  int stickyHeader,
  int stickyFooter,
  Uint8List? mask,
) {
  final span = _effectiveSpan(overlap, stickyHeader, stickyFooter);
  if (span == null) return false;
  final range = span.end - span.start;
  final samples = math.min(Stitch.verifySampleRows, range);
  var informative = 0, good = 0;
  for (var i = 0; i < samples; i++) {
    final offset = span.start + (i * range) ~/ samples;
    final (:refRow, :frameRow) = _rowPair(ref, frame, overlap, offset, down);
    if (refRow < 0 ||
        frameRow < 0 ||
        refRow >= ref.height ||
        frameRow >= frame.height) {
      continue;
    }
    final pct = rowMatchInfo(
      ref,
      refRow,
      frame,
      frameRow,
      Stitch.verifyTolerance,
      mask,
    );
    if (pct != null) {
      informative++;
      if (pct > Stitch.verifyRowPct) good++;
    }
  }
  return informative >= Stitch.verifyMinInformative &&
      good >= (informative / 2).ceil();
}

/// Descending, so ties favour the larger overlap (the smaller displacement).
({int overlap, double score})? _scanRange(
  StitchPlane ref,
  StitchPlane frame,
  int from,
  int to,
  int step,
  bool down,
  int stickyHeader,
  int stickyFooter,
  Uint8List? mask,
) {
  var bestScore = Stitch.scoreThreshold;
  var bestOverlap = -1;
  for (var overlap = from; overlap >= to; overlap -= step) {
    final score = overlapMatchScore(
      ref,
      frame,
      overlap,
      down,
      stickyHeader,
      stickyFooter,
      mask,
    );
    if (score > bestScore) {
      bestScore = score;
      bestOverlap = overlap;
    }
  }
  return bestOverlap < 0 ? null : (overlap: bestOverlap, score: bestScore);
}

/// Every candidate overlap at stride 1: the true peak is one row wide.
({int overlap, double score})? scanOverlapDirection(
  StitchPlane ref,
  StitchPlane frame,
  int minOverlap,
  int maxOverlap,
  bool down,
  int stickyHeader,
  int stickyFooter,
  Uint8List? mask,
) {
  final lo = math.max(
    minOverlap,
    stickyHeader + stickyFooter + Stitch.minOverlapStickyMargin,
  );
  final hi = math.min(maxOverlap, frame.height);
  if (lo > hi) return null;
  final best = _scanRange(
    ref,
    frame,
    hi,
    lo,
    1,
    down,
    stickyHeader,
    stickyFooter,
    mask,
  );
  if (best == null) return null;
  return verifyOverlap(
        ref,
        frame,
        best.overlap,
        down,
        stickyHeader,
        stickyFooter,
        mask,
      )
      ? best
      : null;
}

/// Both directions are always scanned; the hint only orders them, and keeps
/// exact ties.
({int overlap, double score, String direction})? findOverlapPixelScan(
  StitchPlane ref,
  StitchPlane frame,
  String hint,
  int stickyHeader,
  int stickyFooter,
  Uint8List? mask,
) {
  final order = hint == 'up' ? const ['up', 'down'] : const ['down', 'up'];
  ({int overlap, double score, String direction})? best;
  for (final direction in order) {
    final found = scanOverlapDirection(
      ref,
      frame,
      Stitch.minOverlap,
      frame.height,
      direction == 'down',
      stickyHeader,
      stickyFooter,
      mask,
    );
    if (found != null && (best == null || found.score > best.score)) {
      best = (overlap: found.overlap, score: found.score, direction: direction);
    }
  }
  return best;
}

/// Signed displacement of [frame] relative to [ref] in pixels; positive
/// means the user scrolled down. Null means unmeasurable — never a guess.
int? measureDisplacement(
  StitchPlane? ref,
  StitchPlane frame,
  String hint,
  int stickyHeader,
  int stickyFooter,
  Uint8List? mask,
) {
  if (ref == null || !sameGeometry(ref, frame)) return null;
  if (frameHash(ref) == frameHash(frame)) return 0;
  final voted = voteDisplacement(ref, frame, stickyHeader, stickyFooter);
  if (voted != null && voted.abs() < frame.height) {
    final overlap = frame.height - voted.abs();
    if (verifyOverlap(
      ref,
      frame,
      overlap,
      voted >= 0,
      stickyHeader,
      stickyFooter,
      mask,
    )) {
      return voted;
    }
  }
  final found = findOverlapPixelScan(
    ref,
    frame,
    hint,
    stickyHeader,
    stickyFooter,
    mask,
  );
  if (found == null) return null;
  final displacement = frame.height - found.overlap;
  return found.direction == 'up' ? -displacement : displacement;
}

// ------------------------------------------------------------ rowHashVote

class _Vote {
  _Vote(this.row) : minRow = row, maxRow = row;
  final int row;
  int count = 1;
  int minRow, maxRow;

  void add(int r) {
    count++;
    minRow = math.min(minRow, r);
    maxRow = math.max(maxRow, r);
  }
}

/// The offset most rows agree on, if it clearly wins and is backed by rows
/// spanning [minSpanRatio] of the frame; rows repeated more than [maxBucket]
/// times carry no position and are dropped.
({int offset, bool clear})? _vote(
  int refRows,
  int Function(int) refHash,
  StitchPlane frame,
  int searchStart,
  int searchEnd,
  int maxBucket,
  int minVotes,
  double minSpanRatio,
  int winnerRatio,
) {
  final buckets = <int, List<int>>{};
  for (var row = 0; row < refRows; row++) {
    final hash = refHash(row);
    final existing = buckets[hash];
    if (existing == null) {
      buckets[hash] = [row];
    } else if (existing.length <= maxBucket) {
      existing.add(row);
    }
  }
  final votes = <int, _Vote>{};
  for (var frameRow = searchStart; frameRow < searchEnd; frameRow++) {
    final rows = buckets[rowContentHash(frame, frameRow)];
    if (rows == null || rows.length > maxBucket) continue;
    for (final refRow in rows) {
      final offset = refRow - frameRow;
      final vote = votes[offset];
      if (vote == null) {
        votes[offset] = _Vote(frameRow);
      } else {
        vote.add(frameRow);
      }
    }
  }
  final minSpan = frame.height * minSpanRatio;
  ({int offset, int count})? best;
  var runnerUp = 0;
  for (final MapEntry(key: offset, value: vote) in votes.entries) {
    if (vote.count < minVotes || vote.maxRow - vote.minRow < minSpan) continue;
    if (best == null || vote.count > best.count) {
      runnerUp = best == null ? 0 : best.count;
      best = (offset: offset, count: vote.count);
    } else if (vote.count > runnerUp) {
      runnerUp = vote.count;
    }
  }
  if (best == null) return null;
  return (offset: best.offset, clear: best.count >= runnerUp * winnerRatio);
}

/// Candidate displacement from exact row-hash agreement — a proposal the
/// caller verifies against pixels.
int? voteDisplacement(
  StitchPlane ref,
  StitchPlane frame,
  int stickyHeader,
  int stickyFooter,
) {
  if (ref.width != frame.width || ref.width == 0 || frame.height == 0) {
    return null;
  }
  final v = _vote(
    ref.height,
    (row) => rowContentHash(ref, row),
    frame,
    stickyHeader,
    frame.height - stickyFooter,
    Stitch.voteMaxBucket,
    Stitch.voteMinVotes,
    Stitch.voteMinSpanRatio,
    Stitch.voteWinnerRatio,
  );
  return v == null || !v.clear ? null : v.offset;
}

// ------------------------------------------------------------ stickyBands

typedef StickySample = ({StitchPlane top, StitchPlane bottom});

StitchPlane _copyRows(StitchPlane frame, int startRow, int rows) {
  final rowBytes = frame.width * 4;
  return StitchPlane(
    frame.width,
    rows,
    Uint8List.fromList(
      frame.data.sublist(startRow * rowBytes, (startRow + rows) * rowBytes),
    ),
  );
}

StickySample? collectStickySample(StitchPlane frame) {
  final rows = math.min(Stitch.stickySampleRows, frame.height ~/ 4);
  if (rows <= 0) return null;
  return (
    top: _copyRows(frame, 0, rows),
    bottom: _copyRows(frame, frame.height - rows, rows),
  );
}

/// Contiguous band from an edge whose pixels never move across the samples.
int _detectBand(List<StickySample> samples, bool top) {
  if (samples.length < 3) return 0;
  final reference = top ? samples[0].top : samples[0].bottom;
  final rows = reference.height;
  var sticky = 0;
  for (var index = 0; index < rows; index++) {
    final row = top ? index : rows - 1 - index;
    var matched = true;
    for (var s = 1; s < samples.length; s++) {
      final candidate = top ? samples[s].top : samples[s].bottom;
      if (candidate.height != rows ||
          rowSsd(reference, row, candidate, row) >= Stitch.stickySsdLimit) {
        matched = false;
        break;
      }
    }
    if (!matched) break;
    sticky = index + 1;
  }
  return sticky;
}

int detectStickyHeader(List<StickySample> samples) =>
    _detectBand(samples, true);
int detectStickyFooter(List<StickySample> samples) =>
    _detectBand(samples, false);

// ------------------------------------------------------------ locateInCanvas

sealed class CanvasLocation {
  const CanvasLocation();
}

class LocatedNone extends CanvasLocation {
  const LocatedNone();
}

class LocatedAmbiguous extends CanvasLocation {
  const LocatedAmbiguous();
}

class LocatedAt extends CanvasLocation {
  const LocatedAt(this.top);
  final int top;
}

/// Where, if anywhere, [frame] already sits in the canvas, by row-hash
/// voting over the whole canvas.
CanvasLocation locateFrameInCanvas(
  StitchCanvas canvas,
  StitchPlane frame,
  int stickyHeader,
  int stickyFooter,
) {
  if (canvas.height == 0 || canvas.width != frame.width) {
    return const LocatedNone();
  }
  final v = _vote(
    canvas.height,
    canvas.rowHash,
    frame,
    stickyHeader,
    frame.height - stickyFooter,
    Stitch.locateMaxBucket,
    Stitch.locateMinVotes,
    Stitch.locateMinSpanRatio,
    Stitch.locateWinnerRatio,
  );
  if (v == null) return const LocatedNone();
  return v.clear ? LocatedAt(v.offset) : const LocatedAmbiguous();
}

// ------------------------------------------------------------ stitchCanvas

/// The growing tall image as an ordered list of row blocks, so inserting
/// rows in the middle (before a sticky footer, after a sticky header) never
/// copies the whole image.
class StitchCanvas {
  StitchCanvas(this.width) : _rowBytes = width * 4;

  final int width;
  final int _rowBytes;
  final blocks = <({Uint8List data, int rows})>[];
  int _height = 0;

  int get height => _height;

  bool insertRows(
    int atRow,
    Uint8List source,
    int sourceStartRow,
    int rowCount,
  ) {
    if (rowCount <= 0 || atRow < 0 || atRow > _height) return false;
    final srcStart = sourceStartRow * _rowBytes;
    final srcEnd = srcStart + rowCount * _rowBytes;
    if (srcEnd > source.length) return false;
    final data = Uint8List.fromList(
      Uint8List.sublistView(source, srcStart, srcEnd),
    );
    blocks.insert(_splitAt(atRow), (data: data, rows: rowCount));
    _height += rowCount;
    return true;
  }

  int _splitAt(int row) {
    var seen = 0;
    for (var i = 0; i < blocks.length; i++) {
      final block = blocks[i];
      if (row == seen) return i;
      if (row < seen + block.rows) {
        final head = row - seen;
        blocks.replaceRange(i, i + 1, [
          (
            data: Uint8List.sublistView(block.data, 0, head * _rowBytes),
            rows: head,
          ),
          (
            data: Uint8List.sublistView(block.data, head * _rowBytes),
            rows: block.rows - head,
          ),
        ]);
        return i + 1;
      }
      seen += block.rows;
    }
    return blocks.length;
  }

  /// Same hash as [rowContentHash].
  int rowHash(int row) {
    var seen = 0;
    for (final block in blocks) {
      if (row < seen + block.rows) {
        final start = (row - seen) * _rowBytes;
        return _fnvRow(block.data, start, start + _rowBytes);
      }
      seen += block.rows;
    }
    return 0;
  }

  /// The first [rows] rows (all by default) as one buffer.
  Uint8List toBytes([int? rows]) {
    final n = math.min(rows ?? _height, _height);
    final out = Uint8List(n * _rowBytes);
    var offset = 0;
    for (final block in blocks) {
      if (offset >= out.length) break;
      final take = math.min(block.data.length, out.length - offset);
      out.setRange(offset, offset + take, block.data);
      offset += take;
    }
    return out;
  }
}

/// Rows of an image [width] wide that can be encoded, from the top; 0 when
/// none can.
int encodableRows(int width, int height) {
  if (width <= 0 || height <= 0 || width > Stitch.maxStitchDimension) return 0;
  final byPixels = Stitch.maxStitchPixels ~/ width;
  return math.max(
    0,
    math.min(height, math.min(Stitch.maxStitchDimension, byPixels)),
  );
}

// ------------------------------------------------------------ stitchEngine

/// What one submitted frame did.
class StitchStatus {
  const StitchStatus({
    required this.outcome,
    required this.width,
    required this.height,
    required this.frameCount,
    required this.stitchedCount,
    required this.direction,
    required this.displacement,
    required this.stickyHeader,
    required this.stickyFooter,
    required this.tooFast,
    required this.autoStop,
  });

  /// `stitched`, `skipped`, `duplicate`, `chain-repaired`, `ignored` or
  /// `auto-stop`.
  final String outcome;
  final int width;
  final int height;
  final int frameCount;
  final int stitchedCount;

  /// `unknown`, `down` or `up`.
  final String direction;
  final int? displacement;
  final int stickyHeader;
  final int stickyFooter;
  final bool tooFast;
  final bool autoStop;

  Map<String, Object?> toJson() => {
    'outcome': outcome,
    'width': width,
    'height': height,
    'frameCount': frameCount,
    'stitchedCount': stitchedCount,
    'direction': direction,
    'displacement': displacement,
    'stickyHeader': stickyHeader,
    'stickyFooter': stickyFooter,
    'tooFast': tooFast,
    'autoStop': autoStop,
  };
}

/// A reusable frame store.
class _PlaneBuffer {
  StitchPlane? plane;
  void assign(StitchPlane source) {
    final needed = source.width * source.height * 4;
    plane = StitchPlane(
      source.width,
      source.height,
      Uint8List.fromList(Uint8List.sublistView(source.data, 0, needed)),
    );
  }

  void clear() => plane = null;
}

/// Anchor-based scroll stitcher.
///
/// Every displacement is measured against the last frame actually appended,
/// not the previous frame, so a reverse scroll or a bounce never duplicates
/// content; an unmeasurable frame is skipped, never stitched at a guess.
/// Scrolling up grows the image at the top.
class StitchEngine {
  StitchCanvas? _canvas;
  final _anchor = _PlaneBuffer(),
      _previous = _PlaneBuffer(),
      _first = _PlaneBuffer();
  int? _pendingScroll;
  int _gapCount = 0, _frameCount = 0, _stitchedCount = 0, _identicalCount = 0;
  int? _lastFrameHash, _lastGateHash;
  String _direction = 'unknown';
  List<StickySample> _stickySamples = [];
  bool _stickyDetected = false;
  int _stickyHeader = 0, _stickyFooter = 0;
  Uint8List? _columnMask;
  bool _columnMaskAttempted = false;

  int get height => _canvas?.height ?? 0;
  int get width => _canvas?.width ?? 0;
  int get frameCount => _frameCount;
  int get stitchedCount => _stitchedCount;
  String get direction => _direction;
  StitchCanvas? get canvas => _canvas;

  /// Feeds one frame. Hash-identical frames never reach the matcher: they
  /// drive auto-stop and the re-anchor gate.
  StitchStatus submitFrame(StitchPlane frame) {
    final hash = frameHash(frame);
    if (_lastFrameHash != null && hash == _lastFrameHash) {
      _identicalCount++;
      if (_identicalCount >= Stitch.autoStopThreshold) {
        return _status('auto-stop', null, false, true);
      }
      final repaired = _reanchorIfChainBroken(frame, hash);
      return _status(
        repaired ? 'chain-repaired' : 'duplicate',
        null,
        false,
        false,
      );
    }
    _lastFrameHash = hash;
    _identicalCount = 0;
    return _processFrame(frame);
  }

  StitchStatus _processFrame(StitchPlane frame) {
    if (frame.width == 0 || frame.height == 0) {
      return _status('ignored', null, false, false);
    }
    // A display change mid-capture: counted, but not as a gap.
    if (_canvas != null && _canvas!.width != frame.width) {
      _frameCount++;
      return _status('ignored', null, false, false);
    }
    _sampleSticky(frame);
    final previous = _previous.plane;
    if (previous != null && isNearDuplicate(frame, previous)) {
      _frameCount++;
      _previous.assign(frame);
      return _status('duplicate', null, false, false);
    }
    if (_canvas == null) {
      _canvas = StitchCanvas(frame.width);
      _first.assign(frame);
      _frameCount++;
      return _stitchAndAnchor(frame, 0, 'unknown', null);
    }
    _maybeBuildColumnMask(frame);
    _frameCount++;
    final hint = _direction;
    var displacement = measureDisplacement(
      _anchor.plane,
      frame,
      hint,
      _stickyHeader,
      _stickyFooter,
      _columnMask,
    );
    displacement ??= _chainHop(frame, hint);
    if (displacement == null) {
      _gapCount++;
      _pendingScroll = null;
      final tooFast = _gapCount > Stitch.gapWarnThreshold;
      if (_gapCount >= Stitch.gapReanchorThreshold) {
        return _reanchorWithGate(frame, tooFast);
      }
      _previous.assign(frame);
      return _status('skipped', null, tooFast, false);
    }
    return _applyDisplacement(frame, displacement);
  }

  /// Bridges an unmatched anchor through the previous frame, then refines
  /// the chained value against the anchor in a narrow window.
  int? _chainHop(StitchPlane frame, String hint) {
    final pending = _pendingScroll;
    final previous = _previous.plane;
    if (pending == null || previous == null) return null;
    final step = measureDisplacement(
      previous,
      frame,
      hint,
      _stickyHeader,
      _stickyFooter,
      _columnMask,
    );
    if (step == null) return null;
    return _refineAgainstAnchor(frame, pending + step);
  }

  int _refineAgainstAnchor(StitchPlane frame, int chained) {
    final anchor = _anchor.plane;
    if (anchor == null) return chained;
    final down = chained >= 0;
    final magnitude = chained.abs();
    if (magnitude >= frame.height) return chained;
    final overlap = frame.height - magnitude;
    final lo = math.max(1, overlap - Stitch.chainRefineWindow);
    final hi = math.min(frame.height, overlap + Stitch.chainRefineWindow);
    final refined = scanOverlapDirection(
      anchor,
      frame,
      lo,
      hi,
      down,
      _stickyHeader,
      _stickyFooter,
      _columnMask,
    );
    if (refined == null) return chained;
    final displacement = frame.height - refined.overlap;
    return down ? displacement : -displacement;
  }

  /// A non-positive forward displacement shows only content already in the
  /// canvas; a tiny positive one waits for more (it accrues, being measured
  /// against the anchor).
  StitchStatus _applyDisplacement(StitchPlane frame, int displacement) {
    int forward;
    String direction;
    if (_direction == 'down') {
      forward = displacement;
      direction = 'down';
    } else if (_direction == 'up') {
      forward = -displacement;
      direction = 'up';
    } else if (displacement >= 0) {
      forward = displacement;
      direction = 'down';
    } else {
      forward = -displacement;
      direction = 'up';
    }
    final minNew = (frame.height * (1 - Stitch.minScrollRatio)).ceil();
    if (forward < minNew) {
      _pendingScroll = displacement;
      _previous.assign(frame);
      return _status('skipped', displacement, false, false);
    }
    final overlap = forward >= frame.height ? 0 : frame.height - forward;
    return _stitchAndAnchor(frame, overlap, direction, displacement);
  }

  StitchStatus _reanchorWithGate(StitchPlane frame, bool tooFast) {
    final canvas = _canvas;
    final anchor = _anchor.plane;
    if (canvas == null || anchor == null) {
      _previous.assign(frame);
      return _status('skipped', null, tooFast, false);
    }
    final verdict = locateFrameInCanvas(
      canvas,
      frame,
      _stickyHeader,
      _stickyFooter,
    );
    final down = _direction != 'up';
    switch (verdict) {
      case LocatedAmbiguous():
        // Already in the canvas, but where is unknown: appending would duplicate.
        _gapCount = 0;
        _previous.assign(frame);
        return _status('skipped', null, tooFast, false);
      case LocatedNone():
        return _stitchAndAnchor(frame, 0, down ? 'down' : 'up', null);
      case LocatedAt(:final top):
        final growsPastEdge = down
            ? top + frame.height > canvas.height
            : top < 0;
        if (growsPastEdge) {
          final overlap = down
              ? math.min(math.max(canvas.height - top, 0), frame.height)
              : math.min(math.max(frame.height + top, 0), frame.height);
          if (overlap < frame.height) {
            return _stitchAndAnchor(frame, overlap, down ? 'down' : 'up', null);
          }
        }
        final anchorTop = down ? canvas.height - frame.height : 0;
        _pendingScroll = top - anchorTop;
        _gapCount = 0;
        _previous.assign(frame);
        return _status('chain-repaired', _pendingScroll, tooFast, false);
    }
  }

  /// Only for hash-identical frames: the user flung past recognition and
  /// stopped. A hash that already produced no stitch is not tried again.
  bool _reanchorIfChainBroken(StitchPlane frame, int hash) {
    if (_pendingScroll != null || _canvas == null) return false;
    final anchor = _anchor.plane;
    if (anchor == null || !sameGeometry(anchor, frame)) return false;
    if (_lastGateHash == hash) return false;
    final before = _canvas!.height;
    _reanchorWithGate(frame, false);
    final stitched = _canvas!.height != before;
    if (!stitched) _lastGateHash = hash;
    return stitched;
  }

  StitchStatus _stitchAndAnchor(
    StitchPlane frame,
    int overlap,
    String direction,
    int? displacement,
  ) {
    if (!_compose(frame, overlap, direction)) {
      // The anchor must not move when nothing was appended.
      _previous.assign(frame);
      _pendingScroll = displacement;
      return _status('skipped', displacement, false, false);
    }
    _stitchedCount++;
    if (direction != 'unknown') _direction = direction;
    _anchor.assign(frame);
    _previous.assign(frame);
    _pendingScroll = 0;
    _gapCount = 0;
    _lastGateHash = null;
    final tooFast = overlap == 0 && _stitchedCount > 1;
    final autoStop = height >= Stitch.maxHeight;
    return _status('stitched', displacement, tooFast, autoStop);
  }

  /// New rows go in before the canvas's sticky footer and after its sticky
  /// header, so a fixed toolbar appears once. Seams are hard cuts.
  bool _compose(StitchPlane frame, int overlap, String direction) {
    final canvas = _canvas;
    if (canvas == null) return false;
    if (canvas.height == 0) {
      return canvas.insertRows(0, frame.data, 0, frame.height);
    }
    if (direction == 'up') {
      final contentStart = _stickyHeader;
      final contentEnd =
          frame.height - math.max<int>(overlap - _stickyHeader, _stickyFooter);
      if (contentStart >= contentEnd) return false;
      return canvas.insertRows(
        _stickyHeader,
        frame.data,
        contentStart,
        contentEnd - contentStart,
      );
    }
    final contentStart = math.max(overlap - _stickyFooter, _stickyHeader);
    final contentEnd = frame.height - _stickyFooter;
    if (contentStart >= contentEnd) return false;
    final insertAt = math.max(0, canvas.height - _stickyFooter);
    return canvas.insertRows(
      insertAt,
      frame.data,
      contentStart,
      contentEnd - contentStart,
    );
  }

  void _sampleSticky(StitchPlane frame) {
    if (_stickyDetected || _stickySamples.length >= Stitch.stickySampleCount) {
      return;
    }
    final sample = collectStickySample(frame);
    if (sample == null) return;
    if (_stickySamples.isNotEmpty &&
        _stickySamples[0].top.width != sample.top.width) {
      return;
    }
    _stickySamples.add(sample);
    if (_stickySamples.length == Stitch.stickySampleCount) {
      final header = detectStickyHeader(_stickySamples);
      final footer = detectStickyFooter(_stickySamples);
      // Bands leaving no usable content span would make every composition empty.
      if (header + footer + Stitch.minContentSpanRows <= frame.height) {
        _stickyHeader = header;
        _stickyFooter = footer;
      }
      _stickyDetected = true;
      _stickySamples = [];
    }
  }

  void _maybeBuildColumnMask(StitchPlane frame) {
    if (_columnMaskAttempted || _frameCount < Stitch.columnMaskFrameCount) {
      return;
    }
    final first = _first.plane;
    if (first == null || !sameGeometry(first, frame)) return;
    _columnMaskAttempted = true;
    _columnMask = detectScrollingColumns(first, frame);
  }

  StitchStatus _status(
    String outcome,
    int? displacement,
    bool tooFast,
    bool autoStop,
  ) => StitchStatus(
    outcome: outcome,
    width: width,
    height: height,
    frameCount: _frameCount,
    stitchedCount: _stitchedCount,
    direction: _direction,
    displacement: displacement,
    stickyHeader: _stickyHeader,
    stickyFooter: _stickyFooter,
    tooFast: tooFast,
    autoStop: autoStop || height >= Stitch.maxHeight,
  );
}
