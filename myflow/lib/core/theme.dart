import 'package:flutter/material.dart';

/// Bảng màu thương hiệu MyFlow (bộ nhận diện): nền Ice Blue 60%, xanh chính 25%, xám trung tính 10%, vàng nhấn 5%.
class Brand {
  static const blue = Color(0xFF3298FF); // Primary – Bright Blue
  static const blueDeep = Color(0xFF1A6FD1);
  static const yellow = Color(0xFFFFD95A); // Secondary – Sunshine Yellow
  static const mint = Color(0xFF65D6B3); // Accent – Mint Green
  static const ice = Color(0xFFF5F8FF); // Background – Ice Blue
  static const navy = Color(0xFF243247); // Text – Deep Navy
  static const slate = Color(0xFF8B98AA); // Subtext – Slate Gray

  /// Dải màu cho thẻ nổi bật (Tiếp theo, splash).
  static const heroGradient = LinearGradient(
    begin: Alignment.topLeft,
    end: Alignment.bottomRight,
    colors: [Color(0xFF4AA8FF), Color(0xFF2B86F0)],
  );
}

/// Màu mang nghĩa, giá trị sáng. Bản đầy đủ theo sáng/tối nằm trong [FlowPalette].
class FlowColors {
  static const ink = Brand.navy;
  static const paper = Brand.ice;
  static const klass = Color(0xFF3298FF); // buổi học
  static const shift = Color(0xFF17A9B8); // ca làm
  static const event = Color(0xFF4F6BED); // sự kiện đời sống: vé, giao hàng, hẹn khám, thiệp
  static const deadline = Color(0xFFF5A623); // hạn nộp, lịch thi
  static const group = Color(0xFF3CC79A); // nhóm, câu trả lời "được"
  static const suggest = Color(0xFF9A5BE0); // gợi ý của app
  static const alert = Color(0xFFF0565B); // xung đột
}

