import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../theme/tokens.dart';

/// Monospaced small caps used for eyebrow labels (`.qh-stat-l`, `.link`).
TextStyle monoCaps(AudarColors c, {Color? color}) => TextStyle(
  fontFamily: AudarTokens.mono,
  fontFamilyFallback: AudarTokens.monoFallback,
  fontSize: AudarTokens.fsXs,
  fontWeight: FontWeight.w500,
  letterSpacing: AudarTokens.fsXs * 0.1,
  color: color ?? c.muted,
);

/// Horizontal padding that centres a column of [AudarTokens.contentMaxWidth]
/// in a box of [width], never closer than 32 px to the edge.
double contentSidePadding(double width) =>
    math.max(AudarTokens.s8, (width - AudarTokens.contentMaxWidth) / 2);

/// Scrollable page body: a centred column with the page title, an optional
/// subtitle and right-aligned actions.
class AudarPage extends StatelessWidget {
  const AudarPage({
    super.key,
    required this.title,
    this.subtitle,
    this.actions = const [],
    required this.children,
  });
  final String title;
  final Widget? subtitle;
  final List<Widget> actions;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, box) {
      final side = contentSidePadding(box.maxWidth);
      return ListView(
        padding: EdgeInsets.fromLTRB(
          side,
          AudarTokens.s2,
          side,
          AudarTokens.s10 + AudarTokens.s4,
        ),
        children: [
          PageHeader(title: title, subtitle: subtitle, actions: actions),
          ...children,
        ],
      );
    },
  );
}

class PageHeader extends StatelessWidget {
  const PageHeader({
    super.key,
    required this.title,
    this.subtitle,
    this.actions = const [],
  });
  final String title;
  final Widget? subtitle;
  final List<Widget> actions;

  @override
  Widget build(BuildContext context) {
    final c = AudarColors.of(context);
    return Padding(
      padding: const EdgeInsets.only(bottom: AudarTokens.s8),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  style: TextStyle(
                    fontFamily: AudarTokens.display,
                    fontSize: AudarTokens.fsDisplayLg - 4,
                    fontWeight: FontWeight.w600,
                    letterSpacing: -0.6,
                    height: 1.15,
                    color: c.ink,
                  ),
                ),
                if (subtitle != null)
                  Padding(
                    padding: const EdgeInsets.only(top: 8),
                    child: DefaultTextStyle.merge(
                      style: TextStyle(
                        fontSize: AudarTokens.fsMd,
                        color: c.muted,
                        height: 1.5,
                        letterSpacing: -0.1,
                      ),
                      child: subtitle!,
                    ),
                  ),
              ],
            ),
          ),
          if (actions.isNotEmpty) ...[
            const SizedBox(width: AudarTokens.s6),
            Padding(
              padding: const EdgeInsets.only(top: 2),
              child: Wrap(
                spacing: AudarTokens.s2,
                runSpacing: AudarTokens.s2,
                children: actions,
              ),
            ),
          ],
        ],
      ),
    );
  }
}

/// Section heading with a hairline underneath (`.block-head`).
class BlockHead extends StatelessWidget {
  const BlockHead({super.key, required this.title, this.trailing});
  final String title;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) {
    final c = AudarColors.of(context);
    return Container(
      margin: const EdgeInsets.only(bottom: AudarTokens.s2),
      padding: const EdgeInsets.only(bottom: AudarTokens.s2),
      decoration: BoxDecoration(
        border: Border(bottom: BorderSide(color: c.hairline)),
      ),
      child: SizedBox(
        height: AudarTokens.control,
        child: Row(
          children: [
            Expanded(
              child: Text(
                title,
                style: TextStyle(
                  fontSize: AudarTokens.fsLg + 1,
                  fontWeight: FontWeight.w600,
                  letterSpacing: -0.2,
                  color: c.ink,
                ),
              ),
            ),
            ?trailing,
          ],
        ),
      ),
    );
  }
}

