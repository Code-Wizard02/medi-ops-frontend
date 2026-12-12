import 'package:flutter/material.dart';

import '../labels.dart';
import '../tokens/ui_text_scale.dart';
import '../tokens/ui_theme.dart';
import '../tokens/ui_tone.dart';

/// Readable status in a pill: soft tone background, tone text, optional dot.
/// It receives the already translated text (see `labels.dart`).
class UiStatusChip extends StatelessWidget {
  const UiStatusChip(this.label, {super.key, this.tone = UiTone.neutral, this.dot = false});

  /// Builds the chip from a `labels.dart` entry, e.g. `appointmentStatusInfo[status]`.
  UiStatusChip.fromLabel(UiStatusLabel status, {Key? key, bool dot = false})
    : this(status.$1, key: key, tone: status.$2, dot: dot);

  final String label;
  final UiTone tone;

  /// Leading 6 px dot in the tone color.
  final bool dot;

  @override
  Widget build(BuildContext context) {
    final ui = context.ui;
    final fg = tone.foreground(ui.colors);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      decoration: BoxDecoration(
        color: tone.container(ui.colors),
        borderRadius: ui.shape.pillRadius,
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (dot) ...[
            Container(
              width: 6,
              height: 6,
              decoration: BoxDecoration(color: fg, shape: BoxShape.circle),
            ),
            const SizedBox(width: 6),
          ],
          Flexible(
            child: Text(
              label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: ui.typography.strong(12, color: fg, letterSpacing: 0.1, height: 1.2),
            ),
          ),
        ],
      ),
    );
  }
}

/// Round avatar with the initials of [name] (see `iniciales`).
class UiAvatar extends StatelessWidget {
  const UiAvatar({super.key, required this.name, this.size = 40, this.tone = UiTone.brand});

  final String name;
  final double size;
  final UiTone tone;

  @override
  Widget build(BuildContext context) {
    final c = context.ui.colors;
    return Container(
      width: size,
      height: size,
      alignment: Alignment.center,
      decoration: BoxDecoration(color: tone.container(c), shape: BoxShape.circle),
      child: Text(
        iniciales(name),
        style: context.ui.typography.strong(
          size * 0.36,
          weight: FontWeight.w800,
          color: tone.foreground(c),
          height: 1,
        ),
      ),
    );
  }
}

/// Rounded square holding an icon, for rows and shortcuts.
class UiIconBox extends StatelessWidget {
  const UiIconBox({super.key, required this.icon, this.tone = UiTone.brand, this.size = 40});

  final IconData icon;
  final UiTone tone;
  final double size;

  @override
  Widget build(BuildContext context) {
    final c = context.ui.colors;
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        color: tone.container(c),
        borderRadius: BorderRadius.circular(size * 0.32),
      ),
      child: Icon(icon, size: size * 0.5, color: tone.foreground(c)),
    );
  }
}

/// Inline notice on a tone container: optional icon, title, body and action.
class UiNotice extends StatelessWidget {
  const UiNotice({
    super.key,
    this.tone = UiTone.info,
    this.icon,
    this.title,
    this.body,
    this.action,
  });

  final UiTone tone;
  final IconData? icon;
  final String? title;
  final String? body;

  /// Widget under the text, e.g. a small `UiButton`.
  final Widget? action;

  @override
  Widget build(BuildContext context) {
    final ui = context.ui;
    final fg = tone.foreground(ui.colors);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      decoration: BoxDecoration(
        color: tone.container(ui.colors),
        borderRadius: BorderRadius.circular(16),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (icon != null) ...[
            Padding(
              padding: const EdgeInsets.only(top: 1),
              child: Icon(icon, size: 20, color: fg),
            ),
            const SizedBox(width: 12),
          ],
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                if (title != null)
                  Text(
                    title!,
                    style: ui.typography.strong(
                      14,
                      weight: FontWeight.w800,
                      color: fg,
                      height: 1.3,
                    ),
                  ),
                if (body != null) ...[
                  if (title != null) const SizedBox(height: 2),
                  Text(
                    body!,
                    style: ui.typography.strong(
                      13.5,
                      weight: FontWeight.w600,
                      color: uiBodyText(ui.colors),
                      height: 1.4,
                    ),
                  ),
                ],
                if (action != null) ...[const SizedBox(height: 10), action!],
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// Empty state: neutral icon box, title, short text and optional action.
class UiEmptyState extends StatelessWidget {
  const UiEmptyState({super.key, required this.icon, required this.title, this.body, this.action});

  final IconData icon;
  final String title;
  final String? body;
  final Widget? action;

  @override
  Widget build(BuildContext context) {
    final text = context.ui.text;
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 28),
      child: Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            UiIconBox(icon: icon, tone: UiTone.neutral, size: 48),
            const SizedBox(height: 12),
            Text(title, textAlign: TextAlign.center, style: text.item),
            if (body != null) ...[
              const SizedBox(height: 4),
              ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 280),
                child: Text(body!, textAlign: TextAlign.center, style: text.support),
              ),
            ],
            if (action != null) ...[const SizedBox(height: 16), action!],
          ],
        ),
      ),
    );
  }
}
