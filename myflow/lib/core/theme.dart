import 'package:flutter/material.dart';

/// Bảng màu thương hiệu MyFlow.
class Brand {
  static const blue = Color(0xFF3298FF); // Primary – Bright Blue
  static const yellow = Color(0xFFFFD95A); // Secondary – Sunshine Yellow
  static const mint = Color(0xFF65D6B3); // Accent – Mint Green
  static const ice = Color(0xFFF5F8FF); // Background – Ice Blue
  static const navy = Color(0xFF243247); // Text – Deep Navy
  static const slate = Color(0xFF8B98AA); // Subtext – Slate Gray
}

/// Màu mang nghĩa: mỗi màu chỉ dùng cho một loại thông tin (xem mục 13 hồ sơ).
/// Các màu dùng làm chữ hoặc icon đều đủ tương phản trên nền sáng; nền nhạt lấy bằng `withValues(alpha:)`.
class FlowColors {
  static const ink = Brand.navy;
  static const paper = Brand.ice;
  static const klass = Brand.blue; // buổi học
  static const shift = Color(0xFF1FA3B5); // ca làm
  static const deadline =
      Color(0xFFE59A0B); // hạn nộp, lịch thi (vàng đậm hơn để đọc được)
  static const group = Color(0xFF2DB58F); // nhóm, câu trả lời "được"
  static const suggest = Color(0xFF7B6BE0); // gợi ý của app
  static const alert = Color(0xFFE05555); // quá tải, xung đột
}

const _display = 'Manrope';
const _body = 'NunitoSans';

