import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';

const _card = Color(0xFF2C221C);
const _imageBackground = Color(0xFF1E1712);
const _primary = Color(0xFFD4B28C);
const _onPrimary = Color(0xFF1E1712);
const _onSurface = Color(0xFFEFE6DD);
const _muted = Color(0xFF9E8A7D);

/// Compact informatievenster bij een kaartpin (brouwerij, proeflokaal, horeca
/// of evenement): afbeelding/logo, naam, plaats of datum, een kort stukje
/// informatie, een knop "Navigeer" en een knop naar de volledige details.
///
/// Twee vormen (zie map_page.dart):
/// * zwevend boven de pin, als de muis over een pin gaat (web/computer);
///   vaste maat [floatingWidth] x [floatingHeight];
/// * als kaartje onderaan het scherm na een tik op een pin (telefoon), zoals
///   in Google Maps ([onClose] gezet).
class MarkerPreviewCard extends StatelessWidget {
  static const double floatingWidth = 290;
  static const double floatingHeight = 130;

  /// Ruimte tussen de onderkant van het zwevende venster en het midden van de
  /// pin, zodat het venster net boven de (maximaal 46 px grote) pin staat.
  static const double gapAbovePoint = 27;

  const MarkerPreviewCard({
    super.key,
    required this.title,
    required this.subtitle,
    required this.info,
    required this.image,
    required this.onNavigate,
    required this.onDetails,
    this.detailsLabel = 'Details',
    this.onClose,
  });

  final String title;
  final String subtitle;
  final String info;
  final Widget image;

  /// Null als de locatie geen coördinaten heeft (dan geen knop "Navigeer").
  final VoidCallback? onNavigate;
  final VoidCallback onDetails;
  final String detailsLabel;

  /// Alleen bij het kaartje onderaan: sluitknop rechtsboven.
  final VoidCallback? onClose;

  bool get _floating => onClose == null;

  @override
  Widget build(BuildContext context) {
    final imageSize = _floating ? 56.0 : 72.0;
    final card = Material(
      color: _card,
      borderRadius: BorderRadius.circular(16),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onDetails,
        child: Container(
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: _primary.withValues(alpha: _floating ? 1 : 0.5)),
          ),
          padding: const EdgeInsets.all(10),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Container(
                    width: imageSize,
                    height: imageSize,
                    decoration: BoxDecoration(color: _imageBackground, borderRadius: BorderRadius.circular(10)),
                    clipBehavior: Clip.antiAlias,
                    child: image,
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          title,
                          maxLines: _floating ? 1 : 2,
                          overflow: TextOverflow.ellipsis,
                          style: GoogleFonts.playfairDisplay(color: _onSurface, fontSize: 15, fontWeight: FontWeight.bold, height: 1.2),
                        ),
                        if (subtitle.isNotEmpty) ...[
                          const SizedBox(height: 2),
                          Text(
                            subtitle,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: GoogleFonts.inter(color: _primary, fontSize: 12, fontWeight: FontWeight.w600),
                          ),
                        ],
                        if (info.isNotEmpty) ...[
                          const SizedBox(height: 2),
                          Text(
                            info,
                            maxLines: _floating ? 1 : 2,
                            overflow: TextOverflow.ellipsis,
                            style: GoogleFonts.inter(color: _muted, fontSize: 12, height: 1.3),
                          ),
                        ],
                      ],
                    ),
                  ),
                  if (onClose != null)
                    IconButton(
                      tooltip: 'Sluiten',
                      onPressed: onClose,
                      visualDensity: VisualDensity.compact,
                      padding: EdgeInsets.zero,
                      constraints: const BoxConstraints(minWidth: 32, minHeight: 32),
                      icon: const Icon(Icons.close, color: _muted, size: 20),
                    ),
                ],
              ),
              const SizedBox(height: 10),
              Row(
                children: [
                  if (onNavigate != null) ...[
                    Expanded(
                      child: FilledButton.icon(
                        onPressed: onNavigate,
                        style: FilledButton.styleFrom(
                          backgroundColor: _primary,
                          foregroundColor: _onPrimary,
                          minimumSize: const Size(0, 36),
                          padding: const EdgeInsets.symmetric(horizontal: 10),
                          // Muisvenster compact; op touch de volle tikgrootte.
                          tapTargetSize: _floating ? MaterialTapTargetSize.shrinkWrap : null,
                          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                        ),
                        icon: const Icon(Icons.directions, size: 18),
                        label: Text('Navigeer', style: GoogleFonts.inter(fontWeight: FontWeight.bold, fontSize: 13)),
                      ),
                    ),
                    const SizedBox(width: 8),
                  ],
                  Expanded(
                    child: OutlinedButton(
                      onPressed: onDetails,
                      style: OutlinedButton.styleFrom(
                        foregroundColor: _primary,
                        side: const BorderSide(color: _primary),
                        minimumSize: const Size(0, 36),
                        padding: const EdgeInsets.symmetric(horizontal: 10),
                        tapTargetSize: _floating ? MaterialTapTargetSize.shrinkWrap : null,
                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                      ),
                      child: Text(detailsLabel,
                          maxLines: 1, overflow: TextOverflow.ellipsis, style: GoogleFonts.inter(fontWeight: FontWeight.w600, fontSize: 13)),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );

    return DecoratedBox(
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(16),
        boxShadow: const [BoxShadow(color: Color(0x80000000), blurRadius: 14, offset: Offset(0, 4))],
      ),
      child: _floating ? SizedBox(width: floatingWidth, height: floatingHeight, child: card) : card,
    );
  }
}
