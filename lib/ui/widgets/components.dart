import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../theme/tokens.dart';

/// Monospaced small caps used for eyebrow labels (`.qh-stat-l`, `.link`).
TextStyle monoCaps(SpeaklyColors c, {Color? color}) => TextStyle(
  fontFamily: SpeaklyTokens.mono,
  fontFamilyFallback: SpeaklyTokens.monoFallback,
  fontSize: SpeaklyTokens.fsXs,
  fontWeight: FontWeight.w500,
  letterSpacing: SpeaklyTokens.fsXs * 0.12,
  color: color ?? c.muted,
);

/// Scrollable page body: centred column capped at the original's 1040 px,
/// with the page title (28 px, tight tracking), an optional subtitle and
/// right-aligned actions.
class SpeaklyPage extends StatelessWidget {
  const SpeaklyPage({super.key, required this.title, this.subtitle, this.actions = const [], required this.children});
  final String title;
  final Widget? subtitle;
  final List<Widget> actions;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, box) {
      final side = math.max(28.0, (box.maxWidth - SpeaklyTokens.contentMaxWidth) / 2);
      return ListView(
        padding: EdgeInsets.fromLTRB(side, 28, side, 48),
        children: [
          PageHeader(title: title, subtitle: subtitle, actions: actions),
          ...children,
        ],
      );
    },
  );
}

class PageHeader extends StatelessWidget {
  const PageHeader({super.key, required this.title, this.subtitle, this.actions = const []});
  final String title;
  final Widget? subtitle;
  final List<Widget> actions;

  @override
  Widget build(BuildContext context) {
    final c = SpeaklyColors.of(context);
    return Padding(
      padding: const EdgeInsets.only(bottom: 28),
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
                    fontSize: SpeaklyTokens.fsDisplayLg,
                    fontWeight: FontWeight.w600,
                    letterSpacing: SpeaklyTokens.fsDisplayLg * -0.02,
                    height: 1.15,
                    color: c.ink,
                  ),
                ),
                if (subtitle != null)
                  Padding(
                    padding: const EdgeInsets.only(top: 8),
                    child: DefaultTextStyle.merge(
                      style: TextStyle(fontSize: SpeaklyTokens.fsMd, color: c.muted, height: 1.55),
                      child: subtitle!,
                    ),
                  ),
              ],
            ),
          ),
          if (actions.isNotEmpty) ...[const SizedBox(width: 24), Wrap(spacing: 8, runSpacing: 8, children: actions)],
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
    final c = SpeaklyColors.of(context);
    return Container(
      margin: const EdgeInsets.only(bottom: 8),
      padding: const EdgeInsets.only(bottom: 14),
      decoration: BoxDecoration(
        border: Border(bottom: BorderSide(color: c.hairline)),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.end,
        children: [
          Expanded(
            child: Text(
              title,
              style: TextStyle(
                fontSize: SpeaklyTokens.fsXl,
                fontWeight: FontWeight.w600,
                letterSpacing: SpeaklyTokens.fsXl * -0.01,
                height: 1.1,
                color: c.ink,
              ),
            ),
          ),
          ?trailing,
        ],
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
    final c = SpeaklyColors.of(context);
    return Padding(
      padding: const EdgeInsets.only(bottom: 12, left: 2),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  text,
                  style: TextStyle(
                    fontSize: SpeaklyTokens.fsLg,
                    fontWeight: FontWeight.w600,
                    letterSpacing: SpeaklyTokens.fsLg * -0.01,
                    color: c.ink,
                  ),
                ),
                if (description != null)
                  Padding(
                    padding: const EdgeInsets.only(top: 3),
                    child: Text(
                      description!,
                      style: TextStyle(fontSize: SpeaklyTokens.fsSm, color: c.muted, height: 1.45),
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
  const SettingsCard({super.key, required this.children, this.margin = const EdgeInsets.only(bottom: 32)});
  final List<Widget> children;
  final EdgeInsetsGeometry margin;

  @override
  Widget build(BuildContext context) {
    final c = SpeaklyColors.of(context);
    final visible = children.where((w) => w is! SizedBox || w.child != null).toList();
    return Container(
      margin: margin,
      decoration: BoxDecoration(
        color: c.bg,
        border: Border.all(color: c.hairline),
        borderRadius: BorderRadius.circular(SpeaklyTokens.radiusCard),
      ),
      clipBehavior: Clip.antiAlias,
      child: Material(
        type: MaterialType.transparency,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            for (final (i, w) in visible.indexed) ...[
              if (i > 0) Divider(height: 1, indent: 16, endIndent: 16, color: c.hairline),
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
    final c = SpeaklyColors.of(context);
    final body = Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              if (leading != null) ...[leading!, const SizedBox(width: 12)],
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      title,
                      style: TextStyle(fontSize: SpeaklyTokens.fsMd, fontWeight: FontWeight.w600, color: c.ink),
                    ),
                    if (description != null)
                      Padding(
                        padding: const EdgeInsets.only(top: 2),
                        child: Text(
                          description!,
                          style: TextStyle(fontSize: SpeaklyTokens.fsSm, color: c.muted, height: 1.4),
                        ),
                      ),
                  ],
                ),
              ),
              if (control != null) ...[const SizedBox(width: 16), control!],
            ],
          ),
          if (child != null) Padding(padding: const EdgeInsets.only(top: 12), child: child),
        ],
      ),
    );
    if (onTap == null) return body;
    return InkWell(onTap: onTap, hoverColor: c.panelHover, child: body);
  }
}

