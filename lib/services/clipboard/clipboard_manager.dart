import 'dart:async';

import 'package:flutter/foundation.dart';

import '../../core/clipboard/clip_list.dart';
import '../../core/clipboard/monitor_logic.dart';
import '../../core/log/logger.dart';
import '../../platform/clipboard_native.dart';
import '../../platform/platform_services.dart';
import '../../platform/screen_capture_native.dart';
import 'clip_store.dart';

const _log = Logger('clipboard');

/// Settings the manager reads (`clipboardManager.*`).
abstract interface class ClipboardSettings implements Listenable {
  bool get clipboardEnabled;
  int get clipboardMaxClips;
  String get clipboardIgnoredApps;
  bool get clipboardShowOnCopy;
}

/// Panel strings and per-clip labels in the UI language.
abstract interface class ClipboardTexts {
  PanelTexts panel(String hotkey);

  /// "12 clips · 2 pinned" under the cards.
  String footer(int count, int pinned, {required bool pinnedFilter});
  String typeLabel(ClipMeta clip);

  /// "Safari · 5m ago · 3x".
  String metaLine(ClipMeta clip, DateTime now);
  String get pasteFailed;
  String get copied;
  String get copyFailed;
  String get pinFailed;

  /// A file clip's file could not be opened (moved or deleted).
  String get openFailed;

  /// The scroll capture's and screen recording's overlay strings.
  CaptureTexts get scrollCapture;
  CaptureTexts get recording;
}

/// Clipboard Manager: while `clipboardManager.enabled`, every copy is
/// recorded in a [ClipStore], and the panel hotkey (⇧⌘V) opens the floating
/// history panel, which pastes a clip into the app it opened over. The
/// screenshot, scroll capture and screen recording hotkeys (⇧⌘A/S/R) put
/// their result on the clipboard, so it is recorded like a copy.
///
/// The monitor polls every 500 ms: a cheap change count first, then the full
/// read; [ClipboardMonitorLogic] decides. A copy that is already in the
/// history moves it to the front instead of adding a duplicate. Our own
/// writes (copy / paste from the history) are never recorded.
class ClipboardManager extends ChangeNotifier {
  ClipboardManager({
    required this.store,
    required this.source,
    required this.settings,
    required this.texts,
    this.panel = const NoClipboardPanel(),
    this.capture = const NoScreenCapture(),
    this.files = const NoFileOpener(),
    this.setHotkeyAction,
    this.hotkeyLabel,
    this.pollInterval = const Duration(milliseconds: 500),
    DateTime Function()? clock,
  }) : _clock = clock ?? DateTime.now,
       logic = ClipboardMonitorLogic(now: clock) {
    settings.addListener(_refresh);
    _panelEvents = panel.events.listen(_onPanelEvent);
    _refresh();
  }

  /// Panel cards are capped; search narrows the full history.
  static const panelLimit = 200;

  /// Show-on-copy panels close by themselves after this long.
  static const showOnCopyDuration = Duration(seconds: 3);

  final ClipStore store;
  final ClipboardSource source;
  final ClipboardSettings settings;
  final ClipboardTexts texts;
  final ClipboardPanel panel;
  final ScreenCapture capture;

  /// Opens a file clip's files (a recording, say) or shows them in Finder.
  final FileOpener files;

  /// Registers (or with null, removes) a hotkey feature's handler.
  final void Function(String featureId, void Function()? onPressed)?
  setHotkeyAction;

  /// The panel hotkey as shown to the user ("⇧⌘V").
  final String Function()? hotkeyLabel;
  final Duration pollInterval;
  final DateTime Function() _clock;
  final ClipboardMonitorLogic logic;

  final _openRequests = StreamController<void>.broadcast();
  StreamSubscription<PanelEvent>? _panelEvents;
  Timer? _poll, _copyHide;
  bool _running = false, _polling = false, _disposed = false;
  bool _panelVisible = false;
  String _panelQuery = '';
  ClipFilter? _panelFilter;

  bool get isRunning => _running;
  bool get richFormats => source.richFormats;
  bool get hasPanel => panel.supported;

  /// "Open app" on the panel: the window should show the Clipboard page.
  Stream<void> get openRequests => _openRequests.stream;

  /// Every clip in the store's order (empty while off).
  List<ClipMeta> get clips => _running ? store.all() : const [];

  // ---- lifecycle ----

  void _refresh() {
    if (_disposed) return;
    final enabled = settings.clipboardEnabled;
    if (enabled && !_running) {
      _start();
    } else if (!enabled && _running) {
      _stop();
    } else if (_running) {
      // The cap may have been lowered.
      if (store.enforceLimit(settings.clipboardMaxClips) > 0) _changed();
    }
  }

