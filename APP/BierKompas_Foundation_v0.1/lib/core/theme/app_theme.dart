import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';

/// Kleuren van BierKompas. Dezelfde waarden die de schermen al los gebruikten
/// (donker bruin, goud, crème), nu op één plek, zodat ook standaardonderdelen
/// van Flutter (dialogen, meldingen, datumkiezers, schakelaars) erbij passen.
class BkColors {
  BkColors._();

  static const background = Color(0xFF1E1712);
  static const surface = Color(0xFF2C221C);
  static const surfaceHigh = Color(0xFF3C3028);
  static const surfaceHighest = Color(0xFF46372D);
  static const field = Color(0xFF241B16);
  static const navBar = Color(0xFF16100D);
  static const outline = Color(0xFF3E312A);
  static const outlineStrong = Color(0xFF6B5D50);

  static const gold = Color(0xFFD4B28C);
  static const onGold = Color(0xFF1E1712);
  static const amber = Color(0xFFD4A340);
  static const cream = Color(0xFFEFE6DD);
  static const muted = Color(0xFF9E8A7D);

  static const danger = Color(0xFFE57373);
  static const success = Color(0xFF6FBF73);
}

/// Afstanden en afrondingen van het ontwerpsysteem.
class BkSpace {
  BkSpace._();

  static const xs = 4.0;
  static const sm = 8.0;
  static const md = 12.0;
  static const lg = 16.0;
  static const xl = 20.0;
  static const xxl = 24.0;
  static const section = 32.0;
}

class BkRadius {
  BkRadius._();

  static const sm = 10.0;
  static const md = 14.0;
  static const lg = 20.0;

  /// Onderrand van alle koppen (hoofdtabbladen en subpagina's).
  static const header = 24.0;
}

/// Breedtes voor tablets en desktops: inhoud wordt niet breder dan dit en
/// staat dan in het midden.
class BkLayout {
  BkLayout._();

  /// Lijsten, formulieren en overzichten.
  static const contentMaxWidth = 960.0;

  /// Rustige leespagina's (profiel, instellingen, formulieren).
  static const readingMaxWidth = 720.0;

  /// Horizontale marge van een pagina met inhoud van hoogstens [maxWidth].
  /// Op een telefoon [minPadding]; op een breed scherm zo veel dat de inhoud
  /// precies [maxWidth] breed is en in het midden staat. Zo blijft de
  /// scrollbare lijst zelf schermbreed (scrollen werkt ook naast de inhoud).
  static double horizontalPadding(
    double width, {
    double maxWidth = contentMaxWidth,
    double minPadding = BkSpace.lg,
  }) {
    final centered = (width - maxWidth) / 2;
    final base = width >= 600 ? BkSpace.xxl : minPadding;
    return centered > base ? centered : base;
  }

  /// Padding voor de scrollbare inhoud van een (sub)pagina: op een telefoon
  /// precies [minPadding] links en rechts (zoals voorheen), op een groter
  /// scherm een gecentreerde kolom van hoogstens [maxWidth].
  static EdgeInsets pagePadding(
    BuildContext context, {
    double top = 0,
    double bottom = 0,
    double maxWidth = readingMaxWidth,
    double minPadding = BkSpace.lg,
  }) {
    final h = horizontalPadding(MediaQuery.sizeOf(context).width, maxWidth: maxWidth, minPadding: minPadding);
    return EdgeInsets.fromLTRB(h, top, h, bottom);
  }
}

/// Teksten: Playfair Display voor titels (de BierKompas-uitstraling), Inter
/// voor alle overige tekst.
class BkText {
  BkText._();

  static TextStyle display({double size = 26, Color color = BkColors.cream, FontWeight weight = FontWeight.w700}) =>
      GoogleFonts.playfairDisplay(color: color, fontSize: size, fontWeight: weight, height: 1.2);

  static TextStyle body({double size = 14, Color color = BkColors.cream, FontWeight weight = FontWeight.w400, double? height}) =>
      GoogleFonts.inter(color: color, fontSize: size, fontWeight: weight, height: height);

