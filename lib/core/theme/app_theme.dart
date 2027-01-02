import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

abstract final class AppColors {
  static const teal = Color(0xFF4F46E5), paleBlue = Color(0xFFC1B6FF);
  static const navy = Color(0xFF110F29), deepTeal = Color(0xFF332771);
  static const gray = Color(0xFF52647C), softGray = Color(0xFFAAAAAA);
  static const ink = Color(0xFF14213A), canvas = Color(0xFFF6F8FC);
  static const surface = Colors.white, surfaceTint = Color(0xFFEEF2FF);
  static const border = Color(0xFFE2E8F0), green = Color(0xFF087655);
  static const amber = Color(0xFF9A5718), red = Color(0xFFB4233B);
}
abstract final class AppSpace {
  static const xxs = 4.0, xs = 8.0, sm = 12.0, md = 16.0, lg = 24.0, xl = 32.0;
}
abstract final class AppRadius {
  static const control = 12.0, card = 16.0, hero = 28.0;
}
abstract final class AppMotion {
  static const quick = Duration(milliseconds: 180), standard = Duration(milliseconds: 260);
}
abstract final class AppShadows {
  static const card = [BoxShadow(color: Color(0x100D3447), blurRadius: 18, offset: Offset(0, 6))];
}

class AppPalette extends ThemeExtension<AppPalette> {
  const AppPalette({required this.canvas, required this.surface, required this.subtle,
    required this.border, required this.ink, required this.muted, required this.accent,
    required this.positive, required this.warning, required this.danger});
  final Color canvas, surface, subtle, border, ink, muted, accent, positive, warning, danger;
  static const light = AppPalette(canvas: AppColors.canvas, surface: AppColors.surface,
    subtle: AppColors.surfaceTint, border: AppColors.border, ink: AppColors.ink,
    muted: AppColors.gray, accent: AppColors.teal, positive: AppColors.green,
    warning: AppColors.amber, danger: AppColors.red);
  static const dark = AppPalette(canvas: Color(0xFF0B1120), surface: Color(0xFF151F32),
    subtle: Color(0xFF21304B), border: Color(0xFF293548), ink: Color(0xFFF8FAFC),
    muted: Color(0xFF94A3B8), accent: Color(0xFFA5B4FC), positive: Color(0xFF81F0C4),
    warning: Color(0xFFFFC984), danger: Color(0xFFFF8296));
  static AppPalette of(BuildContext context) => Theme.of(context).extension<AppPalette>()!;
  @override AppPalette copyWith({Color? canvas, Color? surface, Color? subtle, Color? border,
      Color? ink, Color? muted, Color? accent, Color? positive, Color? warning, Color? danger}) =>
    AppPalette(canvas: canvas ?? this.canvas, surface: surface ?? this.surface,
      subtle: subtle ?? this.subtle, border: border ?? this.border, ink: ink ?? this.ink,
      muted: muted ?? this.muted, accent: accent ?? this.accent,
      positive: positive ?? this.positive, warning: warning ?? this.warning,
      danger: danger ?? this.danger);
  @override AppPalette lerp(ThemeExtension<AppPalette>? other, double t) {
    if (other is! AppPalette) return this;
    return AppPalette(canvas: Color.lerp(canvas, other.canvas, t)!,
      surface: Color.lerp(surface, other.surface, t)!,
      subtle: Color.lerp(subtle, other.subtle, t)!,
      border: Color.lerp(border, other.border, t)!,
      ink: Color.lerp(ink, other.ink, t)!,
      muted: Color.lerp(muted, other.muted, t)!,
      accent: Color.lerp(accent, other.accent, t)!,
      positive: Color.lerp(positive, other.positive, t)!,
      warning: Color.lerp(warning, other.warning, t)!,
      danger: Color.lerp(danger, other.danger, t)!);
  }
}
class AppThemeController extends ValueNotifier<ThemeMode> {
  AppThemeController() : super(ThemeMode.dark);
  Future<void> load() async {
    final saved = (await SharedPreferences.getInstance()).getString('theme_mode');
    value = ThemeMode.values.where((mode) => mode.name == saved).firstOrNull ?? ThemeMode.dark;
  }
  Future<void> setMode(ThemeMode mode) async {
    value = mode;
    await (await SharedPreferences.getInstance()).setString('theme_mode', mode.name);
  }
}
final appThemeController = AppThemeController();

