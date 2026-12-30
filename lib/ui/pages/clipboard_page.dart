import 'dart:async';
import 'dart:io';
import 'dart:math';

import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:flutter/services.dart';

import '../../app/settings_repository.dart';
import '../../core/clipboard/clip_list.dart';
import '../../core/clipboard/monitor_logic.dart';
import '../../core/hotkeys/hotkey_config.dart';
import '../../l10n/app_localizations.dart';
import '../../services/clipboard/clipboard_manager.dart';
import '../clipboard/clipboard_settings_dialog.dart';
import '../clipboard/clipboard_texts.dart';
import '../theme/tokens.dart';
import '../widgets/components.dart';

/// The Clipboard page: search and type filters
/// over the history in one of two views, kept across launches: a list grouped
/// Pinned / Today / Yesterday / Earlier with the selected clip shown on the
/// right (Copy, Copy as plain text, Pin, Delete), or a grid of thumbnail cards.
/// ↑/↓ select, ⌘C copies, ⌫ deletes, / searches.
class ClipboardPage extends StatefulWidget {
  const ClipboardPage({
    super.key,
    required this.manager,
    required this.settings,
    required this.hotkeys,
    this.clock,
  });
  final ClipboardManager manager;
  final SettingsRepository settings;
  final HotkeyConfigService hotkeys;
  final DateTime Function()? clock;

  @override
  State<ClipboardPage> createState() => _ClipboardPageState();
}

class _ClipboardPageState extends State<ClipboardPage> {
  final _search = TextEditingController();
  final _searchFocus = FocusNode();
  final _listFocus = FocusNode();
  Timer? _debounce, _tick;
  String _query = '';
  ClipFilter? _filter;
  int? _selected;

  ClipboardManager get m => widget.manager;
  DateTime _now() => (widget.clock ?? DateTime.now)();

  @override
  void initState() {
    super.initState();
    // Keeps the relative times fresh.
    _tick = Timer.periodic(const Duration(seconds: 30), (_) {
      if (mounted) setState(() {});
    });
  }

  @override
  void dispose() {
    _debounce?.cancel();
    _tick?.cancel();
    _search.dispose();
    _searchFocus.dispose();
    _listFocus.dispose();
    super.dispose();
  }

  bool get _narrowed =>
      _query.trim().isNotEmpty ||
      _search.text.trim().isNotEmpty ||
      _filter != null;

  List<ClipMeta> _visible() =>
      filterClips(searchClips(m.clips, _query), _filter);

  /// The selected clip: follows its id, else the first one.
  ClipMeta? _resolve(List<ClipMeta> clips) {
    if (clips.isEmpty) return null;
    return clips.where((c) => c.id == _selected).firstOrNull ?? clips.first;
  }

  void _onSearch(String v) {
    _debounce?.cancel();
    _debounce = Timer(const Duration(milliseconds: 200), () {
      if (mounted) setState(() => _query = v);
    });
  }

  void _toast(String text) => ScaffoldMessenger.of(context).showSnackBar(
    SnackBar(content: Text(text), duration: const Duration(seconds: 2)),
  );

  Future<void> _copy(ClipMeta clip, {bool plain = false}) async {
    final l = AppLocalizations.of(context);
    final ok = await m.copyClip(clip.id, plain: plain);
    if (mounted) _toast(ok ? l.cbCopied : l.cbCopyFailed);
  }

  Future<void> _open(ClipMeta clip, {bool reveal = false}) async {
    final l = AppLocalizations.of(context);
    final ok = await m.openClip(clip.id, reveal: reveal);
    if (!ok && mounted) _toast(l.cbOpenFailed);
  }

  void _delete(ClipMeta clip, List<ClipMeta> visible) {
    final next = selectionAfterDelete(visible, clip.id);
    m.deleteClip(clip.id);
    setState(() => _selected = next);
  }

