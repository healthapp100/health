import 'package:flutter/cupertino.dart' show CupertinoPageTransitionsBuilder;
import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';

/// Visual identity: "paper and pine".
///
/// The app is for people managing a long-term condition, often older and often anxious, so the
/// look is deliberately calm and printed rather than glossy: warm paper surfaces, near-black
/// green ink, one deep pine for actions, one turmeric accent used sparingly for "look here".
/// Structure comes from hairline rules and type, not from tinted cards and icon bubbles.
/// A serif (Fraunces) carries headings and every number that matters; a clean grotesque
/// (Hanken Grotesk) carries the interface. Light and dark share one component builder, so
/// switching brightness changes colour only, never layout.
class AppTheme {
  AppTheme._();

  // Kept as plain constants because the icon generator and a few legacy call sites read them.
  static const Color primary = Color(0xFF1D5B4F);
  static const Color secondary = Color(0xFF2F5D8A);
  static const Color surfaceWarm = Color(0xFFF5F1E8);
  static const Color textPrimary = Color(0xFF17231F);
  static const Color danger = Color(0xFFA8432F);
  static const Color success = Color(0xFF3F7D4E);

  static ThemeData light() => _build(Palette.light);
  static ThemeData dark() => _build(Palette.dark);

  static ThemeData _build(Palette p) {
    final isDark = p.brightness == Brightness.dark;
    final scheme = ColorScheme(
      brightness: p.brightness,
      primary: p.pine,
      onPrimary: p.onPine,
      primaryContainer: p.pineSoft,
      onPrimaryContainer: p.pineDeep,
      secondary: p.sky,
      onSecondary: p.onPine,
      secondaryContainer: p.skySoft,
      onSecondaryContainer: p.sky,
      tertiary: p.moss,
      onTertiary: p.onPine,
      tertiaryContainer: p.mossSoft,
      onTertiaryContainer: p.moss,
      error: p.brick,
      onError: p.onPine,
      errorContainer: p.brickSoft,
      onErrorContainer: p.brick,
      surface: p.paper,
      onSurface: p.ink,
      onSurfaceVariant: p.inkMuted,
      outline: p.inkMuted,
      outlineVariant: p.hairline,
      surfaceContainerLowest: p.paper,
      surfaceContainerLow: p.paper,
      surfaceContainer: p.raised,
      surfaceContainerHigh: p.sunken,
      surfaceContainerHighest: p.sunken,
      inverseSurface: p.ink,
      onInverseSurface: p.paper,
      inversePrimary: p.pineSoft,
      shadow: Colors.black,
      scrim: Colors.black,
      surfaceTint: Colors.transparent,
    );

    final text = _textTheme(p);
    final radius = BorderRadius.circular(10);
    final hairline = BorderSide(color: p.hairline);

    return ThemeData(
      useMaterial3: true,
      brightness: p.brightness,
      colorScheme: scheme,
      scaffoldBackgroundColor: p.paper,
      canvasColor: p.paper,
      textTheme: text,
      primaryTextTheme: text,
      visualDensity: VisualDensity.standard,
      splashFactory: InkRipple.splashFactory,
      splashColor: p.pine.withValues(alpha: 0.08),
      highlightColor: p.pine.withValues(alpha: 0.04),
      hoverColor: p.pine.withValues(alpha: 0.05),
      focusColor: p.turmeric.withValues(alpha: 0.18),
      dividerColor: p.hairline,
      dividerTheme: DividerThemeData(color: p.hairline, thickness: 1, space: 1),
      pageTransitionsTheme: const PageTransitionsTheme(
        builders: {
          TargetPlatform.android: FadeForwardsPageTransitionsBuilder(),
          TargetPlatform.iOS: CupertinoPageTransitionsBuilder(),
          TargetPlatform.windows: FadeForwardsPageTransitionsBuilder(),
          TargetPlatform.macOS: FadeForwardsPageTransitionsBuilder(),
          TargetPlatform.linux: FadeForwardsPageTransitionsBuilder(),
          TargetPlatform.fuchsia: FadeForwardsPageTransitionsBuilder(),
        },
      ),
      appBarTheme: AppBarTheme(
        backgroundColor: p.paper,
        foregroundColor: p.ink,
        elevation: 0,
        scrolledUnderElevation: 0,
        centerTitle: false,
        titleSpacing: 20,
        titleTextStyle: text.titleLarge,
        shape: Border(bottom: BorderSide(color: p.hairline.withValues(alpha: 0))),
      ),
      cardTheme: CardThemeData(
        elevation: 0,
        margin: EdgeInsets.zero,
        color: p.raised,
        surfaceTintColor: Colors.transparent,
        clipBehavior: Clip.antiAlias,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12), side: hairline),
      ),
      listTileTheme: ListTileThemeData(
        iconColor: p.inkMuted,
        textColor: p.ink,
        contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 2),
        minVerticalPadding: 10,
        titleTextStyle: text.titleSmall,
        subtitleTextStyle: text.bodySmall,
        shape: RoundedRectangleBorder(borderRadius: radius),
      ),
      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(
          backgroundColor: p.pine,
          foregroundColor: p.onPine,
          disabledBackgroundColor: p.hairline,
          disabledForegroundColor: p.inkMuted,
          padding: const EdgeInsets.symmetric(vertical: 14, horizontal: 22),
          minimumSize: const Size(48, 48),
          elevation: 0,
          textStyle: text.labelLarge,
          shape: RoundedRectangleBorder(borderRadius: radius),
        ),
      ),
      elevatedButtonTheme: ElevatedButtonThemeData(
        style: ElevatedButton.styleFrom(
          backgroundColor: p.raised,
          foregroundColor: p.ink,
          elevation: 0,
          minimumSize: const Size(48, 48),
          shape: RoundedRectangleBorder(borderRadius: radius, side: hairline),
        ),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(
          foregroundColor: p.ink,
          minimumSize: const Size(48, 48),
          padding: const EdgeInsets.symmetric(vertical: 14, horizontal: 20),
          textStyle: text.labelLarge,
          side: BorderSide(color: p.inkMuted.withValues(alpha: 0.5)),
          shape: RoundedRectangleBorder(borderRadius: radius),
        ),
      ),
      textButtonTheme: TextButtonThemeData(
        style: TextButton.styleFrom(
          foregroundColor: p.pine,
          minimumSize: const Size(48, 48),
          textStyle: text.labelLarge,
          shape: RoundedRectangleBorder(borderRadius: radius),
        ),
      ),
      iconButtonTheme: IconButtonThemeData(
        style: IconButton.styleFrom(
          minimumSize: const Size(48, 48),
          foregroundColor: p.ink,
        ),
      ),
      floatingActionButtonTheme: FloatingActionButtonThemeData(
        backgroundColor: p.pine,
        foregroundColor: p.onPine,
        elevation: 0,
        focusElevation: 0,
        hoverElevation: 0,
        highlightElevation: 0,
        extendedTextStyle: text.labelLarge,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
      ),
      segmentedButtonTheme: SegmentedButtonThemeData(
        style: SegmentedButton.styleFrom(
          backgroundColor: p.raised,
          foregroundColor: p.ink,
          selectedBackgroundColor: p.pine,
          selectedForegroundColor: p.onPine,
          side: hairline,
          textStyle: text.labelMedium,
          shape: RoundedRectangleBorder(borderRadius: radius),
        ),
      ),
      chipTheme: ChipThemeData(
        backgroundColor: p.raised,
        selectedColor: p.pine,
        side: hairline,
        labelStyle: text.labelMedium?.copyWith(color: p.ink),
        secondaryLabelStyle: text.labelMedium?.copyWith(color: p.onPine),
        checkmarkColor: p.onPine,
        showCheckmark: false,
        padding: const EdgeInsets.symmetric(horizontal: 4),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: p.raised,
        isDense: false,
        contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 14),
        labelStyle: text.bodyMedium?.copyWith(color: p.inkMuted),
        floatingLabelStyle: text.bodySmall?.copyWith(color: p.pine, fontWeight: FontWeight.w600),
        hintStyle: text.bodyMedium?.copyWith(color: p.inkMuted.withValues(alpha: 0.7)),
        helperStyle: text.bodySmall,
        errorStyle: text.bodySmall?.copyWith(color: p.brick),
        border: OutlineInputBorder(borderRadius: radius, borderSide: hairline),
        enabledBorder: OutlineInputBorder(
          borderRadius: radius,
          borderSide: BorderSide(color: p.inkMuted.withValues(alpha: 0.45)),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: radius,
          borderSide: BorderSide(color: p.pine, width: 1.8),
        ),
        errorBorder: OutlineInputBorder(borderRadius: radius, borderSide: BorderSide(color: p.brick)),
        focusedErrorBorder: OutlineInputBorder(
          borderRadius: radius,
          borderSide: BorderSide(color: p.brick, width: 1.8),
        ),
      ),
      dialogTheme: DialogThemeData(
        backgroundColor: p.raised,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        titleTextStyle: text.titleLarge,
        contentTextStyle: text.bodyMedium,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16), side: hairline),
      ),
      bottomSheetTheme: BottomSheetThemeData(
        backgroundColor: p.raised,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        showDragHandle: true,
        dragHandleColor: p.hairline,
        modalBackgroundColor: p.raised,
        clipBehavior: Clip.antiAlias,
        shape: const RoundedRectangleBorder(
          borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
        ),
      ),
      snackBarTheme: SnackBarThemeData(
        behavior: SnackBarBehavior.floating,
        backgroundColor: p.ink,
        contentTextStyle: text.bodyMedium?.copyWith(color: p.paper),
        actionTextColor: p.turmeric,
        elevation: 0,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
      ),
      tabBarTheme: TabBarThemeData(
        labelColor: p.ink,
        unselectedLabelColor: p.inkMuted,
        labelStyle: text.labelLarge,
        unselectedLabelStyle: text.labelLarge?.copyWith(fontWeight: FontWeight.w500),
        indicatorColor: p.turmeric,
        indicatorSize: TabBarIndicatorSize.label,
        dividerColor: p.hairline,
        overlayColor: WidgetStatePropertyAll(p.pine.withValues(alpha: 0.05)),
      ),
      navigationBarTheme: NavigationBarThemeData(
        backgroundColor: p.paper,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        height: 68,
        indicatorColor: Colors.transparent,
        labelBehavior: NavigationDestinationLabelBehavior.alwaysShow,
        iconTheme: WidgetStateProperty.resolveWith(
          (states) => IconThemeData(
            size: 24,
            color: states.contains(WidgetState.selected) ? p.ink : p.inkMuted,
          ),
        ),
        labelTextStyle: WidgetStateProperty.resolveWith(
          (states) => text.labelSmall?.copyWith(
            color: states.contains(WidgetState.selected) ? p.ink : p.inkMuted,
            fontWeight: states.contains(WidgetState.selected) ? FontWeight.w700 : FontWeight.w500,
          ),
        ),
      ),
      navigationRailTheme: NavigationRailThemeData(
        backgroundColor: p.paper,
        indicatorColor: p.pineSoft,
        selectedIconTheme: IconThemeData(color: p.pine),
        unselectedIconTheme: IconThemeData(color: p.inkMuted),
        selectedLabelTextStyle: text.labelMedium?.copyWith(color: p.ink),
        unselectedLabelTextStyle: text.labelMedium?.copyWith(color: p.inkMuted),
      ),
      drawerTheme: DrawerThemeData(
        backgroundColor: p.paper,
        surfaceTintColor: Colors.transparent,
        shape: const RoundedRectangleBorder(),
      ),
      progressIndicatorTheme: ProgressIndicatorThemeData(
        color: p.pine,
        linearTrackColor: p.hairline,
        circularTrackColor: Colors.transparent,
        strokeWidth: 2.5,
      ),
      switchTheme: SwitchThemeData(
        thumbColor: WidgetStateProperty.resolveWith(
          (s) => s.contains(WidgetState.selected) ? p.onPine : p.inkMuted,
        ),
        trackColor: WidgetStateProperty.resolveWith(
          (s) => s.contains(WidgetState.selected) ? p.pine : p.sunken,
        ),
        trackOutlineColor: WidgetStateProperty.resolveWith(
          (s) => s.contains(WidgetState.selected) ? p.pine : p.inkMuted.withValues(alpha: 0.5),
        ),
      ),
      checkboxTheme: CheckboxThemeData(
        fillColor: WidgetStateProperty.resolveWith(
          (s) => s.contains(WidgetState.selected) ? p.pine : Colors.transparent,
        ),
        checkColor: WidgetStatePropertyAll(p.onPine),
        side: BorderSide(color: p.inkMuted, width: 1.5),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(4)),
      ),
      popupMenuTheme: PopupMenuThemeData(
        color: p.raised,
        surfaceTintColor: Colors.transparent,
        elevation: 4,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12), side: hairline),
      ),
      tooltipTheme: TooltipThemeData(
        decoration: BoxDecoration(color: p.ink, borderRadius: BorderRadius.circular(6)),
        textStyle: text.labelSmall?.copyWith(color: p.paper),
        waitDuration: const Duration(milliseconds: 500),
      ),
      scrollbarTheme: ScrollbarThemeData(
        thumbColor: WidgetStatePropertyAll(p.inkMuted.withValues(alpha: isDark ? 0.5 : 0.35)),
        radius: const Radius.circular(4),
        thickness: const WidgetStatePropertyAll(6),
      ),
      extensions: [p, SemanticColors.from(p)],
    );
  }

  /// Fraunces for headings and big numerals, Hanken Grotesk for everything functional.
  /// Tabular figures everywhere a value is compared (vitals, doses, lab numbers) so digits
  /// never jitter or get misread. Sizes follow the OS text scale and are never clamped.
  static TextTheme _textTheme(Palette p) {
    const tabular = [FontFeature.tabularFigures()];
    final body = GoogleFonts.hankenGroteskTextTheme();
    TextStyle serif(double size, {FontWeight w = FontWeight.w500, double h = 1.15, double ls = -0.3}) =>
        GoogleFonts.fraunces(
          fontSize: size,
          fontWeight: w,
          height: h,
          letterSpacing: ls,
          color: p.ink,
          fontFeatures: tabular,
        );
    TextStyle sans(double size, {FontWeight w = FontWeight.w400, double h = 1.45, double ls = 0, Color? c}) =>
        GoogleFonts.hankenGrotesk(
          fontSize: size,
          fontWeight: w,
          height: h,
          letterSpacing: ls,
          color: c ?? p.ink,
          fontFeatures: tabular,
        );

    return body.copyWith(
      displayLarge: serif(48, h: 1.05, ls: -1),
      displayMedium: serif(40, h: 1.08, ls: -0.8),
      displaySmall: serif(32, h: 1.1, ls: -0.6),
      headlineLarge: serif(30, h: 1.15),
      headlineMedium: serif(26, h: 1.18),
      headlineSmall: serif(22, h: 1.22, ls: -0.2),
      titleLarge: serif(20, w: FontWeight.w600, h: 1.25, ls: -0.1),
      titleMedium: sans(16, w: FontWeight.w700, h: 1.3),
      titleSmall: sans(14.5, w: FontWeight.w700, h: 1.3),
      bodyLarge: sans(16, h: 1.5),
      bodyMedium: sans(14.5, h: 1.5),
      bodySmall: sans(12.5, h: 1.4, c: p.inkMuted),
      labelLarge: sans(14.5, w: FontWeight.w700, h: 1.2, ls: 0.1),
      labelMedium: sans(13, w: FontWeight.w600, h: 1.2, ls: 0.1),
      labelSmall: sans(11.5, w: FontWeight.w600, h: 1.2, ls: 0.3),
    );
  }
}

