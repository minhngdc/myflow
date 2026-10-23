// Chạy toàn bộ app với SQLite thật (sqflite_common_ffi) và dữ liệu mẫu, mở từng màn để bắt lỗi dựng giao diện
// (tràn chỗ, constraint vô hạn, ném lỗi lúc build). Không thay cho chạy thử trên điện thoại.
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:myflow/features/calendar/calendar_screen.dart';
import 'package:myflow/features/calendar/week_card_screen.dart';
import 'package:myflow/features/groups/groups_screen.dart';
import 'package:myflow/features/today/today_screen.dart';
import 'package:myflow/app.dart';
import 'package:myflow/core/theme.dart';
import 'package:myflow/data/app_data.dart';
import 'package:myflow/data/db.dart';
import 'package:myflow/data/repo.dart';
import 'package:myflow/data/seed.dart';
import 'package:myflow/features/calendar/courses_screen.dart';
import 'package:myflow/features/calendar/event_detail_screen.dart';
import 'package:myflow/features/change/change_screen.dart';
import 'package:myflow/features/groups/ask_answer_screen.dart';
import 'package:myflow/features/groups/ask_create_screen.dart';
import 'package:myflow/features/groups/ask_result_screen.dart';
import 'package:myflow/features/groups/my_code_screen.dart';
import 'package:myflow/features/groups/quick_ask_screen.dart';
import 'package:myflow/features/groups/swap_screen.dart';
import 'package:myflow/features/groups/team_detail_screen.dart';
import 'package:myflow/features/memory/streak_sheet.dart';
import 'package:myflow/features/onboarding/onboarding_screen.dart';
import 'package:myflow/features/phonecal/phone_calendar_screen.dart';
import 'package:myflow/features/review/review_screen.dart';
import 'package:myflow/features/review/source_viewer_screen.dart';
import 'package:myflow/features/review/sources_screen.dart';
import 'package:myflow/features/settings/ocr_check_screen.dart';
import 'package:myflow/features/settings/privacy_screen.dart';
import 'package:myflow/features/settings/settings_screen.dart';
import 'package:myflow/features/settings/widget_preview_screen.dart';
import 'package:myflow/domain/ask_protocol.dart';
import 'package:myflow/domain/models.dart';
import 'package:myflow/state/providers.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