/// iOS-style toggle from the original (38×22, green when on).
class SpeaklySwitch extends StatelessWidget {
  const SpeaklySwitch({super.key, required this.value, this.onChanged});
  final bool value;
  final ValueChanged<bool>? onChanged;

  @override
  Widget build(BuildContext context) {
    final c = SpeaklyColors.of(context);
    const w = 38.0, h = 22.0, thumb = 18.0, pad = (h - thumb) / 2;
    return Semantics(
      toggled: value,
      enabled: onChanged != null,
      child: GestureDetector(
        onTap: onChanged == null ? null : () => onChanged!(!value),
        child: Opacity(
          opacity: onChanged == null ? 0.5 : 1,
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 180),
            width: w,
            height: h,
            decoration: BoxDecoration(color: value ? c.ok : c.toggleOff, borderRadius: BorderRadius.circular(h)),
            child: AnimatedAlign(
              duration: const Duration(milliseconds: 180),
              curve: Curves.easeOut,
              alignment: value ? Alignment.centerRight : Alignment.centerLeft,
              child: Container(
                margin: const EdgeInsets.all(pad),
                width: thumb,
                height: thumb,
                decoration: const BoxDecoration(
                  color: Colors.white,
                  shape: BoxShape.circle,
                  boxShadow: [BoxShadow(color: Color(0x40000000), blurRadius: 3, offset: Offset(0, 1))],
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
    final c = SpeaklyColors.of(context);
    return Container(
      constraints: BoxConstraints(minWidth: large ? 44 : 24),
      padding: EdgeInsets.symmetric(horizontal: large ? 14 : 7, vertical: large ? 8 : 2),
      decoration: BoxDecoration(
        color: c.bg2,
        border: Border.all(color: c.hairlineStrong),
        borderRadius: BorderRadius.circular(large ? SpeaklyTokens.radiusButton : SpeaklyTokens.radiusChip),
        boxShadow: large ? const [BoxShadow(color: Color(0x1A000000), blurRadius: 4, offset: Offset(0, 2))] : null,
      ),
      child: Text(
        label,
        textAlign: TextAlign.center,
        style: TextStyle(
          fontFamily: SpeaklyTokens.mono,
          fontFamilyFallback: SpeaklyTokens.monoFallback,
          fontSize: large ? SpeaklyTokens.fsXl : SpeaklyTokens.fsBase,
          fontWeight: FontWeight.w500,
          color: c.ink2,
          height: 1.4,
        ),
      ),
    );
  }
}

/// Bordered dropdown with the native-feeling chevron.
class SpeaklyDropdown<T> extends StatelessWidget {
  const SpeaklyDropdown({super.key, required this.value, required this.items, this.onChanged, this.dropdownKey});
  final T? value;
  final List<DropdownMenuItem<T>> items;
  final ValueChanged<T?>? onChanged;
  final Key? dropdownKey;

  @override
  Widget build(BuildContext context) {
    final c = SpeaklyColors.of(context);
    return Container(
      height: 34,
      padding: const EdgeInsets.only(left: 12, right: 6),
      decoration: BoxDecoration(
        color: onChanged == null ? c.panel : c.bg,
        border: Border.all(color: c.hairlineStrong),
        borderRadius: BorderRadius.circular(SpeaklyTokens.radiusChip + 2),
      ),
      child: DropdownButtonHideUnderline(
        child: DropdownButton<T>(
          key: dropdownKey,
          value: value,
          items: items,
          onChanged: onChanged,
          isDense: true,
          focusColor: Colors.transparent,
          dropdownColor: c.bg,
          borderRadius: BorderRadius.circular(SpeaklyTokens.radiusButton),
          icon: Padding(
            padding: const EdgeInsets.only(left: 6),
            child: Icon(Icons.unfold_more_rounded, size: 16, color: c.muted),
          ),
          style: Theme.of(context).textTheme.bodyMedium!
              .copyWith(fontSize: SpeaklyTokens.fsBase, fontWeight: FontWeight.w500, color: c.ink),
        ),
      ),
    );
  }
}

/// Two or more mutually exclusive pills on a sunken track.
class SegmentedPills<T> extends StatelessWidget {
  const SegmentedPills({super.key, required this.segments, required this.selected, required this.onChanged});
  final List<(T, String)> segments;
  final T selected;
  final ValueChanged<T> onChanged;

  @override
  Widget build(BuildContext context) {
    final c = SpeaklyColors.of(context);
    return Container(
      padding: const EdgeInsets.all(3),
      decoration: BoxDecoration(color: c.panel2, borderRadius: BorderRadius.circular(SpeaklyTokens.radiusChip + 2)),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          for (final (value, label) in segments)
            GestureDetector(
              onTap: () => onChanged(value),
              child: MouseRegion(
                cursor: SystemMouseCursors.click,
                child: AnimatedContainer(
                  duration: SpeaklyTokens.state,
                  padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
                  decoration: BoxDecoration(
                    color: value == selected ? c.bg : Colors.transparent,
                    borderRadius: BorderRadius.circular(SpeaklyTokens.radiusChip),
                    boxShadow: value == selected
                        ? const [
                            BoxShadow(color: Color(0x14000000), blurRadius: 3, offset: Offset(0, 1)),
                            BoxShadow(color: Color(0x0A000000), blurRadius: 1),
                          ]
                        : null,
                  ),
                  child: Text(
                    label,
                    style: TextStyle(
                      fontSize: SpeaklyTokens.fsBase,
                      fontWeight: value == selected ? FontWeight.w600 : FontWeight.w500,
                      color: value == selected ? c.ink : c.muted,
                    ),
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

/// Small coloured dot followed by a label.
class StatusPill extends StatelessWidget {
  const StatusPill({super.key, required this.color, required this.label, this.labelKey});
  final Color color;
  final String label;
  final Key? labelKey;

  @override
  Widget build(BuildContext context) => Row(
    mainAxisSize: MainAxisSize.min,
    children: [
      Container(
        width: 7,
        height: 7,
        decoration: BoxDecoration(color: color, shape: BoxShape.circle),
      ),
      const SizedBox(width: 6),
      Text(
        label,
        key: labelKey,
        style: TextStyle(fontSize: SpeaklyTokens.fsSm, fontWeight: FontWeight.w500, color: color),
      ),
    ],
  );
}

/// Rounded square tile holding an icon (`.invite-ic`).
class IconTile extends StatelessWidget {
  const IconTile(this.icon, {super.key, this.size = 32});
  final IconData icon;
  final double size;

  @override
  Widget build(BuildContext context) {
    final c = SpeaklyColors.of(context);
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(color: c.panel2, borderRadius: BorderRadius.circular(SpeaklyTokens.radiusChip + 1)),
      child: Icon(icon, size: size * 0.5, color: c.ink2),
    );
  }
}

/// The Speakly mark: a rounded square with five level bars.
class SpeaklyLogo extends StatelessWidget {
  const SpeaklyLogo({super.key, this.size = 24, this.color, this.barColor});
  final double size;
  final Color? color;
  final Color? barColor;

  @override
  Widget build(BuildContext context) {
    final c = SpeaklyColors.of(context);
    return CustomPaint(size: Size.square(size), painter: _LogoPainter(color ?? c.ink, barColor ?? c.bg));
  }
}

class _LogoPainter extends CustomPainter {
  _LogoPainter(this.color, this.barColor);
  final Color color;
  final Color barColor;

  // Bar centres and half-heights on the original 80-unit grid.
  static const _bars = [(17.67, 7.38), (29.13, 14.17), (40.39, 20.97), (51.65, 14.17), (63.11, 7.38)];

  @override
  void paint(Canvas canvas, Size size) {
    final s = size.width / 80;
    canvas.drawRRect(RRect.fromRectAndRadius(Offset.zero & size, Radius.circular(18 * s)), Paint()..color = color);
    final bar = Paint()..color = barColor;
    for (final (x, half) in _bars) {
      canvas.drawRRect(
        RRect.fromRectAndRadius(
          Rect.fromLTRB((x - 2.91) * s, (40 - half - 2.9) * s, (x + 2.91) * s, (40 + half + 2.9) * s),
          Radius.circular(2.91 * s),
        ),
        bar,
      );
    }
  }

  @override
  bool shouldRepaint(_LogoPainter old) => old.color != color || old.barColor != barColor;
}