/// Sắc thái ngữ nghĩa dùng cho thẻ, chip, ô biểu tượng. Mỗi màu một nghĩa và luôn đi kèm chữ.
/// Họ xanh dương là sự kiện (buổi học, ca làm, sự kiện đời sống); cam: hạn và thi; xanh lá: nhóm và "được";
/// tím: gợi ý của app; đỏ: xung đột.
enum Tone { klass, shift, event, deadline, group, suggest, alert, neutral }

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
    required this.shadow,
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
  final Color shadow;

  /// Mỗi sắc thái: [màu chính, màu chữ đậm, nền nhạt].
  final Map<Tone, List<Color>> tones;

  Color base(Tone t) => tones[t]![0];
  Color strong(Tone t) => tones[t]![1];
  Color soft(Tone t) => tones[t]![2];

  /// Màu chữ đặt trên nền [base]: vàng, xanh ngọc, mint dùng chữ xanh đậm cho dễ đọc (theo bộ nhận diện).
  Color onBase(Tone t) => (t == Tone.deadline || t == Tone.group || t == Tone.shift) ? Brand.navy : onAccent;

  bool get isDark => paper.computeLuminance() < 0.2;

  /// Bóng mềm hai lớp cho thẻ và danh sách (thay đường viền ở bản sáng).
  List<BoxShadow> get cardShadow => isDark
      ? const [BoxShadow(color: Color(0x40000000), blurRadius: 16, offset: Offset(0, 6))]
      : [
          BoxShadow(color: ink.withValues(alpha: 0.04), blurRadius: 2, offset: const Offset(0, 1)),
          BoxShadow(color: ink.withValues(alpha: 0.06), blurRadius: 20, spreadRadius: -2, offset: const Offset(0, 8)),
        ];

  /// Bóng nổi rõ hơn cho nút chính, thẻ nổi bật, thanh dưới.
  List<BoxShadow> get liftShadow => isDark
      ? const [BoxShadow(color: Color(0x66000000), blurRadius: 24, offset: Offset(0, 10))]
      : [
          BoxShadow(color: ink.withValues(alpha: 0.06), blurRadius: 3, offset: const Offset(0, 1)),
          BoxShadow(color: ink.withValues(alpha: 0.10), blurRadius: 28, spreadRadius: -4, offset: const Offset(0, 14)),
        ];

  /// Viền thẻ: bản tối cần viền mảnh vì bóng khó thấy; bản sáng dùng bóng.
  BorderSide get cardBorder => isDark ? BorderSide(color: line) : BorderSide(color: line.withValues(alpha: 0.55));

  /// Bảng màu nền khác (mục 7, "Giao diện và bảng màu"): chỉ đổi 5 token nền trung tính,
  /// màu mang nghĩa (học, ca, hạn, nhóm, gợi ý, xung đột) giữ nguyên ở mọi bảng.
  FlowPalette withNeutrals(Neutrals n) => FlowPalette(
        paper: n.paper,
        surface: n.surface,
        surface2: n.surface2,
        surface3: n.surface3,
        ink: ink,
        ink2: ink2,
        ink3: ink3,
        line: n.line,
        onAccent: onAccent,
        snackAction: snackAction,
        shadow: shadow,
        tones: tones,
      );

  static const light = FlowPalette(
    paper: Color(0xFFF5F8FF),
    surface: Color(0xFFFFFFFF),
    surface2: Color(0xFFEEF3FC),
    surface3: Color(0xFFE0E8F4),
    ink: Color(0xFF243247),
    ink2: Color(0xFF5D6B80),
    ink3: Color(0xFF8B98AA),
    line: Color(0xFFE6ECF5),
    onAccent: Color(0xFFFFFFFF),
    snackAction: Color(0xFF8EC8FF),
    shadow: Color(0x0F243247),
    tones: {
      Tone.klass: [Color(0xFF3298FF), Color(0xFF1A6FD1), Color(0xFFE7F2FF)],
      // Chữ màu ngữ nghĩa ở bản sáng đậm lên để đạt từ 5,0:1 trên mọi nền pastel (ca #146571, hạn #8F4D08, nhóm #1A6B46).
      Tone.shift: [Color(0xFF17A9B8), Color(0xFF146571), Color(0xFFDDF5F7)],
      Tone.event: [Color(0xFF4F6BED), Color(0xFF3446B8), Color(0xFFE9ECFE)],
      Tone.deadline: [Color(0xFFF5A623), Color(0xFF8F4D08), Color(0xFFFFF4D1)],
      Tone.group: [Color(0xFF3CC79A), Color(0xFF1A6B46), Color(0xFFE0F7EF)],
      Tone.suggest: [Color(0xFF9A5BE0), Color(0xFF6E35B5), Color(0xFFF3EAFD)],
      Tone.alert: [Color(0xFFF0565B), Color(0xFFC2363B), Color(0xFFFDE9E9)],
      Tone.neutral: [Color(0xFF8B98AA), Color(0xFF5D6B80), Color(0xFFEEF2F8)],
    },
  );

  static const dark = FlowPalette(
    paper: Color(0xFF0E1726),
    surface: Color(0xFF172235),
    surface2: Color(0xFF1F2C42),
    surface3: Color(0xFF2A3A55),
    ink: Color(0xFFEAF0FA),
    ink2: Color(0xFFA3B1C6),
    ink3: Color(0xFF6E7E96),
    line: Color(0xFF233149),
    onAccent: Color(0xFFFFFFFF),
    snackAction: Color(0xFF1A6FD1),
    shadow: Color(0x33000000),
    tones: {
      Tone.klass: [Color(0xFF4DA6FF), Color(0xFFA8D3FF), Color(0xFF16304F)],
      Tone.shift: [Color(0xFF2CC3D1), Color(0xFF93E3EA), Color(0xFF10343A)],
      Tone.event: [Color(0xFF7B8CF7), Color(0xFFC3CBFB), Color(0xFF1E2550)],
      Tone.deadline: [Color(0xFFFFC24D), Color(0xFFFFE08A), Color(0xFF3A2F12)],
      Tone.group: [Color(0xFF4FD3A6), Color(0xFFA3EDD3), Color(0xFF123A30)],
      Tone.suggest: [Color(0xFFB48AF0), Color(0xFFDCC6FA), Color(0xFF2E2148)],
      Tone.alert: [Color(0xFFFF6B70), Color(0xFFFFB3B5), Color(0xFF42202A)],
      Tone.neutral: [Color(0xFF6E7E96), Color(0xFFA3B1C6), Color(0xFF1F2C42)],
    },
  );

  @override
  FlowPalette copyWith() => this;

  @override
  FlowPalette lerp(ThemeExtension<FlowPalette>? other, double t) => (other is FlowPalette && t >= 0.5) ? other : this;
}

