import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../core/arabic.dart';
import '../../core/i18n.dart';
import '../../core/settings.dart';
import '../../core/theme.dart';
import '../../data/models/poem.dart';

/// One bayt: gold circular medallion number, single-line responsive hemistichs,
/// optional Hifz memorization veil, bookmark indicator, and paired Latin transcriptions.
class BaytView extends StatelessWidget {
  const BaytView({
    super.key,
    required this.line,
    required this.highlightInitial,
    required this.showTranscription,
    this.highlighted = false,
    this.noted = false,
    this.hifzMode = HifzMode.off,
    this.revealedHemistichs = const {},
    this.onToggleReveal,
    this.onLongPress,
  });

  final PoemLine line;
  final bool highlightInitial;
  final bool showTranscription;
  final bool highlighted;
  final bool noted;
  final HifzMode hifzMode;
  final Set<int> revealedHemistichs;
  final ValueChanged<int>? onToggleReveal;
  final VoidCallback? onLongPress;

  static const double _numberWidth = 34;
  static const double _gap = 28;          // between hemistichs side by side

  /// Same design, progressively narrower (pubspec.yaml): a long hemistich takes a narrower width
  /// before its letters get smaller, so every line keeps the same letter size.
  static const List<String> wolofalWidths = ['Wolofal', 'Wolofal144', 'Wolofal160', 'Wolofal176', 'Wolofal192'];

  /// First family (normal → most condensed) in which [text] fits [maxWidth]; null if none does.
  static String? fitWolofalFamily(String text, TextStyle style, double maxWidth, TextScaler scaler) {
    for (final family in wolofalWidths) {
      final painter = TextPainter(
        text: TextSpan(text: text, style: style.copyWith(fontFamily: family)),
        textDirection: TextDirection.rtl,
        textScaler: scaler,
        maxLines: 1,
      )..layout();
      final width = painter.width;
      painter.dispose();
      if (width <= maxWidth) return family;
    }
    return null;
  }

  bool _isHidden(int index) {
    if (hifzMode == HifzMode.off) return false;
    if (hifzMode == HifzMode.hideSecond && index == 0) return false;
    return !revealedHemistichs.contains(index);
  }