/// Raw colour tokens. Read with `Palette.of(context)` when a widget needs a colour the Material
/// `ColorScheme` has no slot for (paper tones, turmeric, hairline).
class Palette extends ThemeExtension<Palette> {
  final Brightness brightness;
  final Color paper; // page background
  final Color raised; // cards, sheets, inputs
  final Color sunken; // wells, skeletons, disabled
  final Color ink;
  final Color inkMuted;
  final Color hairline;
  final Color pine;
  final Color pineDeep;
  final Color pineSoft;
  final Color onPine;
  final Color turmeric;
  final Color turmericSoft;
  final Color brick;
  final Color brickSoft;
  final Color moss;
  final Color mossSoft;
  final Color sky;
  final Color skySoft;

  const Palette({
    required this.brightness,
    required this.paper,
    required this.raised,
    required this.sunken,
    required this.ink,
    required this.inkMuted,
    required this.hairline,
    required this.pine,
    required this.pineDeep,
    required this.pineSoft,
    required this.onPine,
    required this.turmeric,
    required this.turmericSoft,
    required this.brick,
    required this.brickSoft,
    required this.moss,
    required this.mossSoft,
    required this.sky,
    required this.skySoft,
  });

  static const light = Palette(
    brightness: Brightness.light,
    paper: Color(0xFFF5F1E8),
    raised: Color(0xFFFBF9F4),
    sunken: Color(0xFFECE6D9),
    ink: Color(0xFF17231F),
    inkMuted: Color(0xFF5B6862),
    hairline: Color(0xFFDDD6C6),
    pine: Color(0xFF1D5B4F),
    pineDeep: Color(0xFF123F37),
    pineSoft: Color(0xFFDCE8E1),
    onPine: Color(0xFFF9F6EE),
    turmeric: Color(0xFFC98A0B),
    turmericSoft: Color(0xFFF6E7BE),
    brick: Color(0xFFA8432F),
    brickSoft: Color(0xFFF3DAD2),
    moss: Color(0xFF3F7D4E),
    mossSoft: Color(0xFFDCEADB),
    sky: Color(0xFF2F5D8A),
    skySoft: Color(0xFFDAE6F1),
  );