  static TextStyle label({double size = 12, Color color = BkColors.muted}) =>
      GoogleFonts.inter(color: color, fontSize: size, fontWeight: FontWeight.w600, letterSpacing: 0.4);
}

class AppTheme {
  AppTheme._();

  static ThemeData brand() {
    const scheme = ColorScheme(
      brightness: Brightness.dark,
      primary: BkColors.gold,
      onPrimary: BkColors.onGold,
      primaryContainer: BkColors.surfaceHighest,
      onPrimaryContainer: BkColors.cream,
      secondary: BkColors.gold,
      onSecondary: BkColors.onGold,
      secondaryContainer: BkColors.surfaceHigh,
      onSecondaryContainer: BkColors.cream,
      tertiary: BkColors.amber,
      onTertiary: BkColors.onGold,
      error: BkColors.danger,
      onError: BkColors.onGold,
      surface: BkColors.surface,
      onSurface: BkColors.cream,
      onSurfaceVariant: BkColors.muted,
      surfaceContainerLowest: BkColors.navBar,
      surfaceContainerLow: BkColors.field,
      surfaceContainer: BkColors.surface,
      surfaceContainerHigh: BkColors.surfaceHigh,
      surfaceContainerHighest: BkColors.surfaceHighest,
      outline: BkColors.outlineStrong,
      outlineVariant: BkColors.outline,
      inverseSurface: BkColors.cream,
      onInverseSurface: BkColors.background,
      inversePrimary: Color(0xFF7A6355),
      shadow: Colors.black,
      scrim: Colors.black,
      surfaceTint: Colors.transparent,
    );

    final baseText = GoogleFonts.interTextTheme(ThemeData(brightness: Brightness.dark).textTheme)
        .apply(bodyColor: BkColors.cream, displayColor: BkColors.cream);

    final roundedMd = RoundedRectangleBorder(borderRadius: BorderRadius.circular(BkRadius.md));
    final buttonText = GoogleFonts.inter(fontSize: 14, fontWeight: FontWeight.w700);

    return ThemeData(
      useMaterial3: true,
      brightness: Brightness.dark,
      colorScheme: scheme,
      scaffoldBackgroundColor: BkColors.background,
      canvasColor: BkColors.background,
      cardColor: BkColors.surface,
      dividerColor: BkColors.outline,
      textTheme: baseText,
      primaryTextTheme: baseText,
      iconTheme: const IconThemeData(color: BkColors.cream),
      textSelectionTheme: TextSelectionThemeData(
        cursorColor: BkColors.gold,
        selectionColor: BkColors.gold.withValues(alpha: 0.35),
        selectionHandleColor: BkColors.gold,
      ),

      // Koppen van subpagina's: zelfde paneel als de koppen van de hoofdtabbladen.
      appBarTheme: AppBarTheme(
        backgroundColor: BkColors.surface,
        foregroundColor: BkColors.cream,
        elevation: 0,
        scrolledUnderElevation: 0,
        surfaceTintColor: Colors.transparent,
        centerTitle: false,
        iconTheme: const IconThemeData(color: BkColors.cream),
        actionsIconTheme: const IconThemeData(color: BkColors.gold),
        titleTextStyle: GoogleFonts.playfairDisplay(color: BkColors.cream, fontSize: 20, fontWeight: FontWeight.w700),
        shape: const RoundedRectangleBorder(
          borderRadius: BorderRadius.vertical(bottom: Radius.circular(BkRadius.header)),
        ),
      ),

      cardTheme: CardThemeData(
        color: BkColors.surface,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(BkRadius.lg)),
      ),

      dialogTheme: DialogThemeData(
        backgroundColor: BkColors.surface,
        surfaceTintColor: Colors.transparent,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(BkRadius.lg)),
        titleTextStyle: GoogleFonts.playfairDisplay(color: BkColors.cream, fontSize: 20, fontWeight: FontWeight.w700),
        contentTextStyle: GoogleFonts.inter(color: BkColors.cream, fontSize: 14, height: 1.45),
      ),

