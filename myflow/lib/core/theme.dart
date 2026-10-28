import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';

/// Màu mang nghĩa: mỗi màu chỉ dùng cho một loại thông tin (xem mục 13 hồ sơ).
/// Giá trị nhạt (sáng); bản đầy đủ theo sáng/tối nằm trong [FlowPalette].
class FlowColors {
  static const ink = Color(0xFF1C2430);
  static const paper = Color(0xFFF4F6FA);
  static const klass = Color(0xFF2F6FEB); // buổi học
  static const shift = Color(0xFF1F8A99); // ca làm
  static const deadline = Color(0xFFE8871E); // hạn nộp, lịch thi
  static const group = Color(0xFF2E9E6A); // nhóm, câu trả lời "được"
  static const suggest = Color(0xFF7B5CD6); // gợi ý của app
  static const alert = Color(0xFFD64545); // quá tải, xung đột
}

/// Bảng màu thương hiệu MyFlow.
class Brand {
  static const blue = Color(0xFF3298FF); // Primary – Bright Blue
  static const yellow = Color(0xFFFFD95A); // Secondary – Sunshine Yellow
  static const mint = Color(0xFF65D6B3); // Accent – Mint Green
  static const ice = Color(0xFFF5F8FF); // Background – Ice Blue
  static const navy = Color(0xFF243247); // Text – Deep Navy
  static const slate = Color(0xFF8B98AA); // Subtext – Slate Gray
}

/// Sắc thái ngữ nghĩa dùng cho thẻ, chip, ô biểu tượng (giống prototype).
enum Tone { klass, shift, deadline, group, suggest, alert, neutral }

/// Bộ token màu của prototype (docs/prototype), có bản sáng và tối.
@immutable
class FlowPalette extends ThemeExtension<FlowPalette> {
  const FlowPalette({
    required this.paper,
    required this.surface,
    required this.surface2,
    required this.surface3,
    required this.ink,
    required this.ink2,
    required this.ink3,
    required this.line,
    required this.onAccent,
    required this.snackAction,
    required this.tones,
  });

  final Color paper;
  final Color surface;
  final Color surface2;
  final Color surface3;
  final Color ink;
  final Color ink2;
  final Color ink3;
  final Color line;
  final Color onAccent;
  final Color snackAction;

  /// Mỗi sắc thái: [màu chính, màu chữ đậm, nền nhạt].
  final Map<Tone, List<Color>> tones;

  Color base(Tone t) => tones[t]![0];
  Color strong(Tone t) => tones[t]![1];
  Color soft(Tone t) => tones[t]![2];

  static const light = FlowPalette(
    paper: Color(0xFFF5F8FF),
    surface: Color(0xFFFFFFFF),
    surface2: Color(0xFFEAF2FF),
    surface3: Color(0xFFDCE8F8),
    ink: Color(0xFF243247),
    ink2: Color(0xFF5B6B82),
    ink3: Color(0xFF8B98AA),
    line: Color(0xFFE3EAF6),
    onAccent: Color(0xFFFFFFFF),
    snackAction: Color(0xFF9CCBFF),
    tones: {
      Tone.klass: [Color(0xFF3298FF), Color(0xFF1B6FCC), Color(0xFFE6F2FF)],
      Tone.shift: [Color(0xFF1FA3B5), Color(0xFF147C8B), Color(0xFFDDF3F6)],
      Tone.deadline: [Color(0xFFE59A0B), Color(0xFF9A6500), Color(0xFFFFF3CC)],
      Tone.group: [Color(0xFF2DB58F), Color(0xFF16795C), Color(0xFFDDF6EE)],
      Tone.suggest: [Color(0xFF7B6BE0), Color(0xFF5A48C0), Color(0xFFEBE8FB)],
      Tone.alert: [Color(0xFFE05555), Color(0xFFB83A3A), Color(0xFFFCE6E6)],
      Tone.neutral: [Color(0xFF8B98AA), Color(0xFF5B6B82), Color(0xFFEDF1F7)],
    },
  );

  static const dark = FlowPalette(
    paper: Color(0xFF0F1B2D),
    surface: Color(0xFF172840),
    surface2: Color(0xFF1F3350),
    surface3: Color(0xFF2A4163),
    ink: Color(0xFFE8EEF8),
    ink2: Color(0xFF9FB0C7),
    ink3: Color(0xFF6F829E),
    line: Color(0xFF263B59),
    onAccent: Color(0xFF06213D),
    snackAction: Color(0xFF1B6FCC),
    tones: {
      Tone.klass: [Color(0xFF5AAEFF), Color(0xFFA9D2FF), Color(0xFF173659)],
      Tone.shift: [Color(0xFF3FC0D2), Color(0xFF8ADCE7), Color(0xFF13383F)],
      Tone.deadline: [Color(0xFFFFD95A), Color(0xFFFFE594), Color(0xFF3A3217)],
      Tone.group: [Color(0xFF65D6B3), Color(0xFFA6EBD6), Color(0xFF163A33)],
      Tone.suggest: [Color(0xFFA899F0), Color(0xFFCBC1F8), Color(0xFF2A2650)],
      Tone.alert: [Color(0xFFF28080), Color(0xFFF8B0B0), Color(0xFF45202A)],
      Tone.neutral: [Color(0xFF6F829E), Color(0xFF9FB0C7), Color(0xFF1F3350)],
    },
  );