  Future<void> _clearHistory() async {
    final l = AppLocalizations.of(context);
    final ok = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(l.cbClearConfirmTitle),
        content: Text(l.cbClearConfirmMessage),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: Text(l.cancel),
          ),
          FilledButton(
            key: const Key('cb-clear-confirm'),
            onPressed: () => Navigator.pop(context, true),
            child: Text(l.cbClearHistory),
          ),
        ],
      ),
    );
    if (ok == true) m.clearHistory();
  }

  KeyEventResult _onKey(FocusNode node, KeyEvent e, List<ClipMeta> visible) {
    if (e is! KeyDownEvent && e is! KeyRepeatEvent) {
      return KeyEventResult.ignored;
    }
    final clip = _resolve(visible);
    final meta =
        HardwareKeyboard.instance.isMetaPressed ||
        HardwareKeyboard.instance.isControlPressed;
    switch (e.logicalKey) {
      case LogicalKeyboardKey.arrowDown || LogicalKeyboardKey.arrowUp:
        final next = moveSelection(
          visible,
          clip?.id,
          e.logicalKey == LogicalKeyboardKey.arrowDown ? 1 : -1,
        );
        setState(() => _selected = next);
        return KeyEventResult.handled;
      case LogicalKeyboardKey.keyC when meta && clip != null:
        unawaited(_copy(clip));
        return KeyEventResult.handled;
      case LogicalKeyboardKey.backspace || LogicalKeyboardKey.delete
          when clip != null:
        _delete(clip, visible);
        return KeyEventResult.handled;
      case LogicalKeyboardKey.slash:
        _searchFocus.requestFocus();
        return KeyEventResult.handled;
    }
    return KeyEventResult.ignored;
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: Listenable.merge([m, widget.settings]),
    builder: (context, _) {
      final l = AppLocalizations.of(context);
      final c = AudarColors.of(context);
      return LayoutBuilder(
        builder: (context, box) {
          final side = box.maxWidth > AudarTokens.contentMaxWidth + 56
              ? (box.maxWidth - AudarTokens.contentMaxWidth) / 2
              : 28.0;
          return Padding(
            padding: EdgeInsets.fromLTRB(side, AudarTokens.s2, side, 20),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                PageHeader(
                  title: l.navClipboard,
                  subtitle: Text(l.cbSubtitle),
                  actions: [
                    if (m.isRunning && m.hasPanel)
                      OutlinedButton.icon(
                        key: const Key('cb-open-panel'),
                        onPressed: () =>
                            unawaited(m.showPanel(reason: 'clipboard page')),
                        icon: const Icon(
                          Icons.view_carousel_outlined,
                          size: 16,
                        ),
                        label: Text(l.cbOpenPanel),
                      ),
                    OutlinedButton.icon(
                      key: const Key('cb-settings'),
                      onPressed: () => showClipboardSettings(
                        context,
                        settings: widget.settings,
                        manager: m,
                      ),
                      icon: const Icon(Icons.tune_rounded, size: 16),
                      label: Text(l.cbSettings),
                    ),
                  ],
                ),
                if (!widget.settings.clipboardEnabled)
                  _EnableCard(
                    onEnable: () => widget.settings.clipboardEnabled = true,
                  )
                else ...[
                  _ShortcutHint(manager: m, hotkeys: widget.hotkeys),
                  Expanded(child: _history(context, l, c)),
                ],
              ],
            ),
          );
        },
      );
    },
  );

  Widget _history(BuildContext context, AppLocalizations l, AudarColors c) {
    final all = m.clips;
    final visible = _visible();
    final selected = _resolve(visible);
    final now = _now();
    if (all.isEmpty && !_narrowed) {
      return _EmptyState(onCopySample: (t) => unawaited(_copySample(t)));
    }
    final counts = (
      total: visible.length,
      pinned: visible.where((x) => x.isPinned).length,
    );
    final grid = widget.settings.clipboardGridView;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            Expanded(
              child: SizedBox(
                height: 36,
                child: TextField(
                  key: const Key('cb-search'),
                  controller: _search,
                  focusNode: _searchFocus,
                  onChanged: _onSearch,
                  style: const TextStyle(fontSize: AudarTokens.fsBase),
                  decoration: InputDecoration(
                    hintText: l.cbSearchPlaceholder,
                    prefixIcon: Icon(
                      Icons.search_rounded,
                      size: 18,
                      color: c.muted,
                    ),
                    isDense: true,
                    contentPadding: const EdgeInsets.symmetric(vertical: 8),
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(
                        AudarTokens.radiusButton,
                      ),
                      borderSide: BorderSide(color: c.hairlineStrong),
                    ),
                    enabledBorder: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(
                        AudarTokens.radiusButton,
                      ),
                      borderSide: BorderSide(color: c.hairlineStrong),
                    ),
                  ),
                ),
              ),
            ),
            const SizedBox(width: 12),
            _ViewToggle(
              grid: grid,
              onChanged: (v) => widget.settings.clipboardGridView = v,
            ),
          ],
        ),
        const SizedBox(height: 10),
        Wrap(
          spacing: 6,
          runSpacing: 6,
          children: [
            for (final f in <ClipFilter?>[null, ...ClipFilter.values])
              ChoiceChip(
                key: Key('cb-filter-${f?.name ?? 'all'}'),
                label: Text(clipFilterLabel(l, f)),
                selected: _filter == f,
                showCheckmark: false,
                visualDensity: VisualDensity.compact,
                onSelected: (_) => setState(() => _filter = f),
              ),
          ],
        ),
        if (!m.richFormats)
          Padding(
            padding: const EdgeInsets.only(top: 8),
            child: Text(
              l.cbTextOnly,
              style: TextStyle(fontSize: AudarTokens.fsSm, color: c.muted),
            ),
          ),
        const SizedBox(height: 12),
        Expanded(
          child: Container(
            decoration: BoxDecoration(
              border: Border.all(color: c.hairline),
              borderRadius: BorderRadius.circular(AudarTokens.radiusCard),
            ),
            clipBehavior: Clip.antiAlias,
            child: grid
                ? Focus(
                    focusNode: _listFocus,
                    onKeyEvent: (node, e) => _onKey(node, e, visible),
                    child: visible.isEmpty
                        ? Center(
                            child: Text(
                              l.cbEmptySearch,
                              style: TextStyle(color: c.muted),
                            ),
                          )
                        : _ClipGrid(
                            clips: visible,
                            selectedId: selected?.id,
                            now: now,
                            thumbFile: m.store.thumbFile,
                            imageFile: m.store.imageFile,
                            onSelect: (id) {
                              _listFocus.requestFocus();
                              setState(() => _selected = id);
                            },
                            onCopy: (clip) => unawaited(_copy(clip)),
                            onPin: (clip) => m.togglePin(clip.id),
                            onDelete: (clip) => _delete(clip, visible),
                          ),
                  )
                : LayoutBuilder(
                    // At most 45% of the module, so a narrow
                    // window still leaves the detail room for its actions.
                    builder: (context, split) => Row(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        SizedBox(
                          width: min(280, split.maxWidth * 0.45),
                          child: Focus(
                            focusNode: _listFocus,
                            onKeyEvent: (node, e) => _onKey(node, e, visible),
                            child: visible.isEmpty
                                ? Center(
                                    child: Text(
                                      l.cbEmptySearch,
                                      style: TextStyle(color: c.muted),
                                    ),
                                  )
                                : _ClipList(
                                    clips: visible,
                                    selectedId: selected?.id,
                                    now: now,
                                    onSelect: (id) {
                                      _listFocus.requestFocus();
                                      setState(() => _selected = id);
                                    },
                                  ),
                          ),
                        ),
                        VerticalDivider(width: 1, color: c.hairline),
                        Expanded(
                          child: selected == null
                              ? Center(
                                  child: Text(
                                    l.cbSelectHint,
                                    style: TextStyle(color: c.muted),
                                  ),
                                )
                              : _ClipDetail(
                                  key: ValueKey(selected.id),
                                  clip: selected,
                                  image: m.store.imageFile(selected.id),
                                  now: now,
                                  onCopy: (plain) =>
                                      unawaited(_copy(selected, plain: plain)),
                                  onOpen: (reveal) => unawaited(
                                    _open(selected, reveal: reveal),
                                  ),
                                  onPin: () => m.togglePin(selected.id),
                                  onDelete: () => _delete(selected, visible),
                                ),
                        ),
                      ],
                    ),
                  ),
          ),
        ),
        Padding(
          padding: const EdgeInsets.only(top: 10),
          child: Row(
            children: [
              Expanded(
                child: Text(
                  [
                    l.cbFooterCount(counts.total),
                    if (counts.pinned > 0 && _filter != ClipFilter.pinned)
                      l.cbFooterPinned(counts.pinned),
                  ].join(' · '),
                  key: const Key('cb-footer-count'),
                  style: TextStyle(fontSize: AudarTokens.fsSm, color: c.muted),
                ),
              ),
              // Clears every unpinned clip, so only over the unnarrowed list.
              if (!_narrowed)
                TextButton(
                  key: const Key('cb-clear-history'),
                  onPressed: () => unawaited(_clearHistory()),
                  child: Text(l.cbClearHistory),
                ),
            ],
          ),
        ),
      ],
    );
  }

  Future<void> _copySample(String text) async {
    // A real copy, so it lands in the history like any other.
    await Clipboard.setData(ClipboardData(text: text));
  }
}

