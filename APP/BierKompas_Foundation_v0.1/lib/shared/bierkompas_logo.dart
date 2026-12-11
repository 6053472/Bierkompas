import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';

/// Het BierKompas-logo (assets/branding/bierkompas_logo.jpg, 473x123). Een
/// tik/klik voert [onTap] uit; op de hoofdtabbladen is dat "terug naar Home".
/// Het logo is een rechthoekige afbeelding met eigen achtergrond; met afgeronde
/// hoeken en een dun gouden randje staat het als een "badge" in de kop.
class BierKompasLogo extends StatelessWidget {
  const BierKompasLogo({super.key, this.onTap, this.height = 48});

  static const asset = 'assets/branding/bierkompas_logo.jpg';

  final VoidCallback? onTap;
  final double height;

  @override
  Widget build(BuildContext context) {
    final radius = BorderRadius.circular(height * 0.18);
    final image = DecoratedBox(
      decoration: BoxDecoration(
        borderRadius: radius,
        border: Border.all(color: const Color(0xFFD4B28C).withValues(alpha: 0.35)),
        boxShadow: const [BoxShadow(color: Color(0x55000000), blurRadius: 8, offset: Offset(0, 2))],
      ),
      child: ClipRRect(
        borderRadius: radius,
        child: Image.asset(
          asset,
          height: height,
          fit: BoxFit.contain,
          filterQuality: FilterQuality.medium,
          errorBuilder: (_, __, ___) => SizedBox(
            height: height,
            child: Padding(
              padding: EdgeInsets.symmetric(horizontal: height * 0.3),
              child: Center(
                child: Text(
                  'BIERKOMPAS',
                  style: GoogleFonts.playfairDisplay(
                    color: const Color(0xFFD4B28C),
                    fontSize: height * 0.42,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
    if (onTap == null) return image;
    return Semantics(
      button: true,
      label: 'BierKompas, naar Home',
      child: MouseRegion(
        cursor: SystemMouseCursors.click,
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: onTap,
          child: image,
        ),
      ),
    );
  }
}
