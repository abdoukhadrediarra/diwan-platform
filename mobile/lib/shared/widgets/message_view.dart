import 'package:flutter/material.dart';

import '../../core/api_client.dart';
import '../../core/settings.dart';
import '../../core/theme.dart';
import '../../features/settings/settings_screen.dart';

/// A centred message with an optional action: loading errors, empty lists, "not found".
class MessageView extends StatelessWidget {
  const MessageView({
    super.key,
    required this.title,
    required this.message,
    this.actionLabel,
    this.onAction,
    this.showSettings = false,
  });

  final String title;
  final String message;
  final String? actionLabel;
  final VoidCallback? onAction;
  final bool showSettings;

  /// The right message for an error thrown while loading.
  factory MessageView.forError(
    BuildContext context,
    Object? error, {
    required VoidCallback onRetry,
    String? notFoundMessage,
  }) {
    final strings = SettingsScope.of(context).strings;
    final notFound = error is ApiException && error.notFound;
    return MessageView(
      title: notFound ? strings.t('error.notFound') : strings.t('error.loadFailed'),
      message: notFound ? (notFoundMessage ?? '$error') : '$error',
      actionLabel: notFound ? null : strings.t('state.retry'),
      onAction: notFound ? null : onRetry,
      showSettings: !notFound,
    );
  }

  @override
  Widget build(BuildContext context) {
    final palette = DiwanPalette.of(context);
    final strings = SettingsScope.of(context).strings;
    return Center(
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(28),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              title,
              textAlign: TextAlign.center,
              style: TextStyle(fontFamily: arabicFont, fontSize: 26, fontWeight: FontWeight.w700, color: palette.ink),
            ),
            const SizedBox(height: 10),
            Text(
              message,
              textAlign: TextAlign.center,
              style: TextStyle(fontSize: 16, color: palette.muted, height: 1.5),
            ),
            if (actionLabel != null) ...[
              const SizedBox(height: 20),
              FilledButton(onPressed: onAction, child: Text(actionLabel!)),
            ],
            if (showSettings)
              TextButton(
                onPressed: () => Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => const SettingsScreen())),
                child: Text(strings.t('settings.serverTitle')),
              ),
          ],
        ),
      ),
    );
  }
}