class _EnableCard extends StatelessWidget {
  const _EnableCard({required this.onEnable});
  final VoidCallback onEnable;

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    final c = AudarColors.of(context);
    return Container(
      padding: const EdgeInsets.all(24),
      decoration: BoxDecoration(
        color: c.panel,
        borderRadius: BorderRadius.circular(AudarTokens.radiusCard),
      ),
      child: Row(
        children: [
          IconTile(LucideIcons.clipboardList, size: 44, background: c.bg),
          const SizedBox(width: 16),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  l.cbOffTitle,
                  style: TextStyle(
                    fontSize: AudarTokens.fsLg,
                    fontWeight: FontWeight.w600,
                    color: c.ink,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  l.cbOffHint,
                  style: TextStyle(
                    fontSize: AudarTokens.fsSm,
                    color: c.muted,
                    height: 1.45,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(width: 16),
          FilledButton(
            key: const Key('cb-enable'),
            onPressed: onEnable,
            child: Text(l.cbTurnOn),
          ),
        ],
      ),
    );
  }
}

/// "Open clipboard panel  ⇧⌘V" above the history (macOS).
class _ShortcutHint extends StatelessWidget {
  const _ShortcutHint({required this.manager, required this.hotkeys});
  final ClipboardManager manager;
  final HotkeyConfigService hotkeys;