  void _start() {
    _running = true;
    store.load();
    store.enforceLimit(settings.clipboardMaxClips);
    _poll = Timer.periodic(pollInterval, (_) => unawaited(pollOnce()));
    _setHotkeys(on: true);
    _log.info('started (${store.length} clips)');
    notifyListeners();
  }

  void _stop() {
    _running = false;
    _poll?.cancel();
    _poll = null;
    _setHotkeys(on: false);
    unawaited(hidePanel());
    store.flush();
    _log.info('stopped');
    notifyListeners();
  }

  void _setHotkeys({required bool on}) {
    final set = setHotkeyAction;
    if (set == null) return;
    set('clipboardPanel', on ? togglePanel : null);
    if (!capture.supported) return;
    set('clipboardScreenshot', on ? () => unawaited(screenshot()) : null);
    set('clipboardScrollCapture', on ? () => unawaited(scrollCapture()) : null);
    set(
      'clipboardScreenRecording',
      on ? () => unawaited(toggleRecording()) : null,
    );
  }

  /// Runs [body] without recording the clipboard changes it makes —
  /// dictation pastes through the clipboard (sets the text, presses Cmd+V,
  /// restores the old content), and neither the text nor the restored copy
  /// is a user copy.
  Future<T> withoutRecording<T>(Future<T> Function() body) async {
    logic.suppressFor(const Duration(seconds: 10));
    try {
      return await body();
    } finally {
      try {
        if (_running) {
          logic.observeChangeCount(await source.changeCount());
          logic.commitSilently();
        }
      } finally {
        logic.clearSuppression();
      }
    }
  }

  // ---- monitor ----

  /// One poll (the timer calls this every [pollInterval]).
  @visibleForTesting
  Future<void> pollOnce() async {
    if (!_running || _polling) return;
    _polling = true;
    try {
      final count = await source.changeCount();
      if (!_running) return;
      if (logic.isSuppressed) {
        logic.observeChangeCount(count);
        logic.commitSilently();
        return;
      }
      if (!logic.observeChangeCount(count)) return;
      final result = await source.read();
      if (!_running) return;
      if (result == null) {
        _log.warn('read failed change:$count, retrying');
        return;
      }
      final app = await source.frontmostAppName();
      // Stopped, or dictation started pasting while this poll was reading.
      if (!_running || logic.isSuppressed) return;
      final d = logic.decide(
        result,
        app == null || app.isEmpty ? null : app,
        settings.clipboardIgnoredApps,
      );
      if (!d.ingest) {
        if (d.reason != 'retry_pending') {
          _log.debug('skipped kind:${result.kind} reason:${d.reason}');
        }
        return;
      }
      _ingest(d.clip!, d.sourceApp);
    } catch (e, st) {
      _log.error('poll failed', e, st);
    } finally {
      _polling = false;
    }
  }

  void _ingest(ClassifiedClip clip, String? sourceApp) {
    final existing = store.findByHash(clip.contentHash);
    if (existing != null) {
      store.touch(existing.id);
      _log.info(
        'duplicate touched id:${existing.id} type:${clip.contentType.wire}',
      );
      _changed();
      return;
    }
    final meta = store.insert(
      contentType: clip.contentType,
      textContent: clip.textContent,
      imagePng: clip.imagePng,
      contentHash: clip.contentHash,
      sourceApp: sourceApp,
      representations: clip.representations,
    );
    store.enforceLimit(settings.clipboardMaxClips);
    _log.info(
      'captured id:${meta.id} type:${clip.contentType.wire} reps:${clip.representations.length} '
      'text:${clip.textContent?.length ?? 0} image:${clip.imagePng?.length ?? 0}',
    );
    if (meta.hasImage) {
      unawaited(
        store.makeThumbnail(meta.id).then((made) {
          if (made && _running) _changed();
        }),
      );
    }
    _changed();
    // New clips only; a repeated copy just reorders the history.
    if (settings.clipboardShowOnCopy && panel.supported && !_panelVisible) {
      unawaited(showPanel(focus: false, reason: 'show on copy'));
    }
  }

  void _changed() {
    if (_disposed) return;
    notifyListeners();
    if (_panelVisible) unawaited(panel.update(panelState()));
  }

  // ---- writes ----

  /// Marks our own write so the monitor skips it; the change count after a
  /// successful write is the watermark beyond which a change is the user's.
  Future<bool> _guardedWrite(
    Future<ClipboardWriteResult> Function() write,
  ) async {
    logic.markSelfTriggered();
    var written = false;
    try {
      final r = await write();
      written = r.success;
      if (written && r.changeCount != null) {
        logic.setSelfTriggerWatermark(r.changeCount!);
      }
    } finally {
      if (!written) logic.clearSelfTrigger();
    }
    return written;
  }