/// Heading above a [SettingsCard] (`.keys-group-l`).
class GroupLabel extends StatelessWidget {
  const GroupLabel(this.text, {super.key, this.trailing, this.description});
  final String text;
  final String? description;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) {
    final c = AudarColors.of(context);
    return Padding(
      padding: const EdgeInsets.only(bottom: AudarTokens.s3 + 2),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.end,
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  text,
                  style: TextStyle(
                    fontFamily: AudarTokens.display,
                    fontSize: AudarTokens.fsLg + 1,
                    fontWeight: FontWeight.w600,
                    letterSpacing: -0.2,
                    color: c.ink,
                  ),
                ),
                if (description != null)
                  Padding(
                    padding: const EdgeInsets.only(top: 3),
                    child: Text(
                      description!,
                      style: TextStyle(
                        fontSize: AudarTokens.fsBase,
                        color: c.muted,
                        height: 1.45,
                      ),
                    ),
                  ),
              ],
            ),
          ),
          ?trailing,
        ],
      ),
    );
  }
}

/// Rounded hairline container whose children are separated by hairlines.
class SettingsCard extends StatelessWidget {
  const SettingsCard({
    super.key,
    required this.children,
    this.margin = const EdgeInsets.only(bottom: AudarTokens.s8),
    this.flat = false,
  });
  final List<Widget> children;
  final EdgeInsetsGeometry margin;

  /// No border or shadow, for a card that already sits in a dialog.
  final bool flat;

  @override
  Widget build(BuildContext context) {
    final c = AudarColors.of(context);
    final visible = children
        .where((w) => w is! SizedBox || w.child != null)
        .toList();
    return Container(
      margin: margin,
      decoration: flat
          ? null
          : BoxDecoration(
              color: c.panel,
              borderRadius: BorderRadius.circular(AudarTokens.radiusCard),
            ),
      // Clipping needs a decoration to clip to; a flat card has none.
      clipBehavior: flat ? Clip.none : Clip.antiAlias,
      child: Material(
        type: MaterialType.transparency,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            for (final (i, w) in visible.indexed) ...[
              if (i > 0)
                Divider(
                  height: 1,
                  indent: AudarTokens.s5,
                  endIndent: AudarTokens.s5,
                  color: c.hairlineStrong.withValues(
                    alpha: c.hairlineStrong.a * 0.7,
                  ),
                ),
              w,
            ],
          ],
        ),
      ),
    );
  }
}

/// One row of a [SettingsCard]: title, optional description, trailing control.
class SettingsRow extends StatelessWidget {
  const SettingsRow({
    super.key,
    required this.title,
    this.description,
    this.leading,
    this.control,
    this.onTap,
    this.child,
  });
  final String title;
  final String? description;
  final Widget? leading;
  final Widget? control;
  final VoidCallback? onTap;

  /// Extra content under the title row.
  final Widget? child;

  @override
  Widget build(BuildContext context) {
    final c = AudarColors.of(context);
    final body = Padding(
      padding: const EdgeInsets.symmetric(
        horizontal: AudarTokens.s5,
        vertical: 18,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          ConstrainedBox(
            constraints: const BoxConstraints(
              minHeight: AudarTokens.control - 4,
            ),
            child: Row(
              children: [
                if (leading != null) ...[
                  leading!,
                  const SizedBox(width: AudarTokens.s3),
                ],
                Expanded(
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        title,
                        style: TextStyle(
                          fontSize: AudarTokens.fsMd,
                          fontWeight: FontWeight.w500,
                          letterSpacing: -0.15,
                          color: c.ink,
                        ),
                      ),
                      if (description != null)
                        Padding(
                          padding: const EdgeInsets.only(top: 4),
                          child: Text(
                            description!,
                            style: TextStyle(
                              fontSize: AudarTokens.fsBase,
                              color: c.muted,
                              height: 1.45,
                            ),
                          ),
                        ),
                    ],
                  ),
                ),
                if (control != null) ...[
                  const SizedBox(width: AudarTokens.s6),
                  control!,
                ],
              ],
            ),
          ),
          if (child != null)
            Padding(
              padding: const EdgeInsets.only(top: AudarTokens.s3),
              child: child,
            ),
        ],
      ),
    );
    if (onTap == null) return body;
    return InkWell(onTap: onTap, hoverColor: c.panelHover, child: body);
  }
}