ThemeData buildTheme([Brightness brightness = Brightness.light]) {
  final dark = brightness == Brightness.dark;
  final p = dark ? AppPalette.dark : AppPalette.light;
  final scheme = ColorScheme.fromSeed(seedColor: AppColors.teal, brightness: brightness)
    .copyWith(primary: p.accent, onPrimary: dark ? AppColors.navy : Colors.white,
      secondary: p.positive, onSecondary: dark ? AppColors.navy : Colors.white,
      surface: p.surface, onSurface: p.ink, error: p.danger,
      onError: dark ? AppColors.navy : Colors.white, outline: p.border);
  final type = (dark ? Typography.material2021().white : Typography.material2021().black).copyWith(
    headlineLarge: TextStyle(fontSize: 32, height: 1.1, fontWeight: FontWeight.w700, color: p.ink),
    headlineMedium: TextStyle(fontSize: 25, height: 1.15, fontWeight: FontWeight.w700, color: p.ink),
    titleLarge: TextStyle(fontSize: 22, height: 1.2, fontWeight: FontWeight.w700, color: p.ink),
    titleMedium: TextStyle(fontSize: 17, height: 1.25, fontWeight: FontWeight.w600, color: p.ink),
    bodyLarge: TextStyle(fontSize: 16, height: 1.4, color: p.ink),
    bodyMedium: TextStyle(fontSize: 14, height: 1.4, color: p.ink),
    bodySmall: TextStyle(fontSize: 13, height: 1.35, color: p.muted),
    labelLarge: const TextStyle(fontSize: 15, fontWeight: FontWeight.w600));
  return ThemeData(useMaterial3: true, brightness: brightness, fontFamily: 'Roboto',
    colorScheme: scheme, extensions: [p], textTheme: type, scaffoldBackgroundColor: p.canvas,
    appBarTheme: AppBarTheme(backgroundColor: p.canvas, foregroundColor: p.ink,
      elevation: 0, centerTitle: false, surfaceTintColor: Colors.transparent,
      titleTextStyle: TextStyle(fontSize: 22, fontWeight: FontWeight.w700, color: p.ink)),
    cardTheme: CardThemeData(color: p.surface, surfaceTintColor: Colors.transparent,
      elevation: 0, margin: const EdgeInsets.symmetric(vertical: 4),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(AppRadius.card),
        side: BorderSide(color: p.border))),
    navigationBarTheme: NavigationBarThemeData(backgroundColor: p.surface,
      surfaceTintColor: Colors.transparent, indicatorColor: p.subtle, height: 72,
      labelTextStyle: WidgetStateProperty.resolveWith((states) => TextStyle(fontSize: 11,
        fontWeight: states.contains(WidgetState.selected) ? FontWeight.w700 : FontWeight.w600,
        color: states.contains(WidgetState.selected) ? p.accent : p.muted))),
    inputDecorationTheme: InputDecorationTheme(filled: true, fillColor: p.surface,
      contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 15),
      labelStyle: TextStyle(color: p.muted), hintStyle: TextStyle(color: p.muted),
      border: OutlineInputBorder(borderRadius: BorderRadius.circular(AppRadius.control),
        borderSide: BorderSide(color: p.border)),
      enabledBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(AppRadius.control),
        borderSide: BorderSide(color: p.border)),
      focusedBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(AppRadius.control),
        borderSide: BorderSide(color: p.accent, width: 2))),
    dividerColor: p.border,
    listTileTheme: ListTileThemeData(iconColor:p.accent,contentPadding:const EdgeInsets.symmetric(horizontal:16,vertical:3),titleTextStyle:type.titleMedium,subtitleTextStyle:type.bodySmall),
    tabBarTheme: TabBarThemeData(labelColor:p.accent,unselectedLabelColor:p.muted,indicatorColor:p.accent,dividerColor:p.border),
    bottomSheetTheme: BottomSheetThemeData(backgroundColor:p.surface,dragHandleColor:p.muted),
    filledButtonTheme: FilledButtonThemeData(style: FilledButton.styleFrom(
      backgroundColor:const Color(0xFF4F46E5),foregroundColor:Colors.white,
      minimumSize: const Size(48, 48), shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(AppRadius.control)),
      padding: const EdgeInsets.symmetric(horizontal: 22, vertical: 13),
      textStyle: const TextStyle(fontWeight: FontWeight.w700))),
    outlinedButtonTheme: OutlinedButtonThemeData(style: OutlinedButton.styleFrom(
      minimumSize: const Size(48, 48), shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(AppRadius.control)),
      padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 12))),
    floatingActionButtonTheme: FloatingActionButtonThemeData(
      backgroundColor: p.accent, foregroundColor: scheme.onPrimary),
    chipTheme: ChipThemeData(shape: const StadiumBorder(), side: BorderSide(color: p.border),
      selectedColor: p.subtle, backgroundColor: p.surface,
      labelStyle: TextStyle(fontWeight: FontWeight.w700, color: p.ink)),
    snackBarTheme: const SnackBarThemeData(behavior: SnackBarBehavior.floating));
}