  /// Puts [clip] back on the clipboard. The flavours captured with the copy
  /// win; several files go back as file URLs (the captured flavours only
  /// hold the first); then the image, then the text. [plain] writes only
  /// the text.
  Future<bool> _writeClip(ClipMeta clip, {bool plain = false}) async {
    final text = clip.textContent;
    if (plain) {
      return clip.hasText && await _guardedWrite(() => source.writeText(text!));
    }
    final files = clipFilePaths(clip);
    if (files.length > 1) {
      return _guardedWrite(
        () => source.writeFormats(const [], filePaths: files),
      );
    }
    final reps = store.representations(clip.id);
    if (reps.isNotEmpty && source.richFormats) {
      return _guardedWrite(() => source.writeFormats(reps));
    }
    if (files.isNotEmpty) {
      return _guardedWrite(
        () => source.writeFormats(const [], filePaths: files),
      );
    }
    if (clip.contentType == ClipContentType.image) {
      final png = store.imageBytes(clip.id);
      if (png == null || png.isEmpty) return false;
      return _guardedWrite(
        () => source.writeFormats([ClipRepresentation('public.png', png)]),
      );
    }
    return clip.hasText && await _guardedWrite(() => source.writeText(text!));
  }

  /// Copies a clip back to the clipboard and moves it to the front.
  Future<bool> copyClip(int id, {bool plain = false}) async {
    final clip = store.get(id);
    if (clip == null || !_running) return false;
    final ok = await _writeClip(clip, plain: plain);
    if (ok) {
      store.touch(id);
      _changed();
    }
    return ok;
  }

  /// Writes the clip, then the panel hides and Cmd+V goes to the app it was
  /// opened over. A failed write keeps the panel up with a message.
  Future<bool> pasteClip(int id, {bool plain = false}) async {
    final clip = store.get(id);
    if (clip == null || !_running) return false;
    if (plain && !clip.hasText) return false;
    if (!await _writeClip(clip, plain: plain)) {
      _log.warn('paste: nothing written id:$id');
      await panel.toast(texts.pasteFailed);
      return false;
    }
    final ok = await panel.pasteToTarget();
    _log.info(
      'pasted id:$id type:${clip.contentType.wire} plain:$plain ok:$ok',
    );
    if (ok) {
      // The panel hid itself for the paste.
      _copyHide?.cancel();
      _panelVisible = false;
      _resetPanelSession();
      store.touch(id);
      _changed();
    }
    return ok;
  }

  /// Opens a file clip's files with their default app, or with [reveal]
  /// shows them in Finder. False when it is not a file clip or a file is
  /// gone.
  Future<bool> openClip(int id, {bool reveal = false}) async {
    final clip = store.get(id);
    final paths = clip == null ? const <String>[] : clipFilePaths(clip);
    if (paths.isEmpty) return false;
    final ok = reveal ? await files.reveal(paths) : await files.open(paths);
    _log.info('${reveal ? 'revealed' : 'opened'} id:$id ok:$ok');
    return ok;
  }

  bool togglePin(int id) {
    final pinned = store.togglePin(id);
    if (pinned == null) return false;
    _changed();
    return true;
  }

  bool deleteClip(int id) {
    final ok = store.delete(id);
    if (ok) _changed();
    return ok;
  }

  int deleteClips(Iterable<int> ids) {
    final n = store.deleteMany(ids);
    if (n > 0) _changed();
    return n;
  }

  /// Deletes every unpinned clip.
  int clearHistory() {
    final n = store.clearHistory();
    _changed();
    return n;
  }

  /// Deletes everything, pinned clips included.
  int clearAll() {
    store.load();
    final n = store.clearAll();
    _changed();
    return n;
  }

  /// How many clips lowering the cap to [maxClips] would delete.
  int evictionCount(int maxClips) {
    if (!_running) return 0;
    final unpinned = store.counts().total - store.counts().pinned;
    return unpinned > maxClips ? unpinned - maxClips : 0;
  }

  // ---- captures ----

  /// The screenshot hotkey.
  Future<CaptureStatus> screenshot() =>
      _capture('screenshot', capture.screenshot);

  /// The scroll capture hotkey; pressed again while capturing, it finishes.
  Future<CaptureStatus> scrollCapture() => _capture(
    'scroll capture',
    () => capture.scrollCapture(texts.scrollCapture),
  );

  /// The screen recording hotkey; pressed again while recording, it stops.
  Future<CaptureStatus> toggleRecording() =>
      _capture('recording', () => capture.recording(texts.recording));

