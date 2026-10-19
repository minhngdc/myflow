import 'package:flutter/material.dart';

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
    paper: Color(0xFFF4F6FA),
    surface: Color(0xFFFFFFFF),
    surface2: Color(0xFFEEF1F7),
    surface3: Color(0xFFE1E6EF),
    ink: Color(0xFF1C2430),
    ink2: Color(0xFF556074),
    ink3: Color(0xFF8590A3),
    line: Color(0xFFDCE2EC),
    onAccent: Color(0xFFFFFFFF),
    snackAction: Color(0xFF9DBBFF),
    tones: {
      Tone.klass: [Color(0xFF2F6FEB), Color(0xFF2257C4), Color(0xFFE3ECFD)],
      Tone.shift: [Color(0xFF1F8A99), Color(0xFF16707C), Color(0xFFDCF0F2)],
      Tone.deadline: [Color(0xFFE8871E), Color(0xFFA65A0B), Color(0xFFFCEEDC)],
      Tone.group: [Color(0xFF2E9E6A), Color(0xFF1E7A50), Color(0xFFDFF2E8)],
      Tone.suggest: [Color(0xFF7B5CD6), Color(0xFF5B3FB5), Color(0xFFECE6FA)],
      Tone.alert: [Color(0xFFD64545), Color(0xFFB23232), Color(0xFFFBE3E3)],
      Tone.neutral: [Color(0xFF8590A3), Color(0xFF556074), Color(0xFFEEF1F7)],
    },
  );

  static const dark = FlowPalette(
    paper: Color(0xFF12161D),
    surface: Color(0xFF1A2029),
    surface2: Color(0xFF222934),
    surface3: Color(0xFF2C3441),
    ink: Color(0xFFE6EBF3),
    ink2: Color(0xFFA1ACBE),
    ink3: Color(0xFF6F7B8F),
    line: Color(0xFF2C3441),
    onAccent: Color(0xFF0B1424),
    snackAction: Color(0xFF2257C4),
    tones: {
      Tone.klass: [Color(0xFF6B98FF), Color(0xFFA3C0FF), Color(0xFF1B2A47)],
      Tone.shift: [Color(0xFF3FB8C7), Color(0xFF83D5DF), Color(0xFF12343A)],
      Tone.deadline: [Color(0xFFF2A04A), Color(0xFFF7BE80), Color(0xFF3A2915)],
      Tone.group: [Color(0xFF4CC28B), Color(0xFF8ADCB4), Color(0xFF15352A)],
      Tone.suggest: [Color(0xFFA38DF0), Color(0xFFC6B8F8), Color(0xFF2A2347)],
      Tone.alert: [Color(0xFFF06A6A), Color(0xFFF8A0A0), Color(0xFF3E1D20)],
      Tone.neutral: [Color(0xFF6F7B8F), Color(0xFFA1ACBE), Color(0xFF222934)],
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

const String flowFont = 'BeVietnamPro';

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
  final base = ThemeData(useMaterial3: true, colorScheme: scheme, fontFamily: flowFont, brightness: brightness);
  final tt = base.textTheme.apply(bodyColor: p.ink, displayColor: p.ink, fontFamily: flowFont);
  final textTheme = tt.copyWith(
    headlineSmall: tt.headlineSmall?.copyWith(fontWeight: FontWeight.w700, letterSpacing: -0.3),
    titleLarge: tt.titleLarge?.copyWith(fontSize: 21, fontWeight: FontWeight.w700, letterSpacing: -0.3, height: 1.25),
    titleMedium: tt.titleMedium?.copyWith(fontSize: 16, fontWeight: FontWeight.w600, height: 1.3),
    titleSmall: tt.titleSmall?.copyWith(fontSize: 14.5, fontWeight: FontWeight.w600, height: 1.3),
    bodyMedium: tt.bodyMedium?.copyWith(fontSize: 14, height: 1.45),
    bodySmall: tt.bodySmall?.copyWith(fontSize: 12.5, color: p.ink2, height: 1.4),
    labelSmall: tt.labelSmall?.copyWith(fontSize: 11.5, color: p.ink2),
  );
  final rounded20 = RoundedRectangleBorder(borderRadius: BorderRadius.circular(20));
  return base.copyWith(
    textTheme: textTheme,
    scaffoldBackgroundColor: p.paper,
    canvasColor: p.paper,
    dividerColor: p.line,
    extensions: [p],
    dividerTheme: DividerThemeData(color: p.line, thickness: 1, space: 1),
    appBarTheme: AppBarTheme(
      backgroundColor: p.paper,
      foregroundColor: p.ink,
      surfaceTintColor: Colors.transparent,
      scrolledUnderElevation: 0,
      elevation: 0,
      centerTitle: false,
      titleTextStyle: TextStyle(fontFamily: flowFont, fontSize: 19, fontWeight: FontWeight.w600, color: p.ink),
    ),
    cardTheme: CardThemeData(
      color: p.surface,
      surfaceTintColor: Colors.transparent,
      elevation: 0,
      margin: const EdgeInsets.symmetric(vertical: 5),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20), side: BorderSide(color: p.line)),
    ),
    navigationBarTheme: NavigationBarThemeData(
      backgroundColor: p.surface2,
      surfaceTintColor: Colors.transparent,
      indicatorColor: p.soft(Tone.klass),
      height: 72,
      labelTextStyle: WidgetStateProperty.resolveWith((s) => TextStyle(
            fontFamily: flowFont,
            fontSize: 12,
            fontWeight: s.contains(WidgetState.selected) ? FontWeight.w700 : FontWeight.w500,
            color: s.contains(WidgetState.selected) ? p.ink : p.ink2,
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
      backgroundColor: p.soft(Tone.klass),
      foregroundColor: p.strong(Tone.klass),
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
      contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
      labelStyle: TextStyle(color: p.ink2, fontWeight: FontWeight.w600, fontSize: 13),
      border: OutlineInputBorder(borderRadius: BorderRadius.circular(12), borderSide: BorderSide(color: p.line)),
      enabledBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(12), borderSide: BorderSide(color: p.line)),
      focusedBorder:
          OutlineInputBorder(borderRadius: BorderRadius.circular(12), borderSide: BorderSide(color: klass, width: 2)),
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
      backgroundColor: p.ink,
      contentTextStyle: TextStyle(fontFamily: flowFont, color: p.paper, fontSize: 13.5),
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
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
    ),
    listTileTheme: ListTileThemeData(iconColor: p.ink2, minVerticalPadding: 10),
    progressIndicatorTheme: ProgressIndicatorThemeData(color: klass, linearTrackColor: p.surface3),
    chipTheme: base.chipTheme.copyWith(
      backgroundColor: p.surface,
      selectedColor: p.soft(Tone.klass),
      side: BorderSide(color: p.line),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
      labelStyle: TextStyle(fontFamily: flowFont, color: p.ink2, fontWeight: FontWeight.w600, fontSize: 13),
    ),
    popupMenuTheme: PopupMenuThemeData(color: p.surface, surfaceTintColor: Colors.transparent, shape: rounded20),
    expansionTileTheme: ExpansionTileThemeData(shape: rounded20, collapsedShape: rounded20),
  );
}
