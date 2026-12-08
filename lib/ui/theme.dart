import 'package:material_ui/material_ui.dart';

/// Soft accents a theater can pick. Every one is light enough for ink text.
const accents = [
  (name: 'Butter', color: Color(0xFFFFD98A)),
  (name: 'Rose', color: Color(0xFFF9BFC8)),
  (name: 'Mint', color: Color(0xFFA9E3C6)),
  (name: 'Sky', color: Color(0xFFAFD4FA)),
  (name: 'Lilac', color: Color(0xFFD3C5F8)),
];

const ink = Color(0xFF23263A);

class Hues extends ThemeExtension<Hues> {
  const Hues({
    required this.bg,
    required this.surface,
    required this.raised,
    required this.text,
    required this.soft,
    required this.accent,
    required this.button,
    required this.onButton,
    required this.bad,
  });
  final Color bg, surface, raised, text, soft, accent, button, onButton, bad;

  @override
  Hues copyWith() => this;
  @override
  Hues lerp(Hues? o, double t) => o == null || t < .5 ? this : o;
}

extension HuesOf on BuildContext {
  Hues get hues => Theme.of(this).extension<Hues>()!;
  TextTheme get type => Theme.of(this).textTheme;
}

ThemeData buildTheme({required bool dim, required int accent}) {
  final a = accents[accent.clamp(0, accents.length - 1)].color;
  // Dimmed is for a dark hall: no white areas to light up the row.
  final h = dim
      ? Hues(
          bg: const Color(0xFF20222F),
          surface: const Color(0xFF2A2D3D),
          raised: const Color(0xFF3A3E52),
          text: const Color(0xFFF0EFF6),
          soft: const Color(0xFFB7B8CA),
          accent: a,
          button: a,
          onButton: ink,
          bad: const Color(0xFFFFB4B0),
        )
      : Hues(
          bg: const Color(0xFFF1F2F8),
          surface: Colors.white,
          raised: const Color(0xFFE3E5F0),
          text: ink,
          soft: const Color(0xFF585C75),
          accent: a,
          button: ink,
          onButton: Colors.white,
          bad: const Color(0xFFAE2F37),
        );

  TextStyle head(double size) => TextStyle(
    fontFamily: 'Baloo2',
    fontSize: size,
    height: 1.15,
    letterSpacing: 0,
    fontWeight: FontWeight.w600,
    fontVariations: const [FontVariation('wght', 600)],
    color: h.text,
  );
  TextStyle body(double size, [double w = 450, Color? c]) => TextStyle(
    fontFamily: 'Figtree',
    fontSize: size,
    height: 1.4,
    letterSpacing: 0,
    fontWeight: w >= 600 ? FontWeight.w600 : FontWeight.w400,
    fontVariations: [FontVariation('wght', w)],
    color: c ?? h.text,
  );

  final button = ButtonStyle(
    minimumSize: const WidgetStatePropertyAll(Size(64, 56)),
    padding: const WidgetStatePropertyAll(EdgeInsets.symmetric(horizontal: 24, vertical: 12)),
    textStyle: WidgetStatePropertyAll(body(17, 600)),
    shape: const WidgetStatePropertyAll(StadiumBorder()),
    elevation: const WidgetStatePropertyAll(0),
  );

  return ThemeData(
    useMaterial3: true,
    brightness: dim ? Brightness.dark : Brightness.light,
    scaffoldBackgroundColor: h.bg,
    fontFamily: 'Figtree',
    extensions: [h],
    colorScheme: ColorScheme(
      brightness: dim ? Brightness.dark : Brightness.light,
      primary: h.button,
      onPrimary: h.onButton,
      secondary: h.accent,
      onSecondary: ink,
      secondaryContainer: h.accent,
      onSecondaryContainer: ink,
      error: h.bad,
      onError: dim ? ink : Colors.white,
      surface: h.bg,
      onSurface: h.text,
      onSurfaceVariant: h.soft,
      surfaceContainerHighest: h.raised,
      outline: h.soft,
      outlineVariant: h.raised,
    ),
    textTheme: TextTheme(
      displaySmall: head(38),
      headlineMedium: head(29),
      titleLarge: head(23),
      titleMedium: body(17, 600),
      bodyLarge: body(17),
      bodyMedium: body(15, 450, h.soft),
      labelLarge: body(15, 600),
    ),
    appBarTheme: AppBarThemeData(
      backgroundColor: h.bg,
      foregroundColor: h.text,
      surfaceTintColor: Colors.transparent,
      elevation: 0,
      scrolledUnderElevation: 0,
      titleTextStyle: head(23),
    ),
    filledButtonTheme: FilledButtonThemeData(style: button),
    outlinedButtonTheme: OutlinedButtonThemeData(
      style: button.copyWith(
        foregroundColor: WidgetStatePropertyAll(h.text),
        side: WidgetStatePropertyAll(BorderSide(color: h.soft, width: 1.2)),
      ),
    ),
    textButtonTheme: TextButtonThemeData(
      style: button.copyWith(
        minimumSize: const WidgetStatePropertyAll(Size(48, 48)),
        padding: const WidgetStatePropertyAll(EdgeInsets.symmetric(horizontal: 14)),
        foregroundColor: WidgetStatePropertyAll(h.text),
        textStyle: WidgetStatePropertyAll(body(16, 600)),
      ),
    ),
    inputDecorationTheme: InputDecorationThemeData(
      filled: true,
      fillColor: h.surface,
      labelStyle: body(16, 450, h.soft),
      hintStyle: body(16, 450, h.soft),
      helperStyle: body(14, 450, h.soft),
      helperMaxLines: 3,
      errorMaxLines: 3,
      contentPadding: const EdgeInsets.symmetric(horizontal: 18, vertical: 16),
      border: OutlineInputBorder(
        borderRadius: BorderRadius.circular(16),
        borderSide: BorderSide(color: h.raised),
      ),
      enabledBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(16),
        borderSide: BorderSide(color: h.raised),
      ),
      focusedBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(16),
        borderSide: BorderSide(color: h.text, width: 2),
      ),
    ),
    bottomSheetTheme: BottomSheetThemeData(
      backgroundColor: h.bg,
      surfaceTintColor: Colors.transparent,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
      ),
    ),
    dialogTheme: DialogThemeData(
      backgroundColor: h.bg,
      titleTextStyle: head(23),
      contentTextStyle: body(16),
    ),
    snackBarTheme: SnackBarThemeData(
      behavior: SnackBarBehavior.floating,
      backgroundColor: h.text,
      contentTextStyle: body(16, 500, h.bg),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
    ),
    navigationBarTheme: NavigationBarThemeData(
      backgroundColor: h.surface,
      indicatorColor: h.accent,
      elevation: 0,
      iconTheme: WidgetStateProperty.resolveWith(
        (s) => IconThemeData(color: s.contains(WidgetState.selected) ? ink : h.soft),
      ),
      labelTextStyle: WidgetStatePropertyAll(body(13, 600)),
    ),
  );
}
