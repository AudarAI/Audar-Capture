import 'dart:math' as math;

import '../js_compat.dart';

class Rect {
  const Rect(this.x, this.y, this.width, this.height);
  final num x, y, width, height;

  Map<String, Object?> toJson() => {
    'x': x,
    'y': y,
    'width': width,
    'height': height,
  };

  @override
  bool operator ==(Object other) =>
      other is Rect &&
      other.x == x &&
      other.y == y &&
      other.width == width &&
      other.height == height;

  @override
  int get hashCode => Object.hash(x, y, width, height);
}

// FloatBar / recording-tip stack geometry (SPEC C-4).
const recordingTipWindowWidth = 700;
const recordingTipFloatBarHeight = 100;
const recordingTipBottomOffset = 106;
const floatBarBottomPadding = 2;
const floatBarCapsuleHeight = 36;
const capsuleTopOffsetFromRecordingTipY =
    recordingTipFloatBarHeight - floatBarBottomPadding - floatBarCapsuleHeight;
const floatBarOperationTipBottomOffset = 86;
const floatBarDefaultAnchorBottomOffset = 38;
const micTipGapAboveAnchorPx = 4;
const micTipWindowHeight = 32;

num capsuleTopY(Rect b) => b.y + capsuleTopOffsetFromRecordingTipY;

num micTipAnchorTopY(Rect b, bool operationTip) =>
    b.y +
    b.height -
    (operationTip
        ? floatBarOperationTipBottomOffset
        : floatBarDefaultAnchorBottomOffset);

num micTipAnchorOffsetAboveRecordingTipY(Rect b, bool operationTip) =>
    micTipAnchorTopY(b, operationTip) - b.y;

num micTipTopOffsetAboveRecordingTipY(Rect b, bool operationTip) =>
    micTipAnchorTopY(b, operationTip) -
    micTipGapAboveAnchorPx -
    micTipWindowHeight -
    b.y;

num modeTipAnchorOffsetAboveRecordingTipY(
  Rect b, {
  required bool micTipVisible,
  required bool operationTip,
}) => micTipVisible
    ? micTipTopOffsetAboveRecordingTipY(b, operationTip)
    : capsuleTopOffsetFromRecordingTipY;

/// Bottom-centred slot; centring floors toward −∞ like JS `Math.floor`.
Rect floatBarSlot(Rect workArea, num width, num height, num bottomOffset) =>
    Rect(
      workArea.x + ((workArea.width - width) / 2).floor(),
      workArea.y + workArea.height - bottomOffset,
      width,
      height,
    );

/// Half-open containment: right and bottom edges are outside.
bool cursorInsideBounds(({num x, num y}) p, Rect b) =>
    p.x >= b.x && p.x < b.x + b.width && p.y >= b.y && p.y < b.y + b.height;

const mainWindowDefaultWidth = 1084;
const mainWindowDefaultHeight = 796;
const mainWindowMinWidth = 880;
const mainWindowMinHeight = 660;

/// Restores the saved size, clamped to [min, max(workArea, min)].
({int width, int height}) resolveMainWindowSize(
  ({num width, num height})? saved,
  ({num width, num height}) workArea,
) {
  final usable =
      saved != null &&
      saved.width.isFinite &&
      saved.height.isFinite &&
      saved.width > 0 &&
      saved.height > 0;
  final w = usable ? saved.width : mainWindowDefaultWidth;
  final h = usable ? saved.height : mainWindowDefaultHeight;
  final maxW = math.max(workArea.width, mainWindowMinWidth);
  final maxH = math.max(workArea.height, mainWindowMinHeight);
  return (
    width: jsRound(math.min(math.max(w, mainWindowMinWidth), maxW)).toInt(),
    height: jsRound(math.min(math.max(h, mainWindowMinHeight), maxH)).toInt(),
  );
}

/// Translation popup auto-hide: 0 = never, else rounded and clamped to 1–10 s.
int clampPopupAutoHideSec(num sec) {
  final n = jsRound(sec).toInt();
  if (n <= 0) return 0;
  return n.clamp(1, 10);
}

/// Most-recently-used list of target languages (max 5).
List<String> addToRecentLanguages(List<String> recent, String code) =>
    [code, ...recent.where((c) => c != code)].take(5).toList();

// Permission drag helper (SPEC PM-7): a panel hanging off the bottom edge of
// the System Settings window, or bottom-centre of the work area without one.
const dragHelperWidth = 460;
const dragHelperHeight = 176;
const _dragHelperWorkAreaBottomMargin = 28;
const _dragHelperTargetBottomInset = 20;

num _clampSlot(num value, num min, num max) =>
    max < min ? min : math.min(math.max(value, min), max);

/// `dragHelperSlot`: centred on [target] (floored), [height] up from its bottom
/// edge minus a 20 px inset; then clamped into [workArea]. A target with a
/// non-positive size counts as absent.
Rect dragHelperSlot(Rect workArea, num width, num height, Rect? target) {
  final hasTarget = target != null && target.width > 0 && target.height > 0;
  final x = hasTarget
      ? target.x + ((target.width - width) / 2).floor()
      : workArea.x + ((workArea.width - width) / 2).floor();
  final y = hasTarget
      ? target.y + target.height - height - _dragHelperTargetBottomInset
      : workArea.y + workArea.height - height - _dragHelperWorkAreaBottomMargin;
  return Rect(
    _clampSlot(x, workArea.x, workArea.x + workArea.width - width),
    _clampSlot(y, workArea.y, workArea.y + workArea.height - height),
    width,
    height,
  );
}