  static const dark = Palette(
    brightness: Brightness.dark,
    paper: Color(0xFF111915),
    raised: Color(0xFF18221D),
    sunken: Color(0xFF0C120F),
    ink: Color(0xFFECE8DC),
    inkMuted: Color(0xFF9FAAA3),
    hairline: Color(0xFF2B3833),
    pine: Color(0xFF86C9B4),
    pineDeep: Color(0xFFBFE6D9),
    pineSoft: Color(0xFF1E3A32),
    onPine: Color(0xFF0C1A15),
    turmeric: Color(0xFFE3B04B),
    turmericSoft: Color(0xFF3A2F12),
    brick: Color(0xFFE59A87),
    brickSoft: Color(0xFF3F211A),
    moss: Color(0xFF93CBA0),
    mossSoft: Color(0xFF1E3524),
    sky: Color(0xFF8DB7E0),
    skySoft: Color(0xFF1B2D40),
  );

  static Palette of(BuildContext context) =>
      Theme.of(context).extension<Palette>() ?? (Theme.of(context).brightness == Brightness.dark ? dark : light);

  @override
  Palette copyWith() => this;

  @override
  Palette lerp(ThemeExtension<Palette>? other, double t) {
    if (other is! Palette) return this;
    Color l(Color a, Color b) => Color.lerp(a, b, t)!;
    return Palette(
      brightness: t < 0.5 ? brightness : other.brightness,
      paper: l(paper, other.paper),
      raised: l(raised, other.raised),
      sunken: l(sunken, other.sunken),
      ink: l(ink, other.ink),
      inkMuted: l(inkMuted, other.inkMuted),
      hairline: l(hairline, other.hairline),
      pine: l(pine, other.pine),
      pineDeep: l(pineDeep, other.pineDeep),
      pineSoft: l(pineSoft, other.pineSoft),
      onPine: l(onPine, other.onPine),
      turmeric: l(turmeric, other.turmeric),
      turmericSoft: l(turmericSoft, other.turmericSoft),
      brick: l(brick, other.brick),
      brickSoft: l(brickSoft, other.brickSoft),
      moss: l(moss, other.moss),
      mossSoft: l(mossSoft, other.mossSoft),
      sky: l(sky, other.sky),
      skySoft: l(skySoft, other.skySoft),
    );
  }
}