/// macOS-style toggle (36×20), in the accent colour when on.
class AudarSwitch extends StatefulWidget {
  const AudarSwitch({super.key, required this.value, this.onChanged});
  final bool value;
  final ValueChanged<bool>? onChanged;

  @override
  State<AudarSwitch> createState() => _AudarSwitchState();
}

class _AudarSwitchState extends State<AudarSwitch> {
  bool _hover = false;

  @override
  Widget build(BuildContext context) {
    final c = AudarColors.of(context);
    const w = 42.0, h = 25.0, thumb = 21.0, pad = (h - thumb) / 2;
    final enabled = widget.onChanged != null;
    final track = widget.value ? c.accent : c.toggleOff;
    return Semantics(
      toggled: widget.value,
      enabled: enabled,
      child: MouseRegion(
        cursor: enabled ? SystemMouseCursors.click : MouseCursor.defer,
        onEnter: (_) => setState(() => _hover = true),
        onExit: (_) => setState(() => _hover = false),
        child: GestureDetector(
          onTap: enabled ? () => widget.onChanged!(!widget.value) : null,
          child: Opacity(
            opacity: enabled ? 1 : 0.45,
            child: AnimatedContainer(
              duration: AudarTokens.state,
              curve: AudarTokens.ease,
              width: w,
              height: h,
              decoration: BoxDecoration(
                color: _hover && enabled
                    ? Color.lerp(track, c.ink, 0.08)
                    : track,
                borderRadius: BorderRadius.circular(h),
              ),
              child: AnimatedAlign(
                duration: AudarTokens.state,
                curve: AudarTokens.ease,
                alignment: widget.value
                    ? Alignment.centerRight
                    : Alignment.centerLeft,
                child: Container(
                  margin: const EdgeInsets.all(pad),
                  width: thumb,
                  height: thumb,
                  decoration: BoxDecoration(
                    // On a light "on" track (dark theme) the knob turns dark.
                    color: widget.value ? c.onAccent : Colors.white,
                    shape: BoxShape.circle,
                    boxShadow: const [
                      BoxShadow(
                        color: Color(0x33000000),
                        blurRadius: 2,
                        offset: Offset(0, 1),
                      ),
                      BoxShadow(color: Color(0x14000000), blurRadius: 0.5),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Inline key cap (`.qh-key`).
class KeyCap extends StatelessWidget {
  const KeyCap(this.label, {super.key, this.large = false});
  final String label;
  final bool large;

  @override
  Widget build(BuildContext context) {
    final c = AudarColors.of(context);
    return Container(
      constraints: BoxConstraints(minWidth: large ? 44 : 22),
      padding: EdgeInsets.symmetric(
        horizontal: large ? 14 : 6,
        vertical: large ? 8 : 1,
      ),
      decoration: BoxDecoration(
        color: c.bg2,
        border: Border(
          top: BorderSide(color: c.hairlineStrong),
          left: BorderSide(color: c.hairlineStrong),
          right: BorderSide(color: c.hairlineStrong),
          bottom: BorderSide(color: c.hairlineStrong, width: 2),
        ),
        borderRadius: BorderRadius.circular(
          large ? AudarTokens.radiusButton : 5,
        ),
      ),
      child: Text(
        label,
        textAlign: TextAlign.center,
        style: TextStyle(
          fontFamily: AudarTokens.mono,
          fontFamilyFallback: AudarTokens.monoFallback,
          fontSize: large ? AudarTokens.fsXl : AudarTokens.fsSm,
          fontWeight: FontWeight.w500,
          color: c.ink2,
          height: 1.45,
        ),
      ),
    );
  }
}

/// Bordered dropdown with the native-feeling chevron.
class AudarDropdown<T> extends StatefulWidget {
  const AudarDropdown({
    super.key,
    required this.value,
    required this.items,
    this.onChanged,
    this.dropdownKey,
  });
  final T? value;
  final List<DropdownMenuItem<T>> items;
  final ValueChanged<T?>? onChanged;
  final Key? dropdownKey;

  @override
  State<AudarDropdown<T>> createState() => _AudarDropdownState<T>();
}

class _AudarDropdownState<T> extends State<AudarDropdown<T>> {
  final _menu = MenuController();
  final _trigger = GlobalKey();
  double _width = 0;
  bool _hover = false;

  @override
  Widget build(BuildContext context) {
    final c = AudarColors.of(context);
    final enabled = widget.onChanged != null;
    final selected = widget.items
        .where((i) => i.value == widget.value)
        .firstOrNull;
    final text = TextStyle(
      fontSize: AudarTokens.fsBase,
      fontWeight: FontWeight.w500,
      color: c.ink,
      height: 1.2,
    );
    return MenuAnchor(
      controller: _menu,
      alignmentOffset: const Offset(0, 4),
      style: MenuStyle(
        minimumSize: WidgetStatePropertyAll(Size(_width, 0)),
        maximumSize: const WidgetStatePropertyAll(Size(360, 420)),
      ),
      menuChildren: [
        for (final item in widget.items)
          MenuItemButton(
            onPressed: item.enabled
                ? () => widget.onChanged?.call(item.value)
                : null,
            style: ButtonStyle(
              minimumSize: const WidgetStatePropertyAll(Size(0, 32)),
              padding: const WidgetStatePropertyAll(
                EdgeInsets.symmetric(horizontal: 10),
              ),
              shape: WidgetStatePropertyAll(
                RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(
                    AudarTokens.radiusChip - 1,
                  ),
                ),
              ),
              backgroundColor: WidgetStateProperty.resolveWith(
                (s) =>
                    s.contains(WidgetState.hovered) ||
                        s.contains(WidgetState.focused)
                    ? c.panel2
                    : null,
              ),
              overlayColor: const WidgetStatePropertyAll(Colors.transparent),
              textStyle: WidgetStatePropertyAll(
                text.copyWith(fontWeight: FontWeight.w400),
              ),
              foregroundColor: WidgetStatePropertyAll(c.ink),
            ),
            leadingIcon: SizedBox(
              width: 16,
              child: item.value == widget.value
                  ? Icon(LucideIcons.check, size: 15, color: c.ink)
                  : null,
            ),
            child: Padding(
              padding: const EdgeInsets.only(right: 12),
              child: item.child,
            ),
          ),
      ],
      builder: (context, controller, _) => MouseRegion(
        cursor: enabled ? SystemMouseCursors.click : MouseCursor.defer,
        onEnter: (_) => setState(() => _hover = true),
        onExit: (_) => setState(() => _hover = false),
        child: GestureDetector(
          key: widget.dropdownKey,
          behavior: HitTestBehavior.opaque,
          onTap: enabled
              ? () {
                  if (controller.isOpen) return controller.close();
                  // The menu is at least as wide as the control that opened it.
                  setState(
                    () => _width = _trigger.currentContext?.size?.width ?? 0,
                  );
                  controller.open();
                }
              : null,
          child: AnimatedContainer(
            key: _trigger,
            duration: AudarTokens.fast,
            height: AudarTokens.control,
            constraints: const BoxConstraints(minWidth: 132),
            padding: const EdgeInsets.only(left: 13, right: 10),
            decoration: BoxDecoration(
              color: !enabled
                  ? c.panel
                  : (_hover || controller.isOpen ? c.panelHover : c.bg),
              border: Border.all(
                color: controller.isOpen
                    ? c.accent
                    : (_hover && enabled
                          ? c.muted2.withValues(alpha: 0.6)
                          : c.hairlineStrong),
              ),
              borderRadius: BorderRadius.circular(AudarTokens.radiusButton),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                DefaultTextStyle(
                  style: text.copyWith(color: enabled ? c.ink : c.muted),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  child: selected?.child ?? const SizedBox.shrink(),
                ),
                const SizedBox(width: 10),
                Icon(LucideIcons.chevronDown, size: 15, color: c.muted),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Two or more mutually exclusive pills on a sunken track. Each pill can be
/// reached with Tab, chosen with Space or Enter, and shows a focus ring.
class SegmentedPills<T> extends StatelessWidget {
  const SegmentedPills({
    super.key,
    required this.segments,
    required this.selected,
    required this.onChanged,
  });
  final List<(T, String)> segments;
  final T selected;
  final ValueChanged<T> onChanged;

  @override
  Widget build(BuildContext context) {
    final c = AudarColors.of(context);
    return Container(
      constraints: const BoxConstraints(minHeight: AudarTokens.control),
      padding: const EdgeInsets.all(3),
      decoration: BoxDecoration(
        color: c.panel2,
        borderRadius: BorderRadius.circular(AudarTokens.radiusButton),
      ),
      child: IntrinsicHeight(
        child: Row(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            for (final (value, label) in segments)
              _Pill(
                label: label,
                selected: value == selected,
                onTap: () => onChanged(value),
              ),
          ],
        ),
      ),
    );
  }
}

class _Pill extends StatefulWidget {
  const _Pill({
    required this.label,
    required this.selected,
    required this.onTap,
  });
  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  State<_Pill> createState() => _PillState();
}

class _PillState extends State<_Pill> {
  bool _focused = false;

  @override
  Widget build(BuildContext context) {
    final c = AudarColors.of(context);
    final selected = widget.selected;
    return Semantics(
      button: true,
      selected: selected,
      inMutuallyExclusiveGroup: true,
      child: FocusableActionDetector(
        mouseCursor: SystemMouseCursors.click,
        onShowFocusHighlight: (v) => setState(() => _focused = v),
        actions: {
          ActivateIntent: CallbackAction<ActivateIntent>(
            onInvoke: (_) => widget.onTap(),
          ),
        },
        child: GestureDetector(
          onTap: widget.onTap,
          child: AnimatedContainer(
            duration: AudarTokens.state,
            curve: AudarTokens.ease,
            alignment: Alignment.center,
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 4),
            decoration: BoxDecoration(
              color: selected ? c.bg : Colors.transparent,
              borderRadius: BorderRadius.circular(AudarTokens.radiusChip),
              border: Border.all(
                color: _focused ? c.accent : Colors.transparent,
                width: 1.5,
              ),
              boxShadow: selected
                  ? [
                      BoxShadow(
                        color: c.shadow,
                        blurRadius: 3,
                        offset: const Offset(0, 1),
                      ),
                      BoxShadow(
                        color: c.shadow.withValues(alpha: c.shadow.a * 0.5),
                        blurRadius: 0.5,
                      ),
                    ]
                  : null,
            ),
            child: Text(
              widget.label,
              style: TextStyle(
                fontSize: AudarTokens.fsBase,
                fontWeight: selected ? FontWeight.w600 : FontWeight.w500,
                color: selected ? c.ink : c.muted,
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Small coloured dot followed by a label.
class StatusPill extends StatelessWidget {
  const StatusPill({
    super.key,
    required this.color,
    required this.label,
    this.labelKey,
  });
  final Color color;
  final String label;
  final Key? labelKey;

  @override
  Widget build(BuildContext context) {
    final c = AudarColors.of(context);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.10),
        borderRadius: BorderRadius.circular(999),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            width: 6,
            height: 6,
            decoration: BoxDecoration(color: color, shape: BoxShape.circle),
          ),
          const SizedBox(width: 6),
          Text(
            label,
            key: labelKey,
            style: TextStyle(
              fontSize: AudarTokens.fsSm,
              fontWeight: FontWeight.w500,
              color: c.ink2,
            ),
          ),
        ],
      ),
    );
  }
}

/// Rounded square tile holding an icon (`.invite-ic`).
class IconTile extends StatelessWidget {
  const IconTile(
    this.icon, {
    super.key,
    this.size = 32,
    this.color,
    this.background,
  });
  final IconData icon;
  final double size;
  final Color? color;
  final Color? background;

  @override
  Widget build(BuildContext context) {
    final c = AudarColors.of(context);
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        color: background ?? c.panel2,
        borderRadius: BorderRadius.circular(size * 0.28),
      ),
      child: Icon(icon, size: size * 0.5, color: color ?? c.ink2),
    );
  }
}

/// How loud an [AudarNotice] is. Only the icon chip carries the colour.
enum NoticeTone { info, success, warning, danger }

/// The one way to tell the user something on a page: a neutral card with a
/// small tinted icon, readable text and optional actions on the right.
class AudarNotice extends StatelessWidget {
  const AudarNotice({
    super.key,
    required this.message,
    this.title,
    this.tone = NoticeTone.info,
    this.icon,
    this.actions = const [],
    this.messageKey,
    this.dense = false,
    this.actionsBelow = false,
  });

  final String? title;
  final String message;
  final NoticeTone tone;
  final IconData? icon;
  final List<Widget> actions;
  final Key? messageKey;

  /// One tight line, for rows stacked inside another card.
  final bool dense;

  /// Puts [actions] on their own wrapping line under the message, for narrow
  /// layouts and large text where they would not fit beside it.
  final bool actionsBelow;

  static (Color, Color, IconData) toneStyle(AudarColors c, NoticeTone tone) =>
      switch (tone) {
        NoticeTone.info => (c.info, c.infoBg, Icons.info_outline_rounded),
        NoticeTone.success => (
          c.ok,
          c.okBg,
          Icons.check_circle_outline_rounded,
        ),
        NoticeTone.warning => (c.warn, c.warnBg, Icons.error_outline_rounded),
        NoticeTone.danger => (c.danger, c.dangerBg, Icons.block_rounded),
      };

  @override
  Widget build(BuildContext context) {
    final c = AudarColors.of(context);
    final (fg, bg, fallback) = toneStyle(c, tone);
    final chip = dense ? 24.0 : 28.0;
    final body = Row(
      crossAxisAlignment: title == null
          ? CrossAxisAlignment.center
          : CrossAxisAlignment.start,
      children: [
        Container(
          width: chip,
          height: chip,
          decoration: BoxDecoration(
            color: bg,
            borderRadius: BorderRadius.circular(chip * 0.3),
          ),
          child: Icon(icon ?? fallback, size: chip * 0.56, color: fg),
        ),
        const SizedBox(width: AudarTokens.s3),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              if (title != null)
                Padding(
                  padding: const EdgeInsets.only(bottom: 2, top: 1),
                  child: Text(
                    title!,
                    style: TextStyle(
                      fontSize: AudarTokens.fsBase,
                      fontWeight: FontWeight.w600,
                      color: c.ink,
                    ),
                  ),
                ),
              Text(
                message,
                key: messageKey,
                style: TextStyle(
                  fontSize: AudarTokens.fsBase,
                  height: 1.45,
                  color: title == null ? c.ink2 : c.muted,
                  fontWeight: title == null ? FontWeight.w500 : FontWeight.w400,
                ),
              ),
              if (actionsBelow && actions.isNotEmpty)
                Padding(
                  padding: const EdgeInsets.only(top: AudarTokens.s3),
                  child: Wrap(
                    spacing: AudarTokens.s2,
                    runSpacing: AudarTokens.s2,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: actions,
                  ),
                ),
            ],
          ),
        ),
        if (actions.isNotEmpty && !actionsBelow) ...[
          const SizedBox(width: AudarTokens.s3),
          Wrap(
            spacing: AudarTokens.s2,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: actions,
          ),
        ],
      ],
    );
    if (dense) {
      return Padding(
        padding: const EdgeInsets.symmetric(
          horizontal: AudarTokens.s3,
          vertical: 10,
        ),
        child: body,
      );
    }
    return Container(
      padding: const EdgeInsets.fromLTRB(
        AudarTokens.s4,
        AudarTokens.s3 + 2,
        AudarTokens.s4,
        AudarTokens.s3 + 2,
      ),
      decoration: BoxDecoration(
        color: c.panel,
        borderRadius: BorderRadius.circular(AudarTokens.radiusCard - 2),
      ),
      child: body,
    );
  }
}

/// A small action button sized for notices and table rows.
class CompactButton extends StatelessWidget {
  const CompactButton({
    super.key,
    required this.label,
    required this.onPressed,
    this.primary = false,
  });
  final String label;
  final VoidCallback? onPressed;
  final bool primary;

  @override
  Widget build(BuildContext context) {
    const size = Size(0, 32);
    const padding = EdgeInsets.symmetric(horizontal: 13);
    // From the theme so the platform font family carries over.
    final text = Theme.of(context).textTheme.labelLarge!.copyWith(
      fontSize: AudarTokens.fsSm + 0.5,
      fontWeight: FontWeight.w600,
    );
    final shape = RoundedRectangleBorder(
      borderRadius: BorderRadius.circular(AudarTokens.radiusChip + 1),
    );
    return primary
        ? FilledButton(
            onPressed: onPressed,
            style: FilledButton.styleFrom(
              minimumSize: size,
              padding: padding,
              textStyle: text,
              shape: shape,
            ),
            child: Text(label),
          )
        : OutlinedButton(
            onPressed: onPressed,
            style: OutlinedButton.styleFrom(
              minimumSize: size,
              padding: padding,
              textStyle: text,
              shape: shape,
            ),
            child: Text(label),
          );
  }
}

/// Centred icon, line and optional hint for a list with nothing in it.
class EmptyState extends StatelessWidget {
  const EmptyState({
    super.key,
    required this.icon,
    required this.message,
    this.hint,
    this.messageKey,
  });
  final IconData icon;
  final String message;
  final String? hint;
  final Key? messageKey;

  @override
  Widget build(BuildContext context) {
    final c = AudarColors.of(context);
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: AudarTokens.s8 - 4),
      child: Column(
        children: [
          Container(
            width: 40,
            height: 40,
            decoration: BoxDecoration(
              color: c.panel2,
              borderRadius: BorderRadius.circular(12),
            ),
            child: Icon(icon, size: 19, color: c.muted),
          ),
          const SizedBox(height: AudarTokens.s3),
          Text(
            message,
            key: messageKey,
            textAlign: TextAlign.center,
            style: TextStyle(
              fontSize: AudarTokens.fsBase + 0.5,
              fontWeight: FontWeight.w500,
              color: c.ink2,
            ),
          ),
          if (hint != null)
            Padding(
              padding: const EdgeInsets.only(top: 4),
              child: Text(
                hint!,
                textAlign: TextAlign.center,
                style: TextStyle(
                  fontSize: AudarTokens.fsSm + 0.5,
                  color: c.muted,
                ),
              ),
            ),
        ],
      ),
    );
  }
}

/// Rebuilds [builder] with whether the pointer is over it.
class Hoverable extends StatefulWidget {
  const Hoverable({
    super.key,
    required this.builder,
    this.cursor = MouseCursor.defer,
  });
  final Widget Function(BuildContext context, bool hovered) builder;
  final MouseCursor cursor;

  @override
  State<Hoverable> createState() => _HoverableState();
}

class _HoverableState extends State<Hoverable> {
  bool _hover = false;

  @override
  Widget build(BuildContext context) => MouseRegion(
    cursor: widget.cursor,
    onEnter: (_) => setState(() => _hover = true),
    onExit: (_) => setState(() => _hover = false),
    child: widget.builder(context, _hover),
  );
}

/// The winged Audar Capture mark: black on light backgrounds, white in dark
/// mode. The artwork is square with a small transparent margin.
class AudarLogo extends StatelessWidget {
  const AudarLogo({super.key, this.size = 24});
  final double size;

  @override
  Widget build(BuildContext context) {
    final dark = Theme.of(context).brightness == Brightness.dark;
    return Image.asset(
      dark
          ? 'assets/branding/audarcapture_b2_mark_white_transparent.png'
          : 'assets/branding/audarcapture_b2_mark_black_transparent.png',
      width: size,
      height: size,
      filterQuality: FilterQuality.medium,
      semanticLabel: 'Audar Capture',
    );
  }
}