ThemeData buildTheme(Brightness brightness) {
  final dark = brightness == Brightness.dark;
  final bg = dark ? const Color(0xFF0F1B2D) : Brand.ice;
  final surface = dark ? const Color(0xFF172840) : Colors.white;
  final surfaceHigh = dark ? const Color(0xFF1F3350) : const Color(0xFFEAF2FF);
  final text = dark ? const Color(0xFFE8EEF8) : Brand.navy;
  final sub = dark ? const Color(0xFF9FB0C7) : Brand.slate;
  final line = dark ? const Color(0xFF263B59) : const Color(0xFFE3EAF6);
  final primary = dark ? const Color(0xFF5AAEFF) : Brand.blue;

  final scheme =
      ColorScheme.fromSeed(seedColor: Brand.blue, brightness: brightness)
          .copyWith(
    primary: primary,
    onPrimary: dark ? const Color(0xFF06213D) : Colors.white,
    primaryContainer: surfaceHigh,
    onPrimaryContainer:
        dark ? const Color(0xFFBFDDFF) : const Color(0xFF14518F),
    secondary: Brand.yellow,
    onSecondary: Brand.navy,
    secondaryContainer:
        dark ? const Color(0xFF3A3217) : const Color(0xFFFFF3CC),
    onSecondaryContainer:
        dark ? const Color(0xFFFFE9A6) : const Color(0xFF6B5200),
    tertiary: Brand.mint,
    onTertiary: Brand.navy,
    tertiaryContainer: dark ? const Color(0xFF163A33) : const Color(0xFFDDF6EE),
    onTertiaryContainer:
        dark ? const Color(0xFFB4EBD9) : const Color(0xFF0F5A45),
    surface: surface,
    onSurface: text,
    onSurfaceVariant: sub,
    surfaceContainerLowest: bg,
    surfaceContainerLow: surface,
    surfaceContainer: surface,
    surfaceContainerHigh: surfaceHigh,
    surfaceContainerHighest: surfaceHigh,
    outline: sub,
    outlineVariant: line,
    error: FlowColors.alert,
  );

  final base = ThemeData(
      useMaterial3: true, colorScheme: scheme, brightness: brightness);
  final t = base.textTheme
      .apply(fontFamily: _body, bodyColor: text, displayColor: text);
  TextStyle d(TextStyle? s, FontWeight w) => (s ?? const TextStyle())
      .copyWith(fontFamily: _display, fontWeight: w, color: text);
  final textTheme = t.copyWith(
    displayLarge: d(t.displayLarge, FontWeight.w800),
    displayMedium: d(t.displayMedium, FontWeight.w800),
    displaySmall: d(t.displaySmall, FontWeight.w800),
    headlineLarge: d(t.headlineLarge, FontWeight.w800),
    headlineMedium: d(t.headlineMedium, FontWeight.w800),
    headlineSmall: d(t.headlineSmall, FontWeight.w800),
    titleLarge: d(t.titleLarge, FontWeight.w700),
    titleMedium: d(t.titleMedium, FontWeight.w700),
    titleSmall: d(t.titleSmall, FontWeight.w600),
    labelLarge: d(t.labelLarge, FontWeight.w600),
    labelMedium: d(t.labelMedium, FontWeight.w600),
    labelSmall: d(t.labelSmall, FontWeight.w600),
    bodyMedium: t.bodyMedium?.copyWith(fontWeight: FontWeight.w400),
    bodySmall: t.bodySmall?.copyWith(color: sub),
  );

  const pill = StadiumBorder();
  final cardShape = RoundedRectangleBorder(
    borderRadius: BorderRadius.circular(20),
    side: BorderSide(color: line),
  );

  return base.copyWith(
    scaffoldBackgroundColor: bg,
    textTheme: textTheme,
    primaryTextTheme: textTheme,
    dividerTheme: DividerThemeData(color: line, space: 1),
    appBarTheme: AppBarTheme(
      backgroundColor: bg,
      surfaceTintColor: Colors.transparent,
      scrolledUnderElevation: 0,
      elevation: 0,
      centerTitle: false,
      iconTheme: IconThemeData(color: text),
      titleTextStyle: textTheme.titleLarge
          ?.copyWith(fontSize: 22, fontWeight: FontWeight.w800),
    ),
    cardTheme: CardThemeData(
      color: surface,
      surfaceTintColor: Colors.transparent,
      elevation: 0,
      margin: const EdgeInsets.symmetric(vertical: 4),
      shape: cardShape,
    ),
    listTileTheme: ListTileThemeData(
      iconColor: sub,
      titleTextStyle:
          textTheme.titleSmall?.copyWith(fontWeight: FontWeight.w700),
      subtitleTextStyle: textTheme.bodySmall,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
    ),
    navigationBarTheme: NavigationBarThemeData(
      backgroundColor: surface,
      surfaceTintColor: Colors.transparent,
      elevation: 8,
      shadowColor: Colors.black26,
      height: 72,
      indicatorColor: surfaceHigh,
      indicatorShape:
          RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
      iconTheme: WidgetStateProperty.resolveWith((s) => IconThemeData(
          color: s.contains(WidgetState.selected) ? primary : sub, size: 24)),
      labelTextStyle: WidgetStateProperty.resolveWith((s) =>
          textTheme.labelSmall!.copyWith(
              fontSize: 12,
              color: s.contains(WidgetState.selected) ? primary : sub,
              fontWeight: s.contains(WidgetState.selected)
                  ? FontWeight.w700
                  : FontWeight.w600)),
    ),
    floatingActionButtonTheme: FloatingActionButtonThemeData(
      backgroundColor: primary,
      foregroundColor: scheme.onPrimary,
      elevation: 3,
      extendedTextStyle: textTheme.labelLarge
          ?.copyWith(color: scheme.onPrimary, fontWeight: FontWeight.w700),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
    ),
    filledButtonTheme: FilledButtonThemeData(
      style: FilledButton.styleFrom(
        backgroundColor: primary,
        foregroundColor: scheme.onPrimary,
        minimumSize: const Size(64, 48),
        padding: const EdgeInsets.symmetric(horizontal: 24),
        shape: pill,
        textStyle: textTheme.labelLarge
            ?.copyWith(fontSize: 15, fontWeight: FontWeight.w700),
      ),
    ),
    elevatedButtonTheme: ElevatedButtonThemeData(
      style: ElevatedButton.styleFrom(
        backgroundColor: primary,
        foregroundColor: scheme.onPrimary,
        elevation: 0,
        minimumSize: const Size(64, 48),
        shape: pill,
        textStyle: textTheme.labelLarge
            ?.copyWith(fontSize: 15, fontWeight: FontWeight.w700),
      ),
    ),
    outlinedButtonTheme: OutlinedButtonThemeData(
      style: OutlinedButton.styleFrom(
        foregroundColor: primary,
        minimumSize: const Size(64, 48),
        padding: const EdgeInsets.symmetric(horizontal: 24),
        side: BorderSide(
            color: dark ? line : const Color(0xFFCFE3FB), width: 1.5),
        shape: pill,
        textStyle: textTheme.labelLarge
            ?.copyWith(fontSize: 15, fontWeight: FontWeight.w700),
      ),
    ),
    textButtonTheme: TextButtonThemeData(
      style: TextButton.styleFrom(
        foregroundColor: primary,
        shape: pill,
        textStyle: textTheme.labelLarge?.copyWith(fontWeight: FontWeight.w700),
      ),
    ),
    segmentedButtonTheme: SegmentedButtonThemeData(
      style: SegmentedButton.styleFrom(
        backgroundColor: surface,
        foregroundColor: sub,
        selectedBackgroundColor: surfaceHigh,
        selectedForegroundColor: primary,
        side: BorderSide(color: line),
        textStyle: textTheme.labelLarge,
      ),
    ),
    chipTheme: ChipThemeData(
      backgroundColor: surface,
      selectedColor: surfaceHigh,
      side: BorderSide(color: line),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
      labelStyle: textTheme.labelMedium,
    ),
    inputDecorationTheme: InputDecorationTheme(
      filled: true,
      fillColor: surface,
      contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
      border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(16),
          borderSide: BorderSide(color: line)),
      enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(16),
          borderSide: BorderSide(color: line)),
      focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(16),
          borderSide: BorderSide(color: primary, width: 2)),
      labelStyle: textTheme.bodyMedium?.copyWith(color: sub),
      hintStyle: textTheme.bodyMedium?.copyWith(color: sub),
    ),
    bottomSheetTheme: BottomSheetThemeData(
      backgroundColor: surface,
      surfaceTintColor: Colors.transparent,
      showDragHandle: true,
      shape: const RoundedRectangleBorder(
          borderRadius: BorderRadius.vertical(top: Radius.circular(28))),
    ),
    dialogTheme: DialogThemeData(
      backgroundColor: surface,
      surfaceTintColor: Colors.transparent,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
    ),
    snackBarTheme: SnackBarThemeData(
      behavior: SnackBarBehavior.floating,
      backgroundColor: dark ? const Color(0xFF2A4163) : Brand.navy,
      contentTextStyle: textTheme.bodyMedium?.copyWith(color: Colors.white),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
    ),
    switchTheme: SwitchThemeData(
      thumbColor: WidgetStateProperty.resolveWith(
          (s) => s.contains(WidgetState.selected) ? Colors.white : sub),
      trackColor: WidgetStateProperty.resolveWith(
          (s) => s.contains(WidgetState.selected) ? Brand.mint : surfaceHigh),
      trackOutlineColor: const WidgetStatePropertyAll(Colors.transparent),
    ),
    progressIndicatorTheme: ProgressIndicatorThemeData(
      color: primary,
      linearTrackColor: surfaceHigh,
      linearMinHeight: 8,
      borderRadius: const BorderRadius.all(Radius.circular(4)),
    ),
    drawerTheme: DrawerThemeData(
      backgroundColor: surface,
      surfaceTintColor: Colors.transparent,
      shape: const RoundedRectangleBorder(
          borderRadius: BorderRadius.horizontal(right: Radius.circular(28))),
    ),
  );
}