  @override
  Widget build(BuildContext context) {
    if (!manager.hasPanel) return const SizedBox.shrink();
    final l = AppLocalizations.of(context);
    final c = AudarColors.of(context);
    final bindings = hotkeys.getFeatureBindings('clipboardPanel');
    return Padding(
      padding: const EdgeInsets.only(bottom: 16),
      child: Row(
        children: [
          Icon(Icons.keyboard_command_key_rounded, size: 16, color: c.muted),
          const SizedBox(width: 8),
          Text(
            l.cbPanelShortcut,
            style: TextStyle(
              fontSize: AudarTokens.fsBase,
              fontWeight: FontWeight.w600,
              color: c.ink,
            ),
          ),
          const SizedBox(width: 10),
          if (bindings.isEmpty)
            Text(
              l.cbPanelShortcutOff,
              style: TextStyle(fontSize: AudarTokens.fsSm, color: c.muted),
            )
          else
            KeyCap(
              hotkeys.displayLabel(bindings.first),
              key: const Key('cb-panel-hotkey'),
            ),
          const SizedBox(width: 12),
          Expanded(
            child: Text(
              l.cbPanelShortcutHint,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(fontSize: AudarTokens.fsSm, color: c.muted),
            ),
          ),
        ],
      ),
    );
  }
}

class _EmptyState extends StatelessWidget {
  const _EmptyState({required this.onCopySample});
  final ValueChanged<String> onCopySample;

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    final c = AudarColors.of(context);
    // Centred when there is room; scrolls instead of overflowing in a short
    // window.
    return LayoutBuilder(
      builder: (context, box) => SingleChildScrollView(
        child: ConstrainedBox(
          constraints: BoxConstraints(minHeight: box.maxHeight),
          child: Center(child: _body(context, l, c)),
        ),
      ),
    );
  }