/// Material has no "warning" slot; this supplies one that is correct in light and dark.
class SemanticColors extends ThemeExtension<SemanticColors> {
  final Color warningContainer;
  final Color onWarningContainer;

  const SemanticColors({required this.warningContainer, required this.onWarningContainer});

  factory SemanticColors.from(Palette p) => SemanticColors(
        warningContainer: p.turmericSoft,
        onWarningContainer: p.brightness == Brightness.dark ? p.turmeric : const Color(0xFF6B4A00),
      );

  @override
  SemanticColors copyWith({Color? warningContainer, Color? onWarningContainer}) {
    return SemanticColors(
      warningContainer: warningContainer ?? this.warningContainer,
      onWarningContainer: onWarningContainer ?? this.onWarningContainer,
    );
  }

  @override
  SemanticColors lerp(ThemeExtension<SemanticColors>? other, double t) {
    if (other is! SemanticColors) return this;
    return SemanticColors(
      warningContainer: Color.lerp(warningContainer, other.warningContainer, t)!,
      onWarningContainer: Color.lerp(onWarningContainer, other.onWarningContainer, t)!,
    );
  }
}

/// Motion tokens. Everything animated in the app reads from here, and every entrance animation
/// checks [reduceMotion] so people who ask the OS for less motion get none.
class Motion {
  Motion._();
  static const fast = Duration(milliseconds: 140);
  static const base = Duration(milliseconds: 240);
  static const slow = Duration(milliseconds: 520);
  static const curve = Curves.easeOutCubic;

  static bool reduce(BuildContext context) => MediaQuery.maybeDisableAnimationsOf(context) ?? false;
}