/// Năm token nền trung tính của một bảng màu.
@immutable
class Neutrals {
  const Neutrals(this.paper, this.surface, this.surface2, this.surface3, this.line);
  final Color paper;
  final Color surface;
  final Color surface2;
  final Color surface3;
  final Color line;
}

/// Một bảng màu nền (sáng và tối).
class PaletteSpec {
  const PaletteSpec(this.id, this.name, this.feel, this.light, this.dark);
  final String id;
  final String name;
  final String feel;
  final Neutrals light;
  final Neutrals dark;
}

/// Sáu bảng màu (mục 7). "Giấy trắng" giữ nền Ice Blue của bộ nhận diện MyFlow.
class Palettes {
  static const giay = PaletteSpec(
    'giay',
    'Giấy trắng',
    'Trung tính, như sổ tay',
    Neutrals(Color(0xFFF5F8FF), Color(0xFFFFFFFF), Color(0xFFEEF3FC), Color(0xFFE0E8F4), Color(0xFFE6ECF5)),
    Neutrals(Color(0xFF0E1726), Color(0xFF172235), Color(0xFF1F2C42), Color(0xFF2A3A55), Color(0xFF233149)),
  );
  static const all = <PaletteSpec>[
    giay,
    PaletteSpec(
      'sua_bap',
      'Sữa bắp',
      'Ấm, giấy cũ',
      Neutrals(Color(0xFFF8F2E3), Color(0xFFFFFDF8), Color(0xFFF2EBDA), Color(0xFFE6DBC2), Color(0xFFE7DCC4)),
      Neutrals(Color(0xFF17140E), Color(0xFF201C15), Color(0xFF2A251C), Color(0xFF353025), Color(0xFF353025)),
    ),
    PaletteSpec(
      'matcha',
      'Matcha',
      'Dịu, mùa thi',
      Neutrals(Color(0xFFEEF3E9), Color(0xFFFBFDF9), Color(0xFFE6EEDE), Color(0xFFD3E0C7), Color(0xFFD5E1CB)),
      Neutrals(Color(0xFF111611), Color(0xFF192019), Color(0xFF212A20), Color(0xFF2B362A), Color(0xFF2B362A)),
    ),
    PaletteSpec(
      'hoa_dao',
      'Hoa đào',
      'Mềm, nhẹ nhàng',
      Neutrals(Color(0xFFFAEFF1), Color(0xFFFFFBFC), Color(0xFFF5E6E9), Color(0xFFEBD0D7), Color(0xFFEDD6DC)),
      Neutrals(Color(0xFF181113), Color(0xFF21181B), Color(0xFF2B2024), Color(0xFF372A2F), Color(0xFF372A2F)),
    ),
    PaletteSpec(
      'bien',
      'Biển',
      'Mát, thoáng',
      Neutrals(Color(0xFFEAF3F5), Color(0xFFFAFDFE), Color(0xFFE0EEF1), Color(0xFFCCE0E5), Color(0xFFD0E3E8)),
      Neutrals(Color(0xFF0F1618), Color(0xFF162023), Color(0xFF1D2A2E), Color(0xFF26363B), Color(0xFF26363B)),
    ),
    PaletteSpec(
      'oai_huong',
      'Oải hương',
      'Yên, buổi tối',
      Neutrals(Color(0xFFF1EEF8), Color(0xFFFDFCFF), Color(0xFFEAE5F5), Color(0xFFD9D1EC), Color(0xFFDDD6EE)),
      Neutrals(Color(0xFF13111A), Color(0xFF1B1824), Color(0xFF24202F), Color(0xFF2E293B), Color(0xFF2E293B)),
    ),
  ];

  /// Lựa chọn "Theo hình nền máy" (Material You, Android 12+).
  static const dynamicId = 'may';

  static PaletteSpec byId(String? id) => all.firstWhere((p) => p.id == id, orElse: () => giay);

  /// Tông nền trung tính từ Material You; chỉ dùng khi chữ chính vẫn đạt tương phản ≥ 7:1 (WCAG AAA cho chữ thường).
  static Neutrals? fromScheme(ColorScheme s, Color ink) {
    final n =
        Neutrals(s.surface, s.surfaceContainerLowest, s.surfaceContainer, s.surfaceContainerHighest, s.outlineVariant);
    return contrast(ink, n.paper) >= 7 && contrast(ink, n.surface) >= 7 ? n : null;
  }