  Widget _body(BuildContext context, AppLocalizations l, AudarColors c) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: AudarTokens.s4),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 460),
        child: Column(
          key: const Key('cb-empty'),
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(LucideIcons.clipboardList, size: 34, color: c.muted2),
            const SizedBox(height: 14),
            Text(
              l.cbEmptyTitle,
              style: TextStyle(
                fontSize: AudarTokens.fsLg,
                fontWeight: FontWeight.w600,
                color: c.ink,
              ),
            ),
            const SizedBox(height: 6),
            Text(
              l.cbEmptyHint,
              textAlign: TextAlign.center,
              style: TextStyle(
                fontSize: AudarTokens.fsSm,
                color: c.muted,
                height: 1.5,
              ),
            ),
            const SizedBox(height: 18),
            Container(
              padding: const EdgeInsets.fromLTRB(14, 10, 6, 10),
              decoration: BoxDecoration(
                color: c.panel,
                border: Border.all(color: c.hairline),
                borderRadius: BorderRadius.circular(AudarTokens.radiusButton),
              ),
              child: Row(
                children: [
                  Expanded(
                    child: Text(
                      l.cbSampleText,
                      style: TextStyle(
                        fontSize: AudarTokens.fsSm,
                        color: c.ink2,
                      ),
                    ),
                  ),
                  TextButton(
                    key: const Key('cb-copy-sample'),
                    onPressed: () => onCopySample(l.cbSampleText),
                    child: Text(l.cbCopySample),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _ClipList extends StatelessWidget {
  const _ClipList({
    required this.clips,
    required this.selectedId,
    required this.now,
    required this.onSelect,
  });
  final List<ClipMeta> clips;
  final int? selectedId;
  final DateTime now;
  final ValueChanged<int> onSelect;

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    final c = AudarColors.of(context);
    final items = <Object>[];
    ClipGroup? current;
    for (final clip in clips) {
      final g = clipGroup(clip, now);
      if (g != current) {
        items.add(g);
        current = g;
      }
      items.add(clip);
    }
    return ListView.builder(
      itemCount: items.length,
      padding: const EdgeInsets.symmetric(vertical: 6),
      itemBuilder: (context, i) {
        final item = items[i];
        if (item is ClipGroup) {
          return Padding(
            padding: const EdgeInsets.fromLTRB(16, 10, 16, 4),
            child: Text(
              switch (item) {
                ClipGroup.pinned => l.cbGroupPinned,
                ClipGroup.today => l.cbGroupToday,
                ClipGroup.yesterday => l.cbGroupYesterday,
                ClipGroup.earlier => l.cbGroupEarlier,
              }.toUpperCase(),
              style: monoCaps(c),
            ),
          );
        }
        final clip = item as ClipMeta;
        final selected = clip.id == selectedId;
        final preview = clipPreviewLine(clip);
        return Padding(
          padding: const EdgeInsets.symmetric(horizontal: 6),
          child: Material(
            color: selected ? c.panel2 : Colors.transparent,
            borderRadius: BorderRadius.circular(AudarTokens.radiusChip),
            child: InkWell(
              key: Key('cb-row-${clip.id}'),
              borderRadius: BorderRadius.circular(AudarTokens.radiusChip),
              onTap: () => onSelect(clip.id),
              child: Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: 10,
                  vertical: 8,
                ),
                child: Row(
                  children: [
                    Icon(_typeIcon(clip), size: 16, color: c.muted),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            preview.isEmpty ? clipTypeLabel(l, clip) : preview,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontSize: AudarTokens.fsBase,
                              color: c.ink,
                              fontWeight: FontWeight.w500,
                            ),
                          ),
                          const SizedBox(height: 2),
                          Text(
                            [
                              if (clip.sourceApp?.trim().isNotEmpty ?? false)
                                clip.sourceApp!.trim(),
                              clipAgeLabel(l, clip.createdAt, now),
                            ].join(' · '),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontSize: AudarTokens.fsXs,
                              color: c.muted,
                            ),
                          ),
                        ],
                      ),
                    ),
                    if (clip.isPinned)
                      Icon(Icons.push_pin_rounded, size: 14, color: c.muted),
                  ],
                ),
              ),
            ),
          ),
        );
      },
    );
  }
}

/// List / grid switch at the end of the search row: two icon buttons in a
/// tinted track.
class _ViewToggle extends StatelessWidget {
  const _ViewToggle({required this.grid, required this.onChanged});
  final bool grid;
  final ValueChanged<bool> onChanged;

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    final c = AudarColors.of(context);
    Widget button(bool isGrid, IconData icon, String label) {
      final on = grid == isGrid;
      return Tooltip(
        message: label,
        child: Semantics(
          label: label,
          selected: on,
          button: true,
          child: InkWell(
            key: Key(isGrid ? 'cb-view-grid' : 'cb-view-list'),
            onTap: () => onChanged(isGrid),
            borderRadius: BorderRadius.circular(AudarTokens.radiusChip),
            child: Container(
              width: 30,
              height: 26,
              decoration: BoxDecoration(
                color: on ? c.bg : Colors.transparent,
                border: Border.all(color: on ? c.hairline : Colors.transparent),
                borderRadius: BorderRadius.circular(AudarTokens.radiusChip),
              ),
              child: Icon(icon, size: 15, color: on ? c.ink : c.muted),
            ),
          ),
        ),
      );
    }

    return Container(
      padding: const EdgeInsets.all(2),
      decoration: BoxDecoration(
        color: c.panel2,
        borderRadius: BorderRadius.circular(AudarTokens.radiusChip),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          button(false, Icons.view_headline_rounded, l.cbViewList),
          const SizedBox(width: 2),
          button(true, Icons.grid_view_rounded, l.cbViewGrid),
        ],
      ),
    );
  }
}

