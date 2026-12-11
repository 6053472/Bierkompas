import 'package:flutter/material.dart';

/// Compacte preview van een brouwerij of horecazaak boven een kaartmarker:
/// afbeelding, naam, plaats en een korte hint. Een tik/klik op de kaart opent
/// het volledige detailvenster (via [onTap]).
///
/// Op de computer verschijnt hij bij hover, op een telefoon na de eerste tik
/// op een marker (zie map_page.dart).
class MarkerPreviewCard extends StatelessWidget {
  static const double width = 240;
  static const double height = 76;

  /// Ruimte tussen de onderkant van de kaart en het midden van de marker, zodat
  /// de preview net boven de (maximaal 46 px grote) pin staat.
  static const double gapAbovePoint = 27;

  const MarkerPreviewCard({
    super.key,
    required this.title,
    required this.subtitle,
    required this.image,
    required this.hint,
    required this.onTap,
    this.titleStyle,
    this.subtitleStyle,
    this.hintStyle,
  });

  final String title;
  final String subtitle;
  final Widget image;
  final String hint;
  final VoidCallback onTap;
  final TextStyle? titleStyle;
  final TextStyle? subtitleStyle;
  final TextStyle? hintStyle;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        width: width,
        height: height,
        padding: const EdgeInsets.all(8),
        decoration: BoxDecoration(
          color: const Color(0xFF2C221C),
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: const Color(0xFFD4B28C)),
          boxShadow: const [BoxShadow(color: Color(0x66000000), blurRadius: 10, offset: Offset(0, 3))],
        ),
        child: Row(
          children: [
            Container(
              width: 58,
              height: 58,
              decoration: BoxDecoration(color: const Color(0xFF1E1712), borderRadius: BorderRadius.circular(10)),
              clipBehavior: Clip.antiAlias,
              child: image,
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    title,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: titleStyle ?? const TextStyle(color: Colors.white, fontSize: 14, fontWeight: FontWeight.bold),
                  ),
                  if (subtitle.isNotEmpty) ...[
                    const SizedBox(height: 2),
                    Text(
                      subtitle,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: subtitleStyle ?? const TextStyle(color: Color(0xFF9E8A7D), fontSize: 12),
                    ),
                  ],
                  const SizedBox(height: 3),
                  Text(
                    hint,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: hintStyle ?? const TextStyle(color: Color(0xFFD4B28C), fontSize: 11),
                  ),
                ],
              ),
            ),
            const Icon(Icons.chevron_right, color: Color(0xFFD4B28C), size: 20),
          ],
        ),
      ),
    );
  }
}