  /// Tỉ lệ tương phản WCAG giữa hai màu.
  static double contrast(Color a, Color b) {
    final la = a.computeLuminance();
    final lb = b.computeLuminance();
    final hi = la > lb ? la : lb;
    final lo = la > lb ? lb : la;
    return (hi + 0.05) / (lo + 0.05);
  }
}

extension FlowThemeX on BuildContext {
  FlowPalette get flow => Theme.of(this).extension<FlowPalette>() ?? FlowPalette.light;
  TextTheme get text => Theme.of(this).textTheme;
}

/// Manrope cho tiêu đề, nút, nhãn; Nunito Sans cho nội dung (cả hai đủ dấu tiếng Việt, nhúng sẵn).
const String flowFont = 'Manrope';
const String flowBodyFont = 'NunitoSans';

ThemeData buildTheme(Brightness brightness, {String? palette, ColorScheme? dynamicScheme}) {
  final base0 = brightness == Brightness.light ? FlowPalette.light : FlowPalette.dark;
  final spec = Palettes.byId(palette);
  final dyn =
      palette == Palettes.dynamicId && dynamicScheme != null ? Palettes.fromScheme(dynamicScheme, base0.ink) : null;
  final p = base0.withNeutrals(dyn ?? (brightness == Brightness.light ? spec.light : spec.dark));
  final primary = p.base(Tone.klass);
  final scheme = ColorScheme.fromSeed(seedColor: Brand.blue, brightness: brightness).copyWith(
    primary: primary,
    onPrimary: p.onAccent,
    primaryContainer: p.soft(Tone.klass),
    onPrimaryContainer: p.strong(Tone.klass),
    secondary: Brand.yellow,
    onSecondary: Brand.navy,
    tertiary: p.base(Tone.group),
    error: p.base(Tone.alert),
    surface: p.paper,
    onSurface: p.ink,
    onSurfaceVariant: p.ink2,
    surfaceContainerLowest: p.surface,
    surfaceContainerLow: p.surface,
    surfaceContainer: p.surface,
    surfaceContainerHigh: p.surface,
    surfaceContainerHighest: p.surface2,
    outline: p.ink3,
    outlineVariant: p.line,
  );
  final base = ThemeData(useMaterial3: true, colorScheme: scheme, fontFamily: flowFont, brightness: brightness);
  final tt = base.textTheme.apply(bodyColor: p.ink, displayColor: p.ink, fontFamily: flowFont);
  TextStyle? body(TextStyle? s, double size, {Color? color}) =>
      s?.copyWith(fontFamily: flowBodyFont, fontSize: size, fontWeight: FontWeight.w400, height: 1.45, color: color);
  final textTheme = tt.copyWith(
    headlineMedium: tt.headlineMedium?.copyWith(fontSize: 28, fontWeight: FontWeight.w800, letterSpacing: -0.6),
    headlineSmall: tt.headlineSmall?.copyWith(fontSize: 24, fontWeight: FontWeight.w800, letterSpacing: -0.4),
    titleLarge: tt.titleLarge?.copyWith(fontSize: 19, fontWeight: FontWeight.w700, letterSpacing: -0.3, height: 1.25),
    titleMedium: tt.titleMedium?.copyWith(fontSize: 16, fontWeight: FontWeight.w700, letterSpacing: -0.1, height: 1.3),
    titleSmall: tt.titleSmall?.copyWith(fontSize: 14.5, fontWeight: FontWeight.w600, height: 1.3),
    bodyLarge: body(tt.bodyLarge, 15.5),
    bodyMedium: body(tt.bodyMedium, 14.5),
    bodySmall: body(tt.bodySmall, 13, color: p.ink2),
    labelLarge: tt.labelLarge?.copyWith(fontSize: 14.5, fontWeight: FontWeight.w700),
    labelMedium: tt.labelMedium?.copyWith(fontSize: 12.5, fontWeight: FontWeight.w600, color: p.ink2),
    labelSmall: tt.labelSmall?.copyWith(fontSize: 11.5, fontWeight: FontWeight.w600, color: p.ink3),
  );
  const btnText = TextStyle(fontFamily: flowFont, fontWeight: FontWeight.w700, fontSize: 15);
  final r16 = RoundedRectangleBorder(borderRadius: BorderRadius.circular(16));
  return base.copyWith(
    textTheme: textTheme,
    // Nền màn trong suốt: hình nền toàn app (features/widgets/wallpaper.dart) nằm phía sau mọi màn.
    scaffoldBackgroundColor: Colors.transparent,
    canvasColor: p.paper,
    dividerColor: p.line,
    splashFactory: InkSparkle.splashFactory,
    extensions: [p],
    dividerTheme: DividerThemeData(color: p.line, thickness: 1, space: 1),
    iconTheme: IconThemeData(color: p.ink2, size: 22),
    appBarTheme: AppBarTheme(
      backgroundColor: Colors.transparent,
      foregroundColor: p.ink,
      surfaceTintColor: Colors.transparent,
      scrolledUnderElevation: 0,
      elevation: 0,
      centerTitle: false,
      iconTheme: IconThemeData(color: p.ink, size: 22),
      actionsIconTheme: IconThemeData(color: p.ink2, size: 22),
      titleTextStyle: TextStyle(fontFamily: flowFont, fontSize: 19, fontWeight: FontWeight.w800, color: p.ink),
    ),
    cardTheme: CardThemeData(
      color: p.surface,
      surfaceTintColor: Colors.transparent,
      elevation: 0,
      margin: const EdgeInsets.symmetric(vertical: 5),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20), side: p.cardBorder),
    ),
    navigationBarTheme: NavigationBarThemeData(
      backgroundColor: p.surface,
      surfaceTintColor: Colors.transparent,
      indicatorColor: p.soft(Tone.klass),
      indicatorShape: const StadiumBorder(),
      elevation: 0,
      height: 66,
      labelBehavior: NavigationDestinationLabelBehavior.alwaysShow,
      labelTextStyle: WidgetStateProperty.resolveWith((s) => TextStyle(
            fontFamily: flowFont,
            fontSize: 11.5,
            fontWeight: s.contains(WidgetState.selected) ? FontWeight.w800 : FontWeight.w600,
            color: s.contains(WidgetState.selected) ? p.strong(Tone.klass) : p.ink3,
          )),
      iconTheme: WidgetStateProperty.resolveWith(
          (s) => IconThemeData(size: 23, color: s.contains(WidgetState.selected) ? p.strong(Tone.klass) : p.ink3)),
    ),
    drawerTheme: DrawerThemeData(
      backgroundColor: p.surface,
      surfaceTintColor: Colors.transparent,
      width: 304,
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.horizontal(right: Radius.circular(24))),
    ),
    floatingActionButtonTheme: FloatingActionButtonThemeData(
      backgroundColor: primary,
      foregroundColor: p.onAccent,
      elevation: 4,
      highlightElevation: 6,
      shape: const CircleBorder(),
      extendedTextStyle: btnText.copyWith(fontSize: 14),
    ),
    filledButtonTheme: FilledButtonThemeData(
      style: FilledButton.styleFrom(
        minimumSize: const Size(48, 48),
        padding: const EdgeInsets.symmetric(horizontal: 20),
        shape: const StadiumBorder(),
        textStyle: btnText,
      ),
    ),
    elevatedButtonTheme: ElevatedButtonThemeData(
      style: ElevatedButton.styleFrom(
        minimumSize: const Size(48, 48),
        shape: const StadiumBorder(),
        textStyle: btnText,
        elevation: 0,
      ),
    ),
    outlinedButtonTheme: OutlinedButtonThemeData(
      style: OutlinedButton.styleFrom(
        minimumSize: const Size(48, 48),
        padding: const EdgeInsets.symmetric(horizontal: 18),
        shape: const StadiumBorder(),
        foregroundColor: p.strong(Tone.klass),
        side: BorderSide(color: p.base(Tone.klass).withValues(alpha: 0.45)),
        textStyle: btnText,
      ),
    ),
    textButtonTheme: TextButtonThemeData(
      style: TextButton.styleFrom(
        minimumSize: const Size(48, 44),
        foregroundColor: p.strong(Tone.klass),
        shape: const StadiumBorder(),
        textStyle: btnText.copyWith(fontSize: 14.5),
      ),
    ),
    iconButtonTheme: IconButtonThemeData(
      style: IconButton.styleFrom(minimumSize: const Size(44, 44)),
    ),
    inputDecorationTheme: InputDecorationTheme(
      filled: true,
      fillColor: p.surface,
      isDense: true,
      contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 14),
      hintStyle: TextStyle(fontFamily: flowBodyFont, color: p.ink3, fontSize: 14.5),
      labelStyle: TextStyle(color: p.ink2, fontWeight: FontWeight.w600, fontSize: 14),
      floatingLabelStyle: TextStyle(color: p.strong(Tone.klass), fontWeight: FontWeight.w700),
      border: OutlineInputBorder(borderRadius: BorderRadius.circular(14), borderSide: BorderSide(color: p.line)),
      enabledBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(14), borderSide: BorderSide(color: p.line)),
      focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(14), borderSide: BorderSide(color: primary, width: 1.6)),
    ),
    switchTheme: SwitchThemeData(
      trackColor: WidgetStateProperty.resolveWith((s) => s.contains(WidgetState.selected) ? primary : p.surface3),
      thumbColor: WidgetStateProperty.resolveWith((s) => s.contains(WidgetState.selected) ? p.onAccent : p.surface),
      trackOutlineColor: WidgetStateProperty.all(Colors.transparent),
    ),
    checkboxTheme: CheckboxThemeData(
      fillColor: WidgetStateProperty.resolveWith((s) => s.contains(WidgetState.selected) ? primary : null),
      side: BorderSide(color: p.ink3, width: 1.6),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(6)),
    ),
    radioTheme: RadioThemeData(
      fillColor: WidgetStateProperty.resolveWith((s) => s.contains(WidgetState.selected) ? primary : p.ink3),
    ),
    snackBarTheme: SnackBarThemeData(
      backgroundColor: brightness == Brightness.light ? Brand.navy : p.surface3,
      contentTextStyle: const TextStyle(fontFamily: flowBodyFont, color: Colors.white, fontSize: 14),
      actionTextColor: p.snackAction,
      behavior: SnackBarBehavior.floating,
      elevation: 0,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
    ),
    bottomSheetTheme: BottomSheetThemeData(
      backgroundColor: p.surface,
      surfaceTintColor: Colors.transparent,
      modalBackgroundColor: p.surface,
      showDragHandle: true,
      dragHandleColor: p.surface3,
      dragHandleSize: const Size(40, 4),
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(24))),
    ),
    dialogTheme: DialogThemeData(
      backgroundColor: p.surface,
      surfaceTintColor: Colors.transparent,
      titleTextStyle: TextStyle(fontFamily: flowFont, fontSize: 19, fontWeight: FontWeight.w800, color: p.ink),
      contentTextStyle: TextStyle(fontFamily: flowBodyFont, fontSize: 14.5, color: p.ink2, height: 1.45),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
    ),
    datePickerTheme: DatePickerThemeData(
      backgroundColor: p.surface,
      surfaceTintColor: Colors.transparent,
      headerBackgroundColor: primary,
      headerForegroundColor: p.onAccent,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
    ),
    timePickerTheme: TimePickerThemeData(
      backgroundColor: p.surface,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
    ),
    listTileTheme: ListTileThemeData(iconColor: p.ink2, minVerticalPadding: 10, shape: r16),
    progressIndicatorTheme:
        ProgressIndicatorThemeData(color: primary, linearTrackColor: p.surface3, circularTrackColor: p.surface3),
    chipTheme: base.chipTheme.copyWith(
      backgroundColor: p.surface,
      selectedColor: p.soft(Tone.klass),
      side: BorderSide(color: p.line),
      shape: const StadiumBorder(),
      labelStyle: TextStyle(fontFamily: flowFont, color: p.ink2, fontWeight: FontWeight.w600, fontSize: 13),
    ),
    popupMenuTheme: PopupMenuThemeData(
      color: p.surface,
      surfaceTintColor: Colors.transparent,
      shape: r16,
      textStyle: TextStyle(fontFamily: flowFont, fontSize: 14.5, fontWeight: FontWeight.w600, color: p.ink),
    ),
    tooltipTheme: TooltipThemeData(
      decoration: BoxDecoration(color: Brand.navy, borderRadius: BorderRadius.circular(8)),
      textStyle: const TextStyle(fontFamily: flowFont, color: Colors.white, fontSize: 12.5),
    ),
    expansionTileTheme: ExpansionTileThemeData(shape: r16, collapsedShape: r16),
    badgeTheme: BadgeThemeData(backgroundColor: p.base(Tone.alert), textColor: Colors.white),
  );
}