/// Grid view: large-thumbnail cards, as many
/// columns of at least 168 px as fit; hovering a card shows Copy / Pin /
/// Delete. There is no detail pane in this view.
class _ClipGrid extends StatelessWidget {
  const _ClipGrid({
    required this.clips,
    required this.selectedId,
    required this.now,
    required this.thumbFile,
    required this.imageFile,
    required this.onSelect,
    required this.onCopy,
    required this.onPin,
    required this.onDelete,
  });
  final List<ClipMeta> clips;
  final int? selectedId;
  final DateTime now;
  final File Function(int id) thumbFile;
  final File Function(int id) imageFile;
  final ValueChanged<int> onSelect;
  final ValueChanged<ClipMeta> onCopy;
  final ValueChanged<ClipMeta> onPin;
  final ValueChanged<ClipMeta> onDelete;

  static const minCardWidth = 168.0;
  static const gap = 10.0;
  static const padding = 14.0;
  static const thumbHeight = 96.0;
  static const cardHeight = thumbHeight + 36;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, box) {
      final inner = box.maxWidth - padding * 2;
      final columns = max(1, ((inner + gap) / (minCardWidth + gap)).floor());
      return GridView.builder(
        padding: const EdgeInsets.all(padding),
        gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
          crossAxisCount: columns,
          mainAxisSpacing: gap,
          crossAxisSpacing: gap,
          mainAxisExtent: cardHeight,
        ),
        itemCount: clips.length,
        itemBuilder: (context, i) {
          final clip = clips[i];
          return _GridCard(
            clip: clip,
            selected: clip.id == selectedId,
            now: now,
            thumbFile: thumbFile,
            imageFile: imageFile,
            onSelect: () => onSelect(clip.id),
            onCopy: () => onCopy(clip),
            onPin: () => onPin(clip),
            onDelete: () => onDelete(clip),
          );
        },
      );
    },
  );
}

class _GridCard extends StatefulWidget {
  const _GridCard({
    required this.clip,
    required this.selected,
    required this.now,
    required this.thumbFile,
    required this.imageFile,
    required this.onSelect,
    required this.onCopy,
    required this.onPin,
    required this.onDelete,
  });
  final ClipMeta clip;
  final bool selected;
  final DateTime now;
  final File Function(int id) thumbFile;
  final File Function(int id) imageFile;
  final VoidCallback onSelect, onCopy, onPin, onDelete;

  @override
  State<_GridCard> createState() => _GridCardState();
}