  @override
  FlowPalette copyWith() => this;

  @override
  FlowPalette lerp(ThemeExtension<FlowPalette>? other, double t) => (other is FlowPalette && t >= 0.5) ? other : this;
}

extension FlowThemeX on BuildContext {
  FlowPalette get flow => Theme.of(this).extension<FlowPalette>() ?? FlowPalette.light;
  TextTheme get text => Theme.of(this).textTheme;
}

<<<<<<< Updated upstream
/// Manrope cho tiêu đề, nút, nhãn; Nunito Sans cho nội dung mô tả.
const String flowFont = 'Manrope';
const String flowBodyFont = 'NunitoSans';
=======
/// Manrope cho tiêu đề, nút, nhãn; Nunito Sans cho nội dung (cả hai đủ dấu tiếng Việt, nhúng sẵn).
>>>>>>> Stashed changes

ThemeData buildTheme(Brightness brightness) {
  final p = brightness == Brightness.light ? FlowPalette.light : FlowPalette.dark;
  final klass = p.base(Tone.klass);
  final scheme = ColorScheme.fromSeed(seedColor: FlowColors.klass, brightness: brightness).copyWith(
    primary: klass,
    onPrimary: p.onAccent,
    primaryContainer: p.soft(Tone.klass),
    onPrimaryContainer: p.strong(Tone.klass),
    secondary: p.base(Tone.group),
    error: p.base(Tone.alert),
    surface: p.paper,
    onSurface: p.ink,
    onSurfaceVariant: p.ink2,
    surfaceContainerLowest: p.surface,
    surfaceContainerLow: p.surface,
    surfaceContainer: p.surface2,
    surfaceContainerHigh: p.surface2,
    surfaceContainerHighest: p.surface3,
    outline: p.ink3,
    outlineVariant: p.line,
  );
<<<<<<< Updated upstream
  final base = ThemeData(useMaterial3: true, colorScheme: scheme, fontFamily: flowFont, brightness: brightness);
  final tt = base.textTheme.apply(bodyColor: p.ink, displayColor: p.ink, fontFamily: flowFont);
=======
  final base = ThemeData(useMaterial3: true, colorScheme: scheme, brightness: brightness);
  final tt = GoogleFonts.quicksandTextTheme(base.textTheme).apply(bodyColor: p.ink, displayColor: p.ink);
  TextStyle? body(TextStyle? s, double size, {Color? color}) =>
      s?.copyWith(fontSize: size, fontWeight: FontWeight.w400, height: 1.45, color: color);
>>>>>>> Stashed changes
  final textTheme = tt.copyWith(
    headlineSmall: tt.headlineSmall?.copyWith(fontWeight: FontWeight.w700, letterSpacing: -0.3),
    titleLarge: tt.titleLarge?.copyWith(fontSize: 21, fontWeight: FontWeight.w700, letterSpacing: -0.3, height: 1.25),
    titleMedium: tt.titleMedium?.copyWith(fontSize: 16, fontWeight: FontWeight.w600, height: 1.3),
    titleSmall: tt.titleSmall?.copyWith(fontSize: 14.5, fontWeight: FontWeight.w600, height: 1.3),
    bodyLarge: tt.bodyLarge?.copyWith(fontFamily: flowBodyFont, fontWeight: FontWeight.w400),
    bodyMedium: tt.bodyMedium?.copyWith(fontFamily: flowBodyFont, fontWeight: FontWeight.w400, fontSize: 14, height: 1.45),
    bodySmall: tt.bodySmall?.copyWith(fontFamily: flowBodyFont, fontWeight: FontWeight.w400, fontSize: 12.5, color: p.ink2, height: 1.4),
    labelSmall: tt.labelSmall?.copyWith(fontSize: 11.5, color: p.ink2),
  );
<<<<<<< Updated upstream
  final rounded20 = RoundedRectangleBorder(borderRadius: BorderRadius.circular(20));
=======
  final btnText = GoogleFonts.quicksand(fontWeight: FontWeight.w700, fontSize: 15);
  final r16 = RoundedRectangleBorder(borderRadius: BorderRadius.circular(16));
>>>>>>> Stashed changes
  return base.copyWith(
    textTheme: textTheme,
    scaffoldBackgroundColor: p.paper,
    canvasColor: p.paper,
    dividerColor: p.line,
    extensions: [p],
    // Lucide là icon nét mảnh: cỡ 22 mặc định, các chỗ cần nhỏ/lớn hơn tự đặt size.
    iconTheme: IconThemeData(size: 22, color: p.ink),
    dividerTheme: DividerThemeData(color: p.line, thickness: 1, space: 1),
    appBarTheme: AppBarTheme(
      backgroundColor: p.paper,
      foregroundColor: p.ink,
      surfaceTintColor: Colors.transparent,
      scrolledUnderElevation: 0,
      elevation: 0,
      centerTitle: false,
<<<<<<< Updated upstream
      titleTextStyle: TextStyle(fontFamily: flowFont, fontSize: 19, fontWeight: FontWeight.w600, color: p.ink),
=======
      iconTheme: IconThemeData(color: p.ink, size: 22),
      actionsIconTheme: IconThemeData(color: p.ink2, size: 22),
      titleTextStyle: GoogleFonts.quicksand(fontSize: 19, fontWeight: FontWeight.w800, color: p.ink),
>>>>>>> Stashed changes
    ),
    cardTheme: CardThemeData(
      color: p.surface,
      surfaceTintColor: Colors.transparent,
      elevation: 0,
      margin: const EdgeInsets.symmetric(vertical: 5),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20), side: BorderSide(color: p.line)),
    ),
    navigationBarTheme: NavigationBarThemeData(
      backgroundColor: p.surface,
      surfaceTintColor: Colors.transparent,
      indicatorColor: p.soft(Tone.klass),
<<<<<<< Updated upstream
      height: 72,
      labelTextStyle: WidgetStateProperty.resolveWith((s) => TextStyle(
            fontFamily: flowFont,
            fontSize: 12,
            fontWeight: s.contains(WidgetState.selected) ? FontWeight.w700 : FontWeight.w500,
            color: s.contains(WidgetState.selected) ? p.ink : p.ink2,
=======
      indicatorShape: const StadiumBorder(),
      elevation: 0,
      height: 66,
      labelBehavior: NavigationDestinationLabelBehavior.alwaysShow,
      labelTextStyle: WidgetStateProperty.resolveWith((s) => GoogleFonts.quicksand(
            fontSize: 11.5,
            fontWeight: s.contains(WidgetState.selected) ? FontWeight.w800 : FontWeight.w600,
            color: s.contains(WidgetState.selected) ? p.strong(Tone.klass) : p.ink3,
>>>>>>> Stashed changes
          )),
      iconTheme: WidgetStateProperty.resolveWith(
          (s) => IconThemeData(color: s.contains(WidgetState.selected) ? p.strong(Tone.klass) : p.ink2)),
    ),
    navigationDrawerTheme: NavigationDrawerThemeData(
      backgroundColor: p.surface,
      surfaceTintColor: Colors.transparent,
      indicatorColor: p.soft(Tone.klass),
    ),
    drawerTheme: DrawerThemeData(
      backgroundColor: p.surface,
      surfaceTintColor: Colors.transparent,
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.horizontal(right: Radius.circular(24))),
    ),
    floatingActionButtonTheme: FloatingActionButtonThemeData(
      backgroundColor: klass,
      foregroundColor: p.onAccent,
      elevation: 3,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
      extendedTextStyle: const TextStyle(fontFamily: flowFont, fontWeight: FontWeight.w600, fontSize: 14.5),
    ),
    filledButtonTheme: FilledButtonThemeData(
      style: FilledButton.styleFrom(
        minimumSize: const Size(48, 44),
        shape: const StadiumBorder(),
        textStyle: const TextStyle(fontFamily: flowFont, fontWeight: FontWeight.w600, fontSize: 14),
      ),
    ),
    outlinedButtonTheme: OutlinedButtonThemeData(
      style: OutlinedButton.styleFrom(
        minimumSize: const Size(48, 44),
        shape: const StadiumBorder(),
        foregroundColor: p.strong(Tone.klass),
        side: BorderSide(color: p.line),
        textStyle: const TextStyle(fontFamily: flowFont, fontWeight: FontWeight.w600, fontSize: 14),
      ),
    ),
    textButtonTheme: TextButtonThemeData(
      style: TextButton.styleFrom(
        minimumSize: const Size(48, 44),
        foregroundColor: p.strong(Tone.klass),
        textStyle: const TextStyle(fontFamily: flowFont, fontWeight: FontWeight.w600, fontSize: 14),
      ),
    ),
    inputDecorationTheme: InputDecorationTheme(
      filled: true,
      fillColor: p.surface,
      isDense: true,
<<<<<<< Updated upstream
      contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
      labelStyle: TextStyle(color: p.ink2, fontWeight: FontWeight.w600, fontSize: 13),
      border: OutlineInputBorder(borderRadius: BorderRadius.circular(12), borderSide: BorderSide(color: p.line)),
      enabledBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(12), borderSide: BorderSide(color: p.line)),
      focusedBorder:
          OutlineInputBorder(borderRadius: BorderRadius.circular(12), borderSide: BorderSide(color: klass, width: 2)),
=======
      contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 14),
      hintStyle: GoogleFonts.quicksand(color: p.ink3, fontSize: 14.5),
      labelStyle: TextStyle(color: p.ink2, fontWeight: FontWeight.w600, fontSize: 14),
      floatingLabelStyle: TextStyle(color: p.strong(Tone.klass), fontWeight: FontWeight.w700),
      border: OutlineInputBorder(borderRadius: BorderRadius.circular(14), borderSide: BorderSide(color: p.line)),
      enabledBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(14), borderSide: BorderSide(color: p.line)),
      focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(14), borderSide: BorderSide(color: primary, width: 1.6)),
