import 'package:flutter/material.dart';

import '../../core/theme/app_theme.dart';

/// Laadindicator in het midden van een vlak, eventueel met een korte tekst.
class BkLoading extends StatelessWidget {
  const BkLoading({super.key, this.message, this.padding = const EdgeInsets.all(BkSpace.section)});

  final String? message;
  final EdgeInsetsGeometry padding;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: padding,
      child: Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const SizedBox(
              width: 28,
              height: 28,
              child: CircularProgressIndicator(strokeWidth: 2.6, color: BkColors.gold),
            ),
            if (message != null) ...[
              const SizedBox(height: BkSpace.md),
              Text(message!, textAlign: TextAlign.center, style: BkText.body(size: 13, color: BkColors.muted)),
            ],
          ],
        ),
      ),
    );
  }
}

/// Lege toestand of foutmelding: icoon, titel, uitleg en optioneel een knop.
/// Gebruik [BkMessage.error] voor fouten (met "Opnieuw proberen").
class BkMessage extends StatelessWidget {
  const BkMessage({
    super.key,
    required this.icon,
    required this.title,
    this.message,
    this.actionLabel,
    this.onAction,
    this.isError = false,
    this.compact = false,
  });

  const BkMessage.error({
    super.key,
    this.title = 'Er ging iets mis',
    this.message,
    this.actionLabel = 'Opnieuw proberen',
    this.onAction,
    this.compact = false,
  })  : icon = Icons.wifi_off_rounded,
        isError = true;

  final IconData icon;
  final String title;
  final String? message;
  final String? actionLabel;
  final VoidCallback? onAction;
  final bool isError;

  /// Kleinere variant voor binnen een kaart of lijst.
  final bool compact;

  @override
  Widget build(BuildContext context) {
    final accent = isError ? BkColors.danger : BkColors.gold;
    return Padding(
      padding: EdgeInsets.symmetric(horizontal: BkSpace.xxl, vertical: compact ? BkSpace.lg : BkSpace.section),
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 420),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                width: compact ? 48 : 64,
                height: compact ? 48 : 64,
                decoration: BoxDecoration(
                  color: accent.withValues(alpha: 0.12),
                  shape: BoxShape.circle,
                ),
                child: Icon(icon, color: accent, size: compact ? 24 : 30),
              ),
              SizedBox(height: compact ? BkSpace.md : BkSpace.lg),
              Text(
                title,
                textAlign: TextAlign.center,
                style: BkText.display(size: compact ? 17 : 20),
              ),
              if (message != null) ...[
                const SizedBox(height: BkSpace.sm),
                Text(
                  message!,
                  textAlign: TextAlign.center,
                  style: BkText.body(size: 14, color: BkColors.muted, height: 1.45),
                ),
              ],
              if (actionLabel != null && onAction != null) ...[
                const SizedBox(height: BkSpace.xl),
                OutlinedButton.icon(
                  onPressed: onAction,
                  icon: Icon(isError ? Icons.refresh_rounded : Icons.arrow_forward_rounded, size: 18),
                  label: Text(actionLabel!),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}
