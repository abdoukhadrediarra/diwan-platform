import 'package:flutter/material.dart';

import '../../core/settings.dart';
import '../../core/theme.dart';

/// Arabic text, always right to left, in the script chosen by the reader.
class ArabicText extends StatelessWidget {
  const ArabicText(
    this.text, {
    super.key,
    this.size = 22,
    this.weight = FontWeight.w400,
    this.color,
    this.align = TextAlign.center,
    this.height = 1.9,
    this.maxLines,
    this.script,
    this.scaleWithReader = false,
  });

  final String text;
  final double size;
  final FontWeight weight;
  final Color? color;
  final TextAlign align;
  final double height;
  final int? maxLines;

  /// The script to use. When left out, the one the reader chose in the settings.
  final ArabicScript? script;

  /// When true, applies the user's reader font-size scale (levels 1..5).
  final bool scaleWithReader;

  @override
  Widget build(BuildContext context) {
    final settings = SettingsScope.of(context);
    final palette = DiwanPalette.of(context);
    final effectiveSize = scaleWithReader ? size * settings.fontSizeScale : size;

    return Text(
      text,
      textDirection: TextDirection.rtl,
      textAlign: align,
      maxLines: maxLines,
      overflow: maxLines == null ? null : TextOverflow.ellipsis,
      style: arabicStyle(
        size: effectiveSize,
        weight: weight,
        color: color ?? palette.ink,
        height: height,
        script: script ?? settings.script,
      ),
    );
  }
}