      bottomSheetTheme: const BottomSheetThemeData(
        backgroundColor: BkColors.surface,
        modalBackgroundColor: BkColors.surface,
        surfaceTintColor: Colors.transparent,
        dragHandleColor: BkColors.outlineStrong,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.vertical(top: Radius.circular(BkRadius.header)),
        ),
      ),

      // Meldingen onderin: zwevend, afgerond, in de huisstijl.
      snackBarTheme: SnackBarThemeData(
        behavior: SnackBarBehavior.floating,
        backgroundColor: BkColors.surfaceHigh,
        contentTextStyle: GoogleFonts.inter(color: BkColors.cream, fontSize: 14, height: 1.35),
        actionTextColor: BkColors.gold,
        closeIconColor: BkColors.muted,
        elevation: 6,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(BkRadius.md),
          side: const BorderSide(color: BkColors.outline),
        ),
      ),

      // Alleen kleuren: de velden hebben elk hun eigen rand en vulling, die
      // blijven zoals ze waren.
      inputDecorationTheme: InputDecorationTheme(
        hintStyle: GoogleFonts.inter(color: BkColors.muted, fontSize: 14),
        labelStyle: GoogleFonts.inter(color: BkColors.muted, fontSize: 14),
        floatingLabelStyle: GoogleFonts.inter(color: BkColors.gold, fontSize: 14),
        helperStyle: GoogleFonts.inter(color: BkColors.muted, fontSize: 12),
        errorStyle: GoogleFonts.inter(color: BkColors.danger, fontSize: 12),
        prefixIconColor: BkColors.muted,
        suffixIconColor: BkColors.muted,
      ),

      elevatedButtonTheme: ElevatedButtonThemeData(
        style: ElevatedButton.styleFrom(
          backgroundColor: BkColors.gold,
          foregroundColor: BkColors.onGold,
          disabledBackgroundColor: BkColors.surfaceHigh,
          disabledForegroundColor: BkColors.muted,
          elevation: 0,
          shape: roundedMd,
          textStyle: buttonText,
        ),
      ),
      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(
          backgroundColor: BkColors.gold,
          foregroundColor: BkColors.onGold,
          shape: roundedMd,
          textStyle: buttonText,
        ),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(
          foregroundColor: BkColors.gold,
          side: BorderSide(color: BkColors.gold.withValues(alpha: 0.6)),
          shape: roundedMd,
          textStyle: buttonText,
        ),
      ),
      textButtonTheme: TextButtonThemeData(
        style: TextButton.styleFrom(
          foregroundColor: BkColors.gold,
          shape: roundedMd,
          textStyle: GoogleFonts.inter(fontSize: 14, fontWeight: FontWeight.w600),
        ),
      ),
      floatingActionButtonTheme: FloatingActionButtonThemeData(
        backgroundColor: BkColors.gold,
        foregroundColor: BkColors.onGold,
        elevation: 3,
        highlightElevation: 4,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(BkRadius.lg)),
        extendedTextStyle: buttonText,
      ),

      chipTheme: ChipThemeData(
        backgroundColor: BkColors.surfaceHigh,
        selectedColor: BkColors.gold,
        labelStyle: GoogleFonts.inter(color: BkColors.cream, fontSize: 13, fontWeight: FontWeight.w600),
        secondaryLabelStyle: GoogleFonts.inter(color: BkColors.onGold, fontSize: 13, fontWeight: FontWeight.w600),
        side: const BorderSide(color: BkColors.outline),
        shape: const StadiumBorder(),
      ),

      switchTheme: SwitchThemeData(
        thumbColor: WidgetStateProperty.resolveWith(
          (s) => s.contains(WidgetState.selected) ? BkColors.onGold : BkColors.muted,
        ),
        trackColor: WidgetStateProperty.resolveWith(
          (s) => s.contains(WidgetState.selected) ? BkColors.gold : BkColors.field,
        ),
        trackOutlineColor: WidgetStateProperty.resolveWith(
          (s) => s.contains(WidgetState.selected) ? Colors.transparent : BkColors.outlineStrong,
        ),
      ),
      checkboxTheme: CheckboxThemeData(
        fillColor: WidgetStateProperty.resolveWith(
          (s) => s.contains(WidgetState.selected) ? BkColors.gold : Colors.transparent,
        ),
        checkColor: const WidgetStatePropertyAll(BkColors.onGold),
        side: const BorderSide(color: BkColors.muted, width: 1.5),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(5)),
      ),
      radioTheme: const RadioThemeData(fillColor: WidgetStatePropertyAll(BkColors.gold)),
      sliderTheme: SliderThemeData(
        activeTrackColor: BkColors.gold,
        inactiveTrackColor: BkColors.outline,
        thumbColor: BkColors.gold,
        overlayColor: BkColors.gold.withValues(alpha: 0.15),
      ),
      progressIndicatorTheme: const ProgressIndicatorThemeData(
        color: BkColors.gold,
        linearTrackColor: BkColors.surfaceHigh,
        circularTrackColor: Colors.transparent,
      ),
      dividerTheme: const DividerThemeData(color: BkColors.outline, thickness: 1),
      listTileTheme: ListTileThemeData(
        iconColor: BkColors.gold,
        textColor: BkColors.cream,
        titleTextStyle: GoogleFonts.inter(color: BkColors.cream, fontSize: 15, fontWeight: FontWeight.w600),
        subtitleTextStyle: GoogleFonts.inter(color: BkColors.muted, fontSize: 13),
      ),
      tabBarTheme: TabBarThemeData(
        labelColor: BkColors.gold,
        unselectedLabelColor: BkColors.muted,
        indicatorColor: BkColors.gold,
        dividerColor: Colors.transparent,
        overlayColor: WidgetStatePropertyAll(BkColors.gold.withValues(alpha: 0.08)),
        labelStyle: GoogleFonts.inter(fontWeight: FontWeight.w700, fontSize: 12),
        unselectedLabelStyle: GoogleFonts.inter(fontWeight: FontWeight.w600, fontSize: 12),
      ),
      popupMenuTheme: PopupMenuThemeData(
        color: BkColors.surfaceHigh,
        surfaceTintColor: Colors.transparent,
        shape: roundedMd,
        textStyle: GoogleFonts.inter(color: BkColors.cream, fontSize: 14),
      ),
      menuTheme: const MenuThemeData(
        style: MenuStyle(
          backgroundColor: WidgetStatePropertyAll(BkColors.surfaceHigh),
          surfaceTintColor: WidgetStatePropertyAll(Colors.transparent),
        ),
      ),
      tooltipTheme: TooltipThemeData(
        decoration: BoxDecoration(
          color: BkColors.surfaceHighest,
          borderRadius: BorderRadius.circular(8),
        ),
        textStyle: GoogleFonts.inter(color: BkColors.cream, fontSize: 12),
      ),
      scrollbarTheme: ScrollbarThemeData(
        thumbColor: WidgetStatePropertyAll(BkColors.muted.withValues(alpha: 0.45)),
        radius: const Radius.circular(8),
      ),
      datePickerTheme: DatePickerThemeData(
        backgroundColor: BkColors.surface,
        surfaceTintColor: Colors.transparent,
        headerBackgroundColor: BkColors.surfaceHigh,
        headerForegroundColor: BkColors.cream,
        dividerColor: BkColors.outline,
        todayBorder: const BorderSide(color: BkColors.gold),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(BkRadius.header)),
        headerHeadlineStyle: GoogleFonts.playfairDisplay(fontSize: 26, fontWeight: FontWeight.w700),
      ),
      timePickerTheme: TimePickerThemeData(
        backgroundColor: BkColors.surface,
        dialBackgroundColor: BkColors.surfaceHigh,
        hourMinuteColor: BkColors.surfaceHigh,
        dayPeriodColor: BkColors.surfaceHigh,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(BkRadius.header)),
      ),
      badgeTheme: const BadgeThemeData(backgroundColor: BkColors.gold, textColor: BkColors.onGold),
    );
  }
}