void main() {
  late Repo repo;
  late AppData data;
  late List<SourceDoc> sources;

  setUpAll(() async {
    // Dùng font thật để đo bề rộng chữ như trên máy (font mặc định của test rộng gấp đôi).
    Future<void> loadFont(String family, List<String> files) async {
      final font = FontLoader(family);
      for (final f in files) {
        font.addFont(File('assets/fonts/$f.ttf').readAsBytes().then((b) => ByteData.sublistView(b)));
      }
      await font.load();
    }

    await loadFont(flowFont, ['Manrope-500', 'Manrope-600', 'Manrope-700', 'Manrope-800']);
    await loadFont(flowBodyFont, ['NunitoSans-400', 'NunitoSans-600']);
    sqfliteFfiInit();
    databaseFactory = databaseFactoryFfi;
    final dir = await Directory.systemTemp.createTemp('myflow_test');
    await databaseFactory.setDatabasesPath(dir.path);
    repo = Repo(await AppDb.open());
    await seedIfNeeded(repo, force: true);
    await repo.setSetting('onboarded', '1');
    data = await repo.loadAll();
    sources = await repo.sources();
  });

  Future<void> settle(WidgetTester tester) async {
    for (var i = 0; i < 6; i++) {
      await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 40)));
      await tester.pump(const Duration(milliseconds: 50));
    }
  }

  Future<void> show(WidgetTester tester, Widget screen, [String name = '']) async {
    tester.view.physicalSize = const Size(1080, 2340);
    tester.view.devicePixelRatio = 2.75;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.pumpWidget(ProviderScope(
      overrides: [
        repoProvider.overrideWith((ref) async => repo),
        appDataProvider.overrideWith((ref) async => data),
      ],
      child: MaterialApp(theme: buildTheme(Brightness.light), home: screen),
    ));
    await settle(tester);
  }

  testWidgets('khung chính: 3 tab, nút Chụp, Hộp duyệt và drawer dựng không lỗi', (tester) async {
    tester.view.physicalSize = const Size(1080, 2340);
    tester.view.devicePixelRatio = 2.75;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.pumpWidget(ProviderScope(
      overrides: [repoProvider.overrideWith((ref) async => repo)],
      child: const MyFlowApp(showSplash: false),
    ));
    await settle(tester);
    expect(find.byIcon(LucideIcons.inbox), findsWidgets);
    expect(find.byIcon(LucideIcons.camera), findsWidgets);
    for (final tab in [1, 2, 0]) {
      await tester.tap(find.byKey(ValueKey('nav-$tab')));
      await settle(tester);
      expect(tester.takeException(), isNull, reason: 'tab $tab');
    }
    await tester.tap(find.byTooltip('Mở menu'));
    await settle(tester);
    expect(find.text('Dán tin đổi lịch'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('nút Chụp mở bảng Thêm vào lịch', (tester) async {
    tester.view.physicalSize = const Size(1080, 2340);
    tester.view.devicePixelRatio = 2.75;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.pumpWidget(ProviderScope(
      overrides: [repoProvider.overrideWith((ref) async => repo)],
      child: const MyFlowApp(showSplash: false),
    ));
    await settle(tester);
    await tester.tap(find.byKey(const ValueKey('nav-capture')));
    await settle(tester);
    expect(find.text('Thêm vào lịch'), findsOneWidget);
    expect(find.text('Chụp ảnh'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('lần đầu mở app: onboarding 3 trang, nhập tên, chọn bạn đồng hành rồi vào app', (tester) async {
    await tester.runAsync(() => repo.setSetting('onboarded', ''));
    addTearDown(() => tester.runAsync(() => repo.setSetting('onboarded', '1')));
    tester.view.physicalSize = const Size(1080, 2340);
    tester.view.devicePixelRatio = 2.75;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.pumpWidget(ProviderScope(
      overrides: [repoProvider.overrideWith((ref) async => repo)],
      child: const MyFlowApp(showSplash: false),
    ));
    await settle(tester);
    expect(find.text('Lịch nằm trong ảnh và tin nhắn'), findsOneWidget);
    await tester.tap(find.text('Tiếp'));
    await settle(tester);
    expect(find.text('Ba quyền, nói rõ từng cái'), findsOneWidget);
    await tester.enterText(find.byType(TextField).first, 'An');
    await tester.pump();
    await tester.tap(find.text('Tiếp'));
    await settle(tester);
    expect(find.text('Chọn bạn đồng hành'), findsOneWidget);
    await tester.tap(find.text('Cún vàng'));
    await tester.pump();
    await tester.tap(find.text('Để sau'));
    await settle(tester);
    await settle(tester);
    expect(tester.takeException(), isNull);
    final st = (await tester.runAsync(() => repo.settings()))!;
    expect(st['my_name'], 'An');
    expect(st['onboarded'], '1');
    expect(st['avatar_species'], 'dog');
    await tester.runAsync(() => repo.setSetting('my_name', 'Minh'));
    await tester.runAsync(() => repo.setSetting('avatar_species', 'cat'));
  });

  testWidgets('màn chào chạy hết hoạt ảnh rồi vào app', (tester) async {
    await tester.pumpWidget(ProviderScope(
      overrides: [repoProvider.overrideWith((ref) async => repo)],
      child: const MyFlowApp(),
    ));
    expect(find.text('Không nhập, chụp là xếp.'), findsOneWidget);
    await tester.pump(const Duration(milliseconds: 1600));
    await settle(tester);
    expect(find.byKey(const ValueKey('nav-0')), findsOneWidget);
  });

  testWidgets('bảng streak dựng không lỗi', (tester) async {
    await show(
        tester,
        Scaffold(
          body: Builder(
              builder: (context) => Center(
                  child: TextButton(onPressed: () => showStreakSheet(context), child: const Text('Mở streak')))),
        ));
    await tester.tap(find.text('Mở streak'));
    await settle(tester);
    expect(find.text('Hai streak của bạn'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  // Mỗi màn một test: lỗi dựng giao diện (tràn chỗ, ném lỗi) làm test đó đỏ và in đủ chi tiết.
  final screens = <String, Widget Function()>{
    'Hộp duyệt': () => const ReviewScreen(),
    'Ảnh gốc đã lưu': () => const SourcesScreen(),
    'Bảng ca': () => SourceViewerScreen(sourceId: sources.firstWhere((s) => s.docType == 'shift').id, shiftMode: true),
    'Ảnh TKB': () => SourceViewerScreen(
        sourceId: sources.firstWhere((s) => s.docType == 'timetable').id, highlightBox: const [100, 260, 300, 320]),
    'Đối chiếu thay đổi': () => const ChangeScreen(
        initialText:
            'Kinh tế lượng: buổi thứ 5 tuần này chuyển sang phòng B2-402. Thứ 5 tuần sau lớp nghỉ, học bù CN tuần sau tiết 1-3 phòng N2-201.'),
    'Môn học': () => const CoursesScreen(),
    'Chi tiết buổi': () => EventDetailScreen(eventId: data.events.firstWhere((e) => e.title == 'Kinh tế lượng').id),
    'Chi tiết hạn nộp': () => EventDetailScreen(eventId: data.events.firstWhere((e) => e.kind == EventKind.deadline).id),
    'Chi tiết buổi hẹn đã qua': () => EventDetailScreen(eventId: data.events.firstWhere((e) => e.title == 'Cà phê họp lớp').id),
    'Chi tiết giỗ (âm lịch)': () => EventDetailScreen(eventId: data.events.firstWhere((e) => e.lunar).id),
    'Chi tiết nhóm': () => TeamDetailScreen(teamId: _team(data).id),
    'Chi tiết Hội bạn cấp 3': () => TeamDetailScreen(teamId: data.teams.firstWhere((t) => t.name == 'Hội bạn cấp 3').id),
    'Hỏi giờ': () => AskCreateScreen(teamId: _team(data).id),
    'Trả lời Hỏi giờ': () => AskAnswerScreen(invite: AskProtocol.decodeInvite(data.inboxInvites.first)!, from: 'Lan'),
    'Giờ rảnh và mức chia sẻ': () => MyCodeScreen(teamId: _team(data).id),
    'Hỏi nhanh': () => const QuickAskScreen(),
    'Nhờ thay một buổi': () => const SwapScreen(),
    'Thẻ lịch tuần': () => const WeekCardScreen(),
    'Kiểm tra OCR': () => const OcrCheckScreen(),
    'Lịch điện thoại': () => const PhoneCalendarScreen(),
    'Cài đặt': () => const SettingsScreen(),
    for (final sec in SettingsSection.values) 'Cài đặt · ${sec.name}': () => SettingsScreen(section: sec),
    'Hôm nay': () => const Scaffold(body: TodayScreen()),
    'Nhóm': () => const Scaffold(body: GroupsScreen()),
    'Lịch': () => const Scaffold(body: CalendarScreen()),
    'Quyền riêng tư': () => const PrivacyScreen(),
    'Widget': () => const WidgetPreviewScreen(),
    'Onboarding': () => const OnboardingScreen(replay: true),
  };
  for (final e in screens.entries) {
    testWidgets('màn ${e.key} dựng không lỗi', (tester) => show(tester, e.value()));
  }

  for (final v in CalView.values) {
    testWidgets('lịch ${v.name} dựng không lỗi', (tester) async {
      await show(tester, const Scaffold(body: CalendarScreen()));
      await tester.tap(find.text(const ['Tuần', 'Ngày', 'Tháng', 'Lịch trình'][v.index]));
      await settle(tester);
      if (v == CalView.agenda) expect(find.textContaining('giờ thức'), findsWidgets);
      if (v == CalView.week || v == CalView.day) {
        await tester.tap(find.textContaining('0:00–6:00'));
        await settle(tester);
      }
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets('Hỏi giờ: tạo lời hỏi, thành viên mẫu trả lời, kết quả có khung đông nhất', (tester) async {
    final team = data.teams.firstWhere((t) => t.name == 'Nhóm Marketing');
    final now = DateTime.now();
    final start = DateTime(now.year, now.month, now.day + 1, 19, 30);
    final invite = AskInvite(
      id: 'ask-test',
      title: 'Họp thử',
      slots: [TimeRange(start, start.add(const Duration(minutes: 90)))],
      expires: now.add(const Duration(hours: 24)),
    );
    await tester.runAsync(() => repo
        .insertAsk(AskRecord(id: invite.id, teamId: team.id, code: AskProtocol.encodeInvite(invite), createdAt: now)));
    data = (await tester.runAsync(() => repo.loadAll()))!;
    await show(tester, AskResultScreen(askId: invite.id));
    expect(find.text('Họp thử'), findsOneWidget);
    await tester.tap(find.text('Thành viên mẫu trả lời'));
    await settle(tester);
    expect(tester.takeException(), isNull);
  });
}

Team _team(AppData data) => data.teams.firstWhere((t) => t.name == 'Nhóm Marketing');