  /// Runs a capture; once its result is on the clipboard the panel shows
  /// briefly (as on copy), where the new clip appears.
  Future<CaptureStatus> _capture(
    String what,
    Future<CaptureStatus> Function() run,
  ) async {
    if (!_running) return CaptureStatus.unsupported;
    if (_panelVisible) await hidePanel();
    final status = await run();
    _log.info('$what: ${status.name}');
    if (status == CaptureStatus.done && _running && !_panelVisible) {
      // Takes the capture in now rather than at the next poll.
      await pollOnce();
      await showPanel(focus: false, reason: what);
    }
    return status;
  }

  // ---- panel ----

  /// The panel's cards for its current search and filter.
  @visibleForTesting
  PanelState panelState() {
    final now = _clock();
    final all = store.all();
    final matching = filterClips(searchClips(all, _panelQuery), _panelFilter);
    final shown = matching.take(panelLimit);
    return (
      clips: [
        for (final c in shown)
          (
            id: c.id,
            type:
                c.contentType == ClipContentType.text &&
                    isJsonText(c.textContent)
                ? 'json'
                : c.contentType.wire,
            typeLabel: texts.typeLabel(c),
            text: _cut(c.textContent ?? '', 2000),
            files: clipFilePaths(c).map(fileBaseName).toList(),
            imagePath: store.listImage(c.id)?.path,
            pinned: c.isPinned,
            meta: texts.metaLine(c, now),
          ),
      ],
      query: _panelQuery,
      filter: _panelFilter?.name,
      footer: texts.footer(
        matching.length,
        matching.where((c) => c.isPinned).length,
        pinnedFilter: _panelFilter == ClipFilter.pinned,
      ),
      // Clear All wipes every unpinned clip, so only over the full list.
      canClear: _panelQuery.trim().isEmpty && _panelFilter == null,
      texts: texts.panel(hotkeyLabel?.call() ?? ''),
    );
  }

  static String _cut(String s, int max) =>
      s.length <= max ? s : s.substring(0, max);

  /// [reason] is logged: what opened the panel.
  Future<void> showPanel({
    bool focus = true,
    String reason = 'requested',
  }) async {
    if (!_running || !panel.supported) return;
    _log.info(
      'panel shown: $reason (focus:$focus, show on copy:${settings.clipboardShowOnCopy})',
    );
    _copyHide?.cancel();
    if (!focus) {
      _copyHide = Timer(showOnCopyDuration, () => unawaited(hidePanel()));
    }
    _panelVisible = true;
    await panel.show(panelState(), focus: focus);
  }

  Future<void> hidePanel() async {
    _copyHide?.cancel();
    if (!_panelVisible) return;
    _panelVisible = false;
    _resetPanelSession();
    await panel.hide();
  }

  /// The panel hotkey.
  void togglePanel() =>
      unawaited(_panelVisible ? hidePanel() : showPanel(reason: 'hotkey'));

  void _resetPanelSession() {
    _panelQuery = '';
    _panelFilter = null;
  }

  void _onPanelEvent(PanelEvent e) {
    if (_disposed) return;
    switch (e) {
      case PanelQuery(:final query):
        _panelQuery = query;
        if (_panelVisible) unawaited(panel.update(panelState()));
      case PanelFilter(:final filter):
        _panelFilter = ClipFilter.parse(filter);
        if (_panelVisible) unawaited(panel.update(panelState()));
      case PanelClipAction(:final action, :final id):
        _copyHide?.cancel();
        switch (action) {
          case 'paste':
            unawaited(pasteClip(id));
          case 'pastePlain':
            unawaited(pasteClip(id, plain: true));
          case 'copy':
            unawaited(
              copyClip(id).then((ok) async {
                if (ok) {
                  await hidePanel();
                } else {
                  await panel.toast(texts.copyFailed);
                }
              }),
            );
          case 'pin':
            if (!togglePin(id)) unawaited(panel.toast(texts.pinFailed));
          case 'open' || 'reveal':
            unawaited(
              openClip(id, reveal: action == 'reveal').then((ok) async {
                if (ok) {
                  await hidePanel();
                } else {
                  await panel.toast(texts.openFailed);
                }
              }),
            );
          case 'delete':
            deleteClip(id);
        }
      case PanelSignal(:final name):
        switch (name) {
          case 'clearHistory':
            clearHistory();
          case 'openApp':
            unawaited(hidePanel());
            _openRequests.add(null);
          case 'hover':
            // The pointer is on a show-on-copy panel: it stays.
            _copyHide?.cancel();
          case 'hidden':
            // Closed natively (Esc, click elsewhere, paste).
            _copyHide?.cancel();
            _panelVisible = false;
            _resetPanelSession();
        }
    }
  }

  @override
  void dispose() {
    _disposed = true;
    settings.removeListener(_refresh);
    _poll?.cancel();
    _copyHide?.cancel();
    unawaited(_panelEvents?.cancel());
    unawaited(_openRequests.close());
    store.dispose();
    super.dispose();
  }
}