>>>>>>> Stashed changes
    ),
    switchTheme: SwitchThemeData(
      trackColor:
          WidgetStateProperty.resolveWith((s) => s.contains(WidgetState.selected) ? p.base(Tone.group) : p.surface3),
      thumbColor: WidgetStateProperty.resolveWith((s) => s.contains(WidgetState.selected) ? p.onAccent : p.ink3),
      trackOutlineColor: WidgetStateProperty.all(Colors.transparent),
    ),
    checkboxTheme: CheckboxThemeData(
      fillColor: WidgetStateProperty.resolveWith((s) => s.contains(WidgetState.selected) ? p.base(Tone.group) : null),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(5)),
    ),
    snackBarTheme: SnackBarThemeData(
<<<<<<< Updated upstream
      backgroundColor: p.ink,
      contentTextStyle: TextStyle(fontFamily: flowFont, color: p.paper, fontSize: 13.5),
=======
      backgroundColor: brightness == Brightness.light ? Brand.navy : p.surface3,
      contentTextStyle: GoogleFonts.quicksand(color: Colors.white, fontSize: 14),
>>>>>>> Stashed changes
      actionTextColor: p.snackAction,
      behavior: SnackBarBehavior.floating,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
    ),
    bottomSheetTheme: BottomSheetThemeData(
      backgroundColor: p.surface,
      surfaceTintColor: Colors.transparent,
      showDragHandle: true,
      dragHandleColor: p.ink3,
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(28))),
    ),
    dialogTheme: DialogThemeData(
      backgroundColor: p.surface,
      surfaceTintColor: Colors.transparent,
<<<<<<< Updated upstream
=======
      titleTextStyle: GoogleFonts.quicksand(fontSize: 19, fontWeight: FontWeight.w800, color: p.ink),
      contentTextStyle: GoogleFonts.quicksand(fontSize: 14.5, color: p.ink2, height: 1.45),
>>>>>>> Stashed changes
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
    ),
    listTileTheme: ListTileThemeData(iconColor: p.ink2, minVerticalPadding: 10),
    progressIndicatorTheme: ProgressIndicatorThemeData(color: klass, linearTrackColor: p.surface3),
    chipTheme: base.chipTheme.copyWith(
      backgroundColor: p.surface,
      selectedColor: p.soft(Tone.klass),
      side: BorderSide(color: p.line),
<<<<<<< Updated upstream
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
      labelStyle: TextStyle(fontFamily: flowFont, color: p.ink2, fontWeight: FontWeight.w600, fontSize: 13),
    ),
    popupMenuTheme: PopupMenuThemeData(color: p.surface, surfaceTintColor: Colors.transparent, shape: rounded20),
    expansionTileTheme: ExpansionTileThemeData(shape: rounded20, collapsedShape: rounded20),
=======
      shape: const StadiumBorder(),
      labelStyle: GoogleFonts.quicksand(color: p.ink2, fontWeight: FontWeight.w600, fontSize: 13),
    ),
    popupMenuTheme: PopupMenuThemeData(
      color: p.surface,
      surfaceTintColor: Colors.transparent,
      shape: r16,
      textStyle: GoogleFonts.quicksand(fontSize: 14.5, fontWeight: FontWeight.w600, color: p.ink),
    ),
    tooltipTheme: TooltipThemeData(
      decoration: BoxDecoration(color: Brand.navy, borderRadius: BorderRadius.circular(8)),
      textStyle: GoogleFonts.quicksand(color: Colors.white, fontSize: 12.5),
    ),
    expansionTileTheme: ExpansionTileThemeData(shape: r16, collapsedShape: r16),
    badgeTheme: BadgeThemeData(backgroundColor: p.base(Tone.alert), textColor: Colors.white),
>>>>>>> Stashed changes
  );
}
