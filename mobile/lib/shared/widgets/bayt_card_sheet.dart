import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';

import '../../core/image_saver.dart';
import '../../core/settings.dart';
import '../../core/theme.dart';
import '../../data/models/poem.dart';

enum _CardTheme { emerald, parchment, amoled }

/// Opens an interactive sheet to preview and share a calligraphic PNG card of one bayt.
Future<void> showBaytCardSheet(BuildContext context, PoemDetail poem, PoemLine line) {
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    showDragHandle: true,
    builder: (_) => _BaytCardSheet(poem: poem, line: line),
  );
}

class _BaytCardSheet extends StatefulWidget {
  const _BaytCardSheet({required this.poem, required this.line});

  final PoemDetail poem;
  final PoemLine line;

  @override
  State<_BaytCardSheet> createState() => _BaytCardSheetState();
}

class _BaytCardSheetState extends State<_BaytCardSheet> {
  final _boundaryKey = GlobalKey();
  _CardTheme _theme = _CardTheme.emerald;
  bool _includeTranscription = true;
  bool _sharing = false;

  Future<void> _shareCard() async {
    if (_sharing) return;
    HapticFeedback.selectionClick();
    setState(() => _sharing = true);
    try {
      final boundary = _boundaryKey.currentContext?.findRenderObject() as RenderRepaintBoundary?;
      if (boundary == null) return;
      final image = await boundary.toImage(pixelRatio: 3.0);
      final byteData = await image.toByteData(format: ui.ImageByteFormat.png);
      if (byteData == null) return;
      final bytes = byteData.buffer.asUint8List();
      final text = '${widget.line.hemistichs.join('  ·  ')}\n— Cheikh Ahmadou Bamba · '
          'Diwan ${widget.poem.diwanNumber}, Khassida ${widget.poem.summary.number}'
          '${widget.line.baytNumber != null ? ', Bayt ${widget.line.baytNumber}' : ''}';
      await shareImageBytes(
        bytes: bytes,
        filename: '${widget.poem.summary.code}_bayt_${widget.line.baytNumber ?? widget.line.position}.png',
        subject: widget.poem.summary.title,
        fallbackText: text,
      );
    } finally {
      if (mounted) setState(() => _sharing = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final settings = SettingsScope.of(context);
    final strings = settings.strings;
    final palette = DiwanPalette.of(context);

    final (bg1, bg2, border, ink, muted) = switch (_theme) {
      _CardTheme.emerald => (
          const Color(0xFF0A4533),
          const Color(0xFF062C20),
          const Color(0xFFD4AF37),
          const Color(0xFFF8FAF8),
          const Color(0xFFCFE0D8),
        ),
      _CardTheme.parchment => (
          const Color(0xFFFBF5E9),
          const Color(0xFFEFE3CB),
          const Color(0xFF966F28),
          const Color(0xFF291D14),
          const Color(0xFF6E5946),
        ),
      _CardTheme.amoled => (
          const Color(0xFF050807),
          const Color(0xFF000000),
          const Color(0xFFE0BB4D),
          const Color(0xFFEDF1EE),
          const Color(0xFF8B9A92),
        ),
    };

    final transParts = widget.line.localTranscription;

    return SafeArea(
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(20, 4, 20, 24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              strings.t('card.title'),
              style: TextStyle(fontFamily: arabicFont, fontSize: 22, fontWeight: FontWeight.w700, color: palette.ink),
            ),
            const SizedBox(height: 12),
            RepaintBoundary(
              key: _boundaryKey,
              child: AspectRatio(
                aspectRatio: 1,
                child: Container(
                  padding: const EdgeInsets.all(14),
                  decoration: BoxDecoration(
                    gradient: LinearGradient(
                      begin: Alignment.topLeft,
                      end: Alignment.bottomRight,
                      colors: [bg1, bg2],
                    ),
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: Container(
                    padding: const EdgeInsets.all(6),
                    decoration: BoxDecoration(
                      border: Border.all(color: border, width: 1.8),
                    ),
                    child: Container(
                      padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 20),
                      decoration: BoxDecoration(
                        border: Border.all(color: border.withValues(alpha: 0.7), width: 0.8),
                      ),
                      child: Column(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          Column(
                            children: [
                              Text(
                                'DIWAN · CHEIKH AHMADOU BAMBA',
                                textAlign: TextAlign.center,
                                style: TextStyle(
                                  fontSize: 10,
                                  fontWeight: FontWeight.w700,
                                  letterSpacing: 1.4,
                                  color: border,
                                ),
                              ),
                              const SizedBox(height: 6),
                              Container(width: 72, height: 1, color: border.withValues(alpha: 0.55)),
                            ],
                          ),
                          Expanded(
                            child: Center(
                              child: Column(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  for (var i = 0; i < widget.line.hemistichs.length; i++) ...[
                                    FittedBox(
                                      fit: BoxFit.scaleDown,
                                      child: Text(
                                        widget.line.hemistichs[i],
                                        textDirection: TextDirection.rtl,
                                        textAlign: TextAlign.center,
                                        maxLines: 1,
                                        softWrap: false,
                                        style: arabicStyle(
                                          size: 22,
                                          weight: FontWeight.w700,
                                          color: ink,
                                          height: 1.8,
                                          script: settings.script,
                                        ),
                                      ),
                                    ),
                                    if (_includeTranscription && i < transParts.length && transParts[i].isNotEmpty)
                                      Padding(
                                        padding: const EdgeInsets.only(top: 2, bottom: 10),
                                        child: Text(
                                          transParts[i],
                                          textAlign: TextAlign.center,
                                          style: TextStyle(
                                            fontSize: 11,
                                            fontStyle: FontStyle.italic,
                                            color: muted,
                                            height: 1.35,
                                          ),
                                        ),
                                      )
                                    else
                                      const SizedBox(height: 8),
                                  ],
                                ],
                              ),
                            ),
                          ),
                          Column(
                            children: [
                              Text('❖', style: TextStyle(color: border, fontSize: 13)),
                              const SizedBox(height: 4),
                              Text(
                                widget.poem.summary.title,
                                textDirection: TextDirection.rtl,
                                textAlign: TextAlign.center,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(fontFamily: arabicFont, fontSize: 13, fontWeight: FontWeight.w700, color: ink),
                              ),
                              Text(
                                '${strings.t('diwan.label')} ${widget.poem.diwanNumber} · '
                                '${strings.t('poem.label')} ${widget.poem.summary.number}'
                                '${widget.line.baytNumber != null ? ' · Bayt ${widget.line.baytNumber}' : ''}',
                                style: TextStyle(fontSize: 10, fontWeight: FontWeight.w600, color: muted),
                              ),
                            ],
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
            ),
            const SizedBox(height: 14),
            Wrap(
              spacing: 8,
              children: [
                _themeChip(strings.t('card.themeEmerald'), _CardTheme.emerald, palette),
                _themeChip(strings.t('card.themeParchment'), _CardTheme.parchment, palette),
                _themeChip(strings.t('card.themeAmoled'), _CardTheme.amoled, palette),
              ],
            ),
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              title: Text(strings.t('card.includeTranscription'), style: TextStyle(color: palette.ink)),
              value: _includeTranscription,
              onChanged: (v) => setState(() => _includeTranscription = v),
            ),
            FilledButton.icon(
              onPressed: _sharing ? null : _shareCard,
              icon: _sharing
                  ? const SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2))
                  : const Icon(Icons.share_outlined),
              label: Text(strings.t('card.share')),
            ),
          ],
        ),
      ),
    );
  }

  Widget _themeChip(String label, _CardTheme value, DiwanPalette palette) {
    final selected = _theme == value;
    return ChoiceChip(
      label: Text(label),
      selected: selected,
      showCheckmark: false,
      selectedColor: palette.emerald,
      labelStyle: TextStyle(
        fontWeight: FontWeight.w600,
        color: selected ? palette.onEmerald : palette.ink,
      ),
      onSelected: (_) {
        HapticFeedback.selectionClick();
        setState(() => _theme = value);
      },
    );
  }
}