class _GridCardState extends State<_GridCard> {
  bool _hover = false;

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    final c = AudarColors.of(context);
    final clip = widget.clip;
    final textual =
        clip.contentType == ClipContentType.text ||
        clip.contentType == ClipContentType.html;
    final placeholder = Container(
      color: c.panel,
      alignment: Alignment.center,
      child: Icon(_typeIcon(clip), size: 28, color: c.muted2),
    );
    final Widget thumb;
    if (textual) {
      final text = clip.textContent ?? '';
      thumb = Container(
        color: c.panel,
        padding: const EdgeInsets.fromLTRB(12, 10, 12, 0),
        alignment: Alignment.topLeft,
        child: ShaderMask(
          blendMode: BlendMode.dstIn,
          shaderCallback: (r) => const LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            stops: [0.62, 1],
            colors: [Colors.black, Colors.transparent],
          ).createShader(r),
          child: Text(
            text.length > 400 ? text.substring(0, 400) : text,
            overflow: TextOverflow.clip,
            style: TextStyle(fontSize: 12, height: 1.55, color: c.ink2),
          ),
        ),
      );
    } else if (clip.hasImage) {
      // The small thumbnail is made in the background; until then (or if it
      // was never made) the full-size image stands in.
      thumb = Image.file(
        widget.thumbFile(clip.id),
        fit: BoxFit.cover,
        errorBuilder: (context, _, _) => Image.file(
          widget.imageFile(clip.id),
          fit: BoxFit.cover,
          errorBuilder: (context, _, _) => placeholder,
        ),
      );
    } else {
      thumb = placeholder;
    }
    final subtitle = [
      if (clip.sourceApp?.trim().isNotEmpty ?? false) clip.sourceApp!.trim(),
      clipAgeLabel(l, clip.createdAt, widget.now),
    ].join(' · ');
    Widget action(
      String key,
      IconData icon,
      String label,
      VoidCallback onTap, {
      Color? hover,
    }) => Tooltip(
      message: label,
      child: InkWell(
        key: Key('$key-${clip.id}'),
        onTap: onTap,
        hoverColor: hover ?? c.panel2,
        borderRadius: BorderRadius.circular(AudarTokens.radiusChip),
        child: SizedBox(
          width: 24,
          height: 24,
          child: Icon(icon, size: 14, color: c.muted),
        ),
      ),
    );
    return MouseRegion(
      onEnter: (_) => setState(() => _hover = true),
      onExit: (_) => setState(() => _hover = false),
      child: GestureDetector(
        key: Key('cb-card-${clip.id}'),
        onTap: widget.onSelect,
        child: Container(
          decoration: BoxDecoration(
            color: c.bg,
            borderRadius: BorderRadius.circular(AudarTokens.radiusButton),
          ),
          // In front, or the thumbnail would paint over it.
          foregroundDecoration: BoxDecoration(
            border: Border.all(
              color: widget.selected
                  ? c.brandBlue
                  : _hover
                  ? c.hairlineStrong
                  : c.hairline,
            ),
            borderRadius: BorderRadius.circular(AudarTokens.radiusButton),
          ),
          clipBehavior: Clip.antiAlias,
          child: Stack(
            children: [
              Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  SizedBox(height: _ClipGrid.thumbHeight, child: thumb),
                  Expanded(
                    child: Container(
                      padding: const EdgeInsets.symmetric(horizontal: 10),
                      decoration: BoxDecoration(
                        border: Border(top: BorderSide(color: c.hairline)),
                      ),
                      child: Row(
                        children: [
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 5,
                              vertical: 1,
                            ),
                            decoration: BoxDecoration(
                              color: c.panel2,
                              borderRadius: BorderRadius.circular(
                                AudarTokens.radiusChip,
                              ),
                            ),
                            child: Text(
                              clipTypeLabel(l, clip).toUpperCase(),
                              style: monoCaps(c).copyWith(fontSize: 9),
                            ),
                          ),
                          const SizedBox(width: 6),
                          Expanded(
                            child: Text(
                              subtitle,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(fontSize: 11, color: c.muted),
                            ),
                          ),
                          if (clip.isPinned) ...[
                            const SizedBox(width: 6),
                            Icon(
                              Icons.push_pin_rounded,
                              size: 11,
                              color: c.muted,
                            ),
                          ],
                        ],
                      ),
                    ),
                  ),
                ],
              ),
              if (_hover)
                Positioned(
                  top: 6,
                  right: 6,
                  child: Container(
                    padding: const EdgeInsets.all(2),
                    decoration: BoxDecoration(
                      color: c.bg,
                      border: Border.all(color: c.hairline),
                      borderRadius: BorderRadius.circular(
                        AudarTokens.radiusChip,
                      ),
                    ),
                    child: Material(
                      type: MaterialType.transparency,
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          action(
                            'cb-card-copy',
                            Icons.copy_rounded,
                            l.cbCopy,
                            widget.onCopy,
                          ),
                          action(
                            'cb-card-pin',
                            clip.isPinned
                                ? Icons.push_pin_rounded
                                : Icons.push_pin_outlined,
                            clip.isPinned ? l.cbUnpin : l.cbPin,
                            widget.onPin,
                          ),
                          action(
                            'cb-card-delete',
                            Icons.delete_outline_rounded,
                            l.cbDelete,
                            widget.onDelete,
                            hover: c.dangerBg,
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

IconData _typeIcon(ClipMeta clip) => switch (clip.contentType) {
  ClipContentType.text =>
    isUrlText(clip.textContent)
        ? Icons.link_rounded
        : isJsonText(clip.textContent)
        ? Icons.data_object_rounded
        : Icons.notes_rounded,
  ClipContentType.html => Icons.text_format_rounded,
  ClipContentType.image => Icons.image_outlined,
  ClipContentType.filePath => Icons.insert_drive_file_outlined,
};

class _ClipDetail extends StatelessWidget {
  const _ClipDetail({
    super.key,
    required this.clip,
    required this.image,
    required this.now,
    required this.onCopy,
    required this.onOpen,
    required this.onPin,
    required this.onDelete,
  });
  final ClipMeta clip;
  final File image;
  final DateTime now;
  final ValueChanged<bool> onCopy;

  /// Opens a file clip's files; with true, shows them in Finder.
  final ValueChanged<bool> onOpen;
  final VoidCallback onPin;
  final VoidCallback onDelete;

  static const _compactBelow = 360.0;
  static const _compactBodyHeight = 140.0;

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    final c = AudarColors.of(context);
    final files = clipFilePaths(clip);
    final Widget body;
    if (clip.contentType == ClipContentType.image && clip.hasImage) {
      body = Center(
        child: Image.file(
          image,
          key: const Key('cb-detail-image'),
          fit: BoxFit.contain,
          errorBuilder: (context, _, _) =>
              Icon(Icons.broken_image_outlined, color: c.muted2),
        ),
      );
    } else if (files.isNotEmpty) {
      body = ListView(
        children: [
          for (final p in files)
            ListTile(
              dense: true,
              leading: Icon(
                Icons.insert_drive_file_outlined,
                size: 18,
                color: c.muted,
              ),
              title: Text(fileBaseName(p)),
              subtitle: Text(p, maxLines: 1, overflow: TextOverflow.ellipsis),
            ),
        ],
      );
    } else {
      body = SingleChildScrollView(
        child: SelectableText(
          clip.textContent ?? '',
          key: const Key('cb-detail-text'),
          style: clip.contentType == ClipContentType.text
              ? TextStyle(
                  fontFamily: AudarTokens.mono,
                  fontFamilyFallback: AudarTokens.monoFallback,
                  fontSize: AudarTokens.fsSm,
                  height: 1.55,
                  color: c.ink2,
                )
              : TextStyle(
                  fontSize: AudarTokens.fsBase,
                  height: 1.55,
                  color: c.ink2,
                ),
        ),
      );
    }
    return LayoutBuilder(
      builder: (context, box) {
        // Too short to give the body a usable share: scroll the whole pane with
        // the body at a fixed height rather than overflow the actions.
        final compact = box.maxHeight < _compactBelow;
        final column = Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 8,
                    vertical: 2,
                  ),
                  decoration: BoxDecoration(
                    color: c.panel2,
                    borderRadius: BorderRadius.circular(AudarTokens.radiusChip),
                  ),
                  child: Text(
                    clipTypeLabel(l, clip),
                    style: TextStyle(fontSize: AudarTokens.fsXs, color: c.ink2),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    [
                      if (clip.sourceApp?.trim().isNotEmpty ?? false)
                        clip.sourceApp!.trim(),
                      clipAgeLabel(l, clip.createdAt, now),
                    ].join(' · '),
                    style: TextStyle(
                      fontSize: AudarTokens.fsSm,
                      color: c.muted,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 14),
            if (compact)
              SizedBox(height: _compactBodyHeight, child: body)
            else
              Expanded(child: body),
            const SizedBox(height: 14),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                FilledButton.icon(
                  key: const Key('cb-copy'),
                  onPressed: () => onCopy(false),
                  icon: const Icon(Icons.copy_rounded, size: 16),
                  label: Text(l.cbCopy),
                ),
                if (clip.contentType == ClipContentType.html && clip.hasText)
                  OutlinedButton(
                    key: const Key('cb-copy-plain'),
                    onPressed: () => onCopy(true),
                    child: Text(l.cbCopyPlain),
                  ),
                if (files.isNotEmpty) ...[
                  OutlinedButton.icon(
                    key: const Key('cb-open'),
                    onPressed: () => onOpen(false),
                    icon: const Icon(Icons.open_in_new_rounded, size: 16),
                    label: Text(l.cbOpenFile),
                  ),
                  OutlinedButton.icon(
                    key: const Key('cb-reveal'),
                    onPressed: () => onOpen(true),
                    icon: const Icon(Icons.folder_open_outlined, size: 16),
                    label: Text(l.cbRevealFile),
                  ),
                ],
                OutlinedButton.icon(
                  key: const Key('cb-pin'),
                  onPressed: onPin,
                  icon: Icon(
                    clip.isPinned
                        ? Icons.push_pin_rounded
                        : Icons.push_pin_outlined,
                    size: 16,
                  ),
                  label: Text(clip.isPinned ? l.cbUnpin : l.cbPin),
                ),
                OutlinedButton.icon(
                  key: const Key('cb-delete'),
                  onPressed: onDelete,
                  style: OutlinedButton.styleFrom(foregroundColor: c.danger),
                  icon: const Icon(Icons.delete_outline_rounded, size: 16),
                  label: Text(l.cbDelete),
                ),
              ],
            ),
            const SizedBox(height: 10),
            Text(
              '↑↓ ${l.cbKbdSelect} · ⌘C ${l.cbKbdCopy} · ⌫ ${l.cbKbdDelete} · / ${l.cbKbdSearch}',
              style: TextStyle(fontSize: AudarTokens.fsXs, color: c.muted2),
            ),
          ],
        );
        const padding = EdgeInsets.all(18);
        return compact
            ? SingleChildScrollView(padding: padding, child: column)
            : Padding(padding: padding, child: column);
      },
    );
  }
}
