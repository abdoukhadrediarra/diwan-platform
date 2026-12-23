import 'package:flutter/material.dart';

import '../../core/i18n.dart';
import '../../core/settings.dart';
import '../../core/theme.dart';

/// Compact AppBar menu to switch between French, English, Arabic, and Wolof.
class LanguageMenu extends StatelessWidget {
  const LanguageMenu({super.key});

  @override
  Widget build(BuildContext context) {
    final settings = SettingsScope.of(context);
    final palette = DiwanPalette.of(context);
    final current = settings.language;

    return PopupMenuButton<AppLanguage>(
      tooltip: settings.strings.t('menu.language'),
      initialValue: current,
      onSelected: settings.setLanguage,
      itemBuilder: (context) => [
        for (final lang in AppLanguage.values)
          PopupMenuItem<AppLanguage>(
            value: lang,
            child: Row(
              children: [
                SizedBox(
                  width: 30,
                  child: Text(
                    lang.shortCode,
                    style: TextStyle(
                      fontWeight: FontWeight.w700,
                      color: lang == current ? palette.emerald : palette.muted,
                    ),
                  ),
                ),
                Expanded(
                  child: Text(
                    lang.label,
                    style: TextStyle(
                      fontWeight: lang == current ? FontWeight.w700 : FontWeight.w400,
                      color: lang == current ? palette.emerald : palette.ink,
                    ),
                  ),
                ),
                if (lang == current) Icon(Icons.check, size: 18, color: palette.emerald),
              ],
            ),
          ),
      ],
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
          decoration: BoxDecoration(
            border: Border.all(color: palette.rule),
            borderRadius: BorderRadius.circular(6),
            color: palette.sheet,
          ),
          child: Text(
            current.shortCode,
            style: TextStyle(
              fontWeight: FontWeight.w700,
              fontSize: 13,
              color: palette.emerald,
            ),
          ),
        ),
      ),
    );
  }
}
