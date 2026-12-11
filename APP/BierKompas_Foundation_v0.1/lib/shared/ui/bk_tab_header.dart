import 'package:flutter/material.dart';

import '../../core/theme/app_theme.dart';
import '../bierkompas_logo.dart';
import '../profile_avatar_button.dart';

/// Kop van de vijf hoofdtabbladen (Ontdek, Agenda, Favorieten, Kaart, Profiel).
/// Overal dezelfde opbouw:
///   1. merkbalk: streak links, logo in het midden (tik = naar Home),
///      profielfoto rechts;
///   2. titelregel: icoon, titel en ondertitel, met optionele knoppen;
///   3. optioneel iets eronder (bijv. tabbladen van de kaart).
/// Het paneel loopt door achter de statusbalk en heeft een afgeronde onderrand,
/// net als de koppen van de subpagina's (zie AppBarTheme).
class BkTabHeader extends StatelessWidget {
  const BkTabHeader({
    super.key,
    this.onLogoTap,
    this.streak = 0,
    this.avatarUrl,
    this.onProfileTap,
    this.icon,
    this.title,
    this.subtitle,
    this.actions = const [],
    this.bottom,
    this.maxContentWidth = BkLayout.contentMaxWidth,
  });

  final VoidCallback? onLogoTap;
  final int streak;
  final String? avatarUrl;
  final VoidCallback? onProfileTap;
  final IconData? icon;
  final String? title;
  final String? subtitle;
  final List<Widget> actions;
  final Widget? bottom;

  /// Breedte van de inhoud van de kop op grote schermen (gelijk aan die van de
  /// pagina eronder, zodat alles netjes onder elkaar staat).
  final double maxContentWidth;

  static const _sideSlot = 76.0;

  @override
  Widget build(BuildContext context) {
    final topInset = MediaQuery.paddingOf(context).top;
    return Material(
      color: BkColors.surface,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(bottom: Radius.circular(BkRadius.header)),
      ),
      clipBehavior: Clip.antiAlias,
      child: Padding(
        padding: EdgeInsets.only(top: topInset),
        child: LayoutBuilder(
          builder: (context, constraints) {
            final h = BkLayout.horizontalPadding(constraints.maxWidth, maxWidth: maxContentWidth);
            return Padding(
              padding: EdgeInsets.fromLTRB(h, BkSpace.sm, h, bottom == null ? BkSpace.xl : BkSpace.xs),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  SizedBox(
                    height: 44,
                    child: Row(
                      children: [
                        SizedBox(
                          width: _sideSlot,
                          child: Align(
                            alignment: Alignment.centerLeft,
                            child: streak > 0 ? BkStreakChip(streak: streak) : null,
                          ),
                        ),
                        Expanded(child: Center(child: BierKompasLogo(height: 32, onTap: onLogoTap))),
                        SizedBox(
                          width: _sideSlot,
                          child: Align(
                            alignment: Alignment.centerRight,
                            child: onProfileTap == null
                                ? null
                                : ProfileAvatarButton(onTap: onProfileTap!, avatarUrl: avatarUrl, size: 38),
                          ),
                        ),
                      ],
                    ),
                  ),
                  if (title != null) ...[
                    const SizedBox(height: BkSpace.lg),
                    Row(
                      children: [
                        if (icon != null) ...[
                          BkIconBadge(icon: icon!),
                          const SizedBox(width: BkSpace.md),
                        ],
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Text(
                                title!,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: BkText.display(size: 24),
                              ),
                              if (subtitle != null) ...[
                                const SizedBox(height: 2),
                                Text(
                                  subtitle!,
                                  maxLines: 2,
                                  overflow: TextOverflow.ellipsis,
                                  style: BkText.body(size: 13, color: BkColors.muted, height: 1.35),
                                ),
                              ],
                            ],
                          ),
                        ),
                        for (final action in actions) ...[
                          const SizedBox(width: BkSpace.sm),
                          action,
                        ],
                      ],
                    ),
                  ],
                  if (bottom != null) ...[
                    const SizedBox(height: BkSpace.sm),
                    bottom!,
                  ],
                ],
              ),
            );
          },
        ),
      ),
    );
  }
}

/// Rond icoon (zelfde vorm als op de tegels van Ontdek en de secties van
/// Favorieten), voor titels van koppen en secties.
class BkIconBadge extends StatelessWidget {
  const BkIconBadge({super.key, required this.icon, this.size = 42});

  final IconData icon;
  final double size;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        color: BkColors.gold.withValues(alpha: 0.14),
        shape: BoxShape.circle,
        border: Border.all(color: BkColors.gold.withValues(alpha: 0.22)),
      ),
      child: Icon(icon, color: BkColors.gold, size: size * 0.52),
    );
  }
}

/// "🔥 3": aantal dagen op rij actief.
class BkStreakChip extends StatelessWidget {
  const BkStreakChip({super.key, required this.streak});

  final int streak;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      label: '$streak dagen op rij actief',
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
        decoration: BoxDecoration(
          color: BkColors.gold.withValues(alpha: 0.15),
          borderRadius: BorderRadius.circular(20),
          border: Border.all(color: BkColors.gold.withValues(alpha: 0.4)),
        ),
        child: Text(
          '🔥 $streak',
          maxLines: 1,
          softWrap: false,
          style: BkText.body(size: 13, color: BkColors.gold, weight: FontWeight.w700),
        ),
      ),
    );
  }
}

/// Ronde knop in een kop (bijv. "Bier scannen", "Beheer"). [highlighted]
/// geeft een gevulde gouden knop voor een opvallende actie.
class BkHeaderAction extends StatelessWidget {
  const BkHeaderAction({
    super.key,
    required this.icon,
    required this.tooltip,
    required this.onPressed,
    this.highlighted = false,
  });

  final IconData icon;
  final String tooltip;
  final VoidCallback onPressed;
  final bool highlighted;

  @override
  Widget build(BuildContext context) {
    return Tooltip(
      message: tooltip,
      child: Material(
        color: highlighted ? BkColors.amber : BkColors.surfaceHigh,
        shape: const CircleBorder(),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onPressed,
          child: SizedBox(
            width: 42,
            height: 42,
            child: Icon(icon, size: 21, color: highlighted ? BkColors.onGold : BkColors.gold),
          ),
        ),
      ),
    );
  }
}