  @override
  Widget build(BuildContext context) {
    final settings = SettingsScope.of(context);
    final palette = DiwanPalette.of(context);
    final script = settings.script;
    final scale = settings.fontSizeScale;
    final lineHeight = settings.lineSpacing.height;

    return LayoutBuilder(builder: (context, constraints) {
      final wide = constraints.maxWidth >= 560;
      final baseFont = wide ? 24.0 : (constraints.maxWidth < 380 ? 19.0 : 21.0);
      final fontSize = baseFont * scale;
      final transcriptionStyle = TextStyle(
        fontSize: 15.0 * (0.85 + 0.15 * scale),
        color: palette.transcription,
        height: 1.45,
      );
      final parts = line.localTranscription;
      // room for one hemistich: the line minus the padding, the bayt number and the gaps
      final n = line.hemistichs.isEmpty ? 1 : line.hemistichs.length;
      final lineWidth = constraints.maxWidth - 8 - _numberWidth - 8;
      final hemistichWidth = wide ? (lineWidth - _gap * (n - 1)) / n : lineWidth;
      final scaler = MediaQuery.textScalerOf(context);

      final hemistichCells = <Widget>[
        for (var i = 0; i < line.hemistichs.length; i++)
          Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              _buildHemistichSlot(
                i,
                line.hemistichs[i],
                first: i == 0,
                size: fontSize,
                lineHeight: lineHeight,
                script: script,
                palette: palette,
                strings: settings.strings,
                hemistichWidth: hemistichWidth,
                scaler: scaler,
              ),
              if (showTranscription && i < parts.length && parts[i].isNotEmpty && !_isHidden(i))
                Padding(
                  padding: const EdgeInsets.only(bottom: 8),
                  child: Directionality(
                    textDirection: TextDirection.ltr,
                    child: Text(
                      parts[i],
                      textAlign: TextAlign.right,
                      style: transcriptionStyle,
                    ),
                  ),
                ),
            ],
          ),
      ];

      final Widget text = wide
          ? Row(
              textDirection: TextDirection.rtl,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                for (var i = 0; i < hemistichCells.length; i++) ...[
                  if (i > 0) const SizedBox(width: _gap),
                  Expanded(child: hemistichCells[i]),
                ],
              ],
            )
          : Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: hemistichCells,
            );

      final extraParts = parts.length > line.hemistichs.length
          ? parts.sublist(line.hemistichs.length)
          : const <String>[];

      final content = Container(
        padding: const EdgeInsets.symmetric(vertical: 4, horizontal: 4),
        decoration: highlighted
            ? BoxDecoration(
                color: palette.gold.withValues(alpha: 0.12),
                border: BorderDirectional(start: BorderSide(color: palette.gold, width: 3)),
                borderRadius: BorderRadius.circular(4),
              )
            : null,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              textDirection: TextDirection.rtl,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                SizedBox(
                  width: _numberWidth,
                  child: Padding(
                    padding: const EdgeInsets.only(top: 10),
                    child: Column(
                      children: [
                        Container(
                          width: 28,
                          height: 28,
                          alignment: Alignment.center,
                          decoration: BoxDecoration(
                            shape: BoxShape.circle,
                            color: palette.gold.withValues(alpha: highlighted ? 0.18 : 0.06),
                            border: Border.all(
                              color: palette.gold.withValues(alpha: highlighted ? 0.9 : 0.5),
                              width: 1,
                            ),
                          ),
                          child: Text(
                            '${line.baytNumber ?? ''}',
                            textAlign: TextAlign.center,
                            style: TextStyle(
                              fontSize: 11,
                              color: palette.gold,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ),
                        if (noted)
                          Padding(
                            padding: const EdgeInsets.only(top: 3),
                            child: Icon(Icons.bookmark, size: 13, color: palette.gold),
                          ),
                      ],
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(child: text),
              ],
            ),
            if (showTranscription && extraParts.isNotEmpty)
              Padding(
                padding: const EdgeInsets.only(right: _numberWidth + 8, bottom: 8),
                child: Directionality(
                  textDirection: TextDirection.ltr,
                  child: Text(
                    extraParts.join('   |   '),
                    textAlign: TextAlign.right,
                    style: transcriptionStyle,
                  ),
                ),
              ),
          ],
        ),
      );

      if (onLongPress == null) return content;
      return InkWell(
        onLongPress: onLongPress,
        borderRadius: BorderRadius.circular(6),
        child: content,
      );
    });
  }

  TextStyle _style(double size, double lineHeight, ArabicScript script, DiwanPalette palette) =>
      arabicStyle(size: size, height: lineHeight, script: script, color: palette.ink);

  Widget _buildHemistichSlot(
    int index,
    String text, {
    required bool first,
    required double size,
    required double lineHeight,
    required ArabicScript script,
    required DiwanPalette palette,
    required AppStrings strings,
    required double hemistichWidth,
    required TextScaler scaler,
  }) {
    final hidden = _isHidden(index);
    // Wolofal: the first width that fits is used; FittedBox only shrinks what even the
    // narrowest width cannot fit (and the classical style, as before)
    final family = script == ArabicScript.wolofal
        ? (fitWolofalFamily(text, _style(size, lineHeight, script, palette), hemistichWidth, scaler) ??
            wolofalWidths.last)
        : null;
    final child = FittedBox(
      fit: BoxFit.scaleDown,
      alignment: Alignment.centerRight,
      child: _hemistich(
        text,
        first: first,
        size: size,
        lineHeight: lineHeight,
        align: TextAlign.right,
        script: script,
        palette: palette,
        family: family,
      ),
    );

    if (hifzMode == HifzMode.off) return child;

    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: () {
        HapticFeedback.selectionClick();
        onToggleReveal?.call(index);
      },
      child: hidden
          ? Container(
              margin: const EdgeInsets.symmetric(vertical: 6),
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
              decoration: BoxDecoration(
                color: palette.stone,
                borderRadius: BorderRadius.circular(6),
                border: Border.all(color: palette.rule),
              ),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.center,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(Icons.visibility_outlined, size: 15, color: palette.muted),
                  const SizedBox(width: 6),
                  Flexible(
                    child: Text(
                      strings.t('hifz.tapToReveal'),
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(fontSize: 12, color: palette.muted, fontWeight: FontWeight.w600),
                    ),
                  ),
                ],
              ),
            )
          : child,
    );
  }

  Widget _hemistich(
    String text, {
    required bool first,
    required double size,
    required double lineHeight,
    required TextAlign align,
    required ArabicScript script,
    required DiwanPalette palette,
    String? family,
  }) {
    var style = _style(size, lineHeight, script, palette);
    if (family != null) style = style.copyWith(fontFamily: family);
    if (!(first && highlightInitial)) {
      return Text(
        text,
        textDirection: TextDirection.rtl,
        textAlign: align,
        maxLines: 1,
        softWrap: false,
        style: style,
      );
    }
    final split = splitInitial(text);
    return Text.rich(
      TextSpan(
        style: style,
        children: [
          TextSpan(text: split.initial + split.joiner, style: TextStyle(color: palette.rubric)),
          TextSpan(text: split.joiner + split.rest),
        ],
      ),
      textDirection: TextDirection.rtl,
      textAlign: align,
      maxLines: 1,
      softWrap: false,
    );
  }
}
