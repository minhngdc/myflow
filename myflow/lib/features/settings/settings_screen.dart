import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../core/app_icons.dart';

import '../../core/profile.dart';
import '../../core/theme.dart';
import '../../core/time_utils.dart';
import '../../data/app_data.dart';
import '../../data/seed.dart';
import '../../domain/models.dart';
import '../../domain/period_table.dart';
import '../../domain/shift_parser.dart';
import '../../services/device_calendar_service.dart';
import '../../state/providers.dart';
import '../groups/team_detail_screen.dart';
import '../phonecal/phone_calendar_screen.dart';
import '../widgets/ui.dart';
import 'privacy_screen.dart';
import 'widget_preview_screen.dart';

String _hm(int m) => '${two(m ~/ 60)}:${two(m % 60)}';

/// Cài đặt & quyền riêng tư (F3, F4, B3, B4, C3): hồ sơ, bảng giờ tiết, cơ sở và giờ di chuyển, mã ca,
/// nhắc, mã đã phát, quyền, xoá dữ liệu. Mỗi lần chia sẻ là một lần đồng ý rõ, có hạn và thu hồi được.
class SettingsScreen extends ConsumerStatefulWidget {
  const SettingsScreen({super.key, this.focusShiftCodes = false});
  final bool focusShiftCodes;

  @override
  ConsumerState<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends ConsumerState<SettingsScreen> {
  final _name = TextEditingController();
  final _shiftKey = GlobalKey();
  bool _loaded = false;
  bool _wipe = false;
  bool? _calPermission;

  @override
  void initState() {
    super.initState();
    DeviceCalendarService().hasPermission().then((v) {
      if (mounted) setState(() => _calPermission = v);
    }).catchError((Object _) {
      if (mounted) setState(() => _calPermission = false);
    });
  }

  @override
  void dispose() {
    _name.dispose();
    super.dispose();
  }

  Future<void> _save(String key, String value, {bool toast = false}) async {
    final repo = await ref.read(repoProvider.future);
    await repo.setSetting(key, value);
    ref.invalidate(appDataProvider);
    if (toast && mounted) showFlowSnack(context, 'Đã lưu');
  }

  Future<int?> _pickTime(int minutes) async {
    final t = await showTimePicker(context: context, initialTime: TimeOfDay(hour: minutes ~/ 60, minute: minutes % 60));
    return t == null ? null : t.hour * 60 + t.minute;
  }

  @override
  Widget build(BuildContext context) {
    final async = ref.watch(appDataProvider);
    return Scaffold(
      appBar: AppBar(title: const Text('Cài đặt & riêng tư')),
      body: async.when(
        loading: () => const LoadingView(),
        error: (e, _) => ErrorView(e),
        data: (data) {
          if (!_loaded) {
            _name.text = data.settings['my_name'] ?? '';
            _loaded = true;
            if (widget.focusShiftCodes) {
              WidgetsBinding.instance.addPostFrameCallback((_) {
                final c = _shiftKey.currentContext;
                if (c != null) Scrollable.ensureVisible(c, duration: const Duration(milliseconds: 300));
              });
            }
          }
          return ListView(
            padding: const EdgeInsets.fromLTRB(16, 4, 16, 40),
            children: [
              ..._profile(context, data),
              ..._appearance(context, data),
              ..._periods(context, data),
              ..._campus(context, data),
              ..._shiftCodes(context, data),
              ..._reminders(context, data),
              ..._sources(context, data),
              ..._codes(context, data),
              ..._permissions(context),
              ..._dataSection(context, data),
            ],
          );
        },
      ),
    );
  }

<<<<<<< Updated upstream
  // ---- Hồ sơ ----
  List<Widget> _profile(BuildContext context, AppData data) {
    final p = context.flow;
    final cur = Profile.of(data.profile);
    return [
      const SectionHeader('Hồ sơ · F3', first: true),
      GridView.count(
        crossAxisCount: 2,
        shrinkWrap: true,
        physics: const NeverScrollableScrollPhysics(),
        mainAxisSpacing: 8,
        crossAxisSpacing: 8,
        childAspectRatio: 2.9,
        children: [
          for (final pr in Profile.all)
            Material(
              color: pr.id == cur.id ? p.soft(Tone.klass) : p.surface,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(16),
                side: BorderSide(color: pr.id == cur.id ? p.base(Tone.klass) : p.line, width: pr.id == cur.id ? 2 : 1),
              ),
              child: InkWell(
                borderRadius: BorderRadius.circular(16),
                onTap: () => _save('profile', pr.id),
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 10),
                  child: Row(children: [
                    Icon(pr.icon, color: pr.id == cur.id ? p.strong(Tone.klass) : p.ink3),
                    const SizedBox(width: 8),
                    Expanded(child: Text(pr.label, style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 13))),
                  ]),
=======
  // ---- Trang chính ----
  List<Widget> _main(BuildContext context, AppData data) {
    final mode = data.settings['theme'] ?? 'system';
    Widget row(IconData icon, Tone tone, String title, {String? sub, Widget? trailing, VoidCallback? onTap}) => ListRow(
          lead: LeadIcon(icon, tone: tone, size: 34),
          title: title,
          subtitle: sub,
          trailing: trailing,
          chevron: onTap != null && trailing == null,
          onTap: onTap,
          dense: true,
        );
    Widget tog(String key, String title, String sub) => row(AppIcons.bell, Tone.deadline, title,
        sub: sub, trailing: Switch(value: data.flag(key), onChanged: (v) => _save(key, v ? '1' : '0')));
    final auth = ref.watch(authProvider);
    return [
      FlowCard(
        padding: const EdgeInsets.fromLTRB(14, 12, 12, 12),
        onTap: () => pushScreen(context, auth.signedIn ? const AccountScreen() : const AuthScreen(pushed: true)),
        child: Row(children: [
          const KitIcon('notification', size: 40),
          const SizedBox(width: 12),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(auth.signedIn ? (auth.user?.fullName ?? 'Tài khoản MyFlow') : 'Đăng nhập hoặc đăng ký',
                  style: context.text.titleSmall?.copyWith(fontWeight: FontWeight.w800)),
              Muted(
                  auth.signedIn
                      ? '${auth.user?.email ?? ''} · ${!auth.canSync ? 'phiên hết hạn' : (data.settings['sync_on'] == '1' ? 'đang đồng bộ' : 'chưa bật đồng bộ')}'
                      : 'Sao lưu, đồng bộ giữa các máy, nhóm online',
                  size: 12.5),
            ]),
          ),
          Icon(AppIcons.chevronRight, size: 18, color: context.flow.ink3),
        ]),
      ),
      FlowCard(
        child: Row(children: [
          Semantics(
            button: true,
            label: 'Đổi ảnh đại diện',
            child: GestureDetector(
              onTap: () => pushScreen(context, const CompanionScreen()),
              child: Stack(clipBehavior: Clip.none, children: [
                const ProfileAvatar(size: 54),
                Positioned(
                  right: -2,
                  bottom: -2,
                  child: Container(
                    width: 22,
                    height: 22,
                    decoration: BoxDecoration(
                        color: context.flow.base(Tone.klass),
                        shape: BoxShape.circle,
                        border: Border.all(color: context.flow.surface, width: 2)),
                    child: Icon(AppIcons.pencil, size: 11, color: context.flow.onAccent),
                  ),
                ),
              ]),
            ),
          ),
          const SizedBox(width: 14),
          Expanded(
            child: TextField(
              controller: _name,
              textCapitalization: TextCapitalization.words,
              decoration: InputDecoration(
                labelText: 'Tên hiện với nhóm',
                helperText: 'Chỉ dùng khi bạn trả lời Hỏi giờ có tên',
                suffixIcon: IconButton(
                  tooltip: 'Lưu tên',
                  icon: const Icon(AppIcons.check),
                  onPressed: () => _save('my_name', _name.text.trim(), toast: true),
>>>>>>> Stashed changes
                ),
              ),
            ),
        ],
      ),
      const SizedBox(height: 8),
      FlowCard(
        child: KvList([
          ('Nguồn mặc định', cur.defaultSource),
          ('Từ ngữ', cur.terms),
          ('Trụ hiện ra', cur.pillars),
        ]),
      ),
<<<<<<< Updated upstream
      TextField(
        controller: _name,
        decoration: InputDecoration(
          labelText: 'Tên hiện khi trả lời nhóm',
          suffixIcon: IconButton(
            tooltip: 'Lưu tên',
            icon: const Icon(LucideIcons.check),
            onPressed: () => _save('my_name', _name.text.trim(), toast: true),
          ),
        ),
        onSubmitted: (v) => _save('my_name', v.trim(), toast: true),
      ),
=======
      const SectionHeader('Giờ tiết hoặc giờ ca · tuỳ chọn', first: true),
      ListGroup(inset: 60, children: [
        row(AppIcons.listOrdered, Tone.klass, 'Bảng giờ tiết',
            sub: '${data.periods.periods.length} tiết · nhập tay, sửa được',
            onTap: () => _open(SettingsSection.periods)),
        row(AppIcons.table, Tone.shift, 'Bảng mã ca',
            sub: '${data.shiftCodes.codes.keys.join(', ')} · đổi mã ca trong ảnh sang giờ',
            onTap: () => _open(SettingsSection.shift)),
        row(AppIcons.handshake, Tone.group, 'Giờ nhận hẹn',
            sub: '${hmMin(data.meetFrom)}–${hmMin(data.meetTo)} · app chỉ gợi ý và tự trả lời “được” trong giờ này',
            onTap: () => _editMeetWindow(data)),
      ]),
      const SectionHeader('Nhắc'),
      ListGroup(inset: 60, children: [
        tog('rem_class', 'Trước giờ học', '30 phút trước'),
        tog('rem_exam', 'Trước giờ thi', '1 ngày và 60 phút trước'),
        tog('rem_shift', 'Trước ca làm', '45 phút trước'),
        tog('rem_meet', 'Trước buổi hẹn, sự kiện', '45 phút trước'),
        tog('rem_deadline', 'Trước hạn của việc', '1 ngày và 3 giờ trước, hoặc mốc bạn đặt cho từng việc'),
        tog('rem_room', 'Khi đổi phòng', 'Báo ngay khi có thay đổi'),
        row(AppIcons.bellRing, Tone.alert, 'Nhắc kiên trì cho giờ thi, ca làm',
            sub: 'Chuông lặp đến khi bấm “Đã thấy”',
            trailing: Switch(value: data.flag('rem_insist'), onChanged: (v) => _save('rem_insist', v ? '1' : '0'))),
        row(AppIcons.sunrise, Tone.klass, 'Bản tin sáng',
            sub: data.settings['brief'] == '1'
                ? 'Lúc ${hmMin(int.tryParse(data.settings['brief_at'] ?? '') ?? 420)} · hôm nay có gì, gì vừa đổi'
                : 'Tắt sẵn · một thông báo mỗi sáng',
            onTap: data.settings['brief'] == '1'
                ? () async {
                    final v =
                        await _pickTime(int.tryParse(data.settings['brief_at'] ?? '') ?? 420, help: 'Giờ bản tin sáng');
                    if (v != null) await _save('brief_at', '$v');
                  }
                : null,
            trailing: Switch(value: data.settings['brief'] == '1', onChanged: (v) => _save('brief', v ? '1' : '0'))),
      ]),
      const SectionHeader('Lịch và nhắc'),
      ListGroup(inset: 60, children: [
        row(AppIcons.timer, Tone.deadline, 'Khoảng đệm giữa hai lịch',
            sub: data.gapMinutes == 0
                ? 'Tắt'
                : '${data.gapMinutes} phút · cảnh báo nhẹ khi hai buổi sát nhau, không tự dời',
            onTap: () => _pickGap(data)),
      ]),
      const SectionHeader('Giao diện và bạn đồng hành'),
      ListGroup(inset: 60, children: [
        ListRow(
          lead: const KitIcon('settings', size: 36),
          title: 'Giao diện toàn app',
          subtitle: '${mode == 'dark' ? 'Tối' : (mode == 'light' ? 'Sáng' : 'Theo máy')} · '
              'hình nền ${wallpaperName(data.wallpaper).toLowerCase()}',
          chevron: true,
          dense: true,
          onTap: () => pushScreen(context, const AppearanceScreen()),
        ),
        ListRow(
          lead: KitImage(Kit.portrait(data.avatarSpecies), width: 38, height: 38),
          title: 'Bạn đồng hành và Nền nhà',
          subtitle: data.mascot
              ? '${Kit.speciesNames[data.avatarSpecies]} · ${Kit.homeName(data.homeBgId)}'
              : 'Đang ẩn nhân vật',
          chevron: true,
          dense: true,
          onTap: () => pushScreen(context, const CompanionScreen()),
        ),
      ]),
      const SectionHeader('Vào lịch'),
      ListGroup(inset: 60, children: [
        row(AppIcons.smartphone, Tone.klass, 'Lịch điện thoại',
            sub: data.deviceCalendarIds.isEmpty
                ? 'Chưa bật · chỉ đọc giờ bận'
                : '${data.deviceCalendarIds.length} lịch · chỉ đọc giờ bận',
            onTap: () => pushScreen(context, const PhoneCalendarScreen())),
        row(AppIcons.checkCheck, Tone.suggest, 'Tự ghi mục rất chắc',
            sub: 'Chỉ mục từ 0,90 và không trùng lịch. Mục khác vẫn vào hộp duyệt',
            trailing: Switch(
                value: data.settings['auto_accept'] == '1', onChanged: (v) => _save('auto_accept', v ? '1' : '0'))),
        row(AppIcons.layoutPanelTop, Tone.deadline, 'Widget màn hình chính',
            sub: 'Khung cảnh, sự kiện kế tiếp, nút Chụp và Nói',
            onTap: () => pushScreen(context, const WidgetPreviewScreen())),
        row(AppIcons.mic, Tone.group, 'Nói nhanh qua dịch vụ của Google',
            sub: data.settings['voice_cloud'] == '1'
                ? 'Đang cho phép khi máy không có gói tiếng Việt ngoại tuyến'
                : 'Tắt: chỉ nhận giọng trên máy; nếu không được, app hỏi trước',
            trailing: Switch(
                value: data.settings['voice_cloud'] == '1', onChanged: (v) => _save('voice_cloud', v ? '1' : '0'))),
      ]),
      const SectionHeader('Riêng tư và dữ liệu'),
      ListGroup(inset: 60, children: [
        row(AppIcons.shieldCheck, Tone.suggest, 'Quyền riêng tư',
            sub: 'Dữ liệu nào ở đâu, gửi gì đi', onTap: () => pushScreen(context, const PrivacyScreen())),
        row(AppIcons.qrCode, Tone.group, 'Mã đã phát',
            sub: 'Xem hạn dùng, thu hồi', onTap: () => _open(SettingsSection.codes)),
        row(AppIcons.keySquare, Tone.neutral, 'Quyền của app', onTap: () => _open(SettingsSection.permissions)),
        row(AppIcons.database, Tone.neutral, 'Dữ liệu trên máy',
            sub: 'Dữ liệu mẫu, kiểm tra OCR, xoá', onTap: () => _open(SettingsSection.data)),
        row(AppIcons.flag, Tone.neutral, 'Xem lại phần giới thiệu',
            onTap: () => pushScreen(context, const OnboardingScreen(replay: true))),
      ]),
      const SizedBox(height: 22),
      Center(child: Image.asset('assets/images/logo_word.png', height: 22, excludeFromSemantics: true)),
      const SizedBox(height: 6),
      const Center(child: Muted('Chụp là xếp · chạy trên máy, không cần mạng', size: 12)),
>>>>>>> Stashed changes
    ];
  }

  List<Widget> _appearance(BuildContext context, AppData data) {
    final mode = data.settings['theme'] ?? 'system';
    return [
      const SectionHeader('Giao diện'),
      FlowSegmented<String>(
        values: const ['system', 'light', 'dark'],
        labels: const ['Hệ thống', 'Sáng', 'Tối'],
        selected: mode,
        onChanged: (v) => _save('theme', v),
      ),
    ];
  }

  // ---- Bảng giờ tiết ----
  List<Widget> _periods(BuildContext context, AppData data) {
    final list = data.periods.periods.map((e) => [...e]).toList();
    Future<void> save(List<List<int>> l) => _save('periods', PeriodTable(l).encode());
    final p = context.flow;
    return [
      const SectionHeader('Bảng giờ tiết (sửa được)'),
      const Muted('Giờ tiết khác nhau giữa các trường. Chạm vào giờ để sửa.', size: 12),
      const SizedBox(height: 8),
      Container(
        decoration:
            BoxDecoration(color: p.surface, borderRadius: BorderRadius.circular(16), border: Border.all(color: p.line)),
        child: Column(children: [
          _tableHead(context, const ['Tiết', 'Bắt đầu', 'Kết thúc', '']),
          for (var i = 0; i < list.length; i++)
            _tableRow(context, [
              Text('${i + 1}', style: const TextStyle(fontWeight: FontWeight.w600)),
              _timeButton(list[i][0], () async {
                final v = await _pickTime(list[i][0]);
                if (v == null) return;
                list[i][0] = v;
                if (list[i][1] <= v) list[i][1] = v + 45;
                await save(list);
              }),
              _timeButton(list[i][1], () async {
                final v = await _pickTime(list[i][1]);
                if (v == null || v <= list[i][0]) return;
                list[i][1] = v;
                await save(list);
              }),
              IconButton(
                tooltip: 'Bỏ tiết',
                icon: Icon(AppIcons.x, size: 18, color: p.ink3),
                onPressed: list.length <= 1
                    ? null
                    : () {
                        list.removeAt(i);
                        save(list);
                      },
              ),
            ]),
        ]),
      ),
      Wrap(spacing: 8, children: [
        TextButton.icon(
          onPressed: () {
            final last = list.isEmpty ? 7 * 60 : list.last[1];
            list.add([last + 5, last + 50]);
            save(list);
          },
          icon: const Icon(AppIcons.plus),
          label: const Text('Thêm tiết'),
        ),
        TextButton(onPressed: () => save(uehPeriods), child: const Text('Mẫu UEH')),
        TextButton(onPressed: () => save(PeriodTable.defaults().periods), child: const Text('Mẫu 50 phút')),
      ]),
    ];
  }

  // ---- Cơ sở và giờ di chuyển ----
  List<Widget> _campus(BuildContext context, AppData data) {
    final prefixes = data.campusPrefixes.entries.toList();
    final travel = data.travelTimes.entries.toList();
    final p = context.flow;
    Future<void> savePrefixes(List<MapEntry<String, String>> l) => _save(
        'campuses', l.where((e) => e.key.isNotEmpty && e.value.isNotEmpty).map((e) => '${e.key}:${e.value}').join(','));
    Future<void> saveTravel(List<MapEntry<String, int>> l) =>
        _save('travel', l.where((e) => e.key.contains('|')).map((e) => '${e.key}:${e.value}').join(','));
    return [
<<<<<<< Updated upstream
      const SectionHeader('Cơ sở và giờ di chuyển · B4'),
      const Muted(
          'Hai buổi liền nhau ở hai cơ sở khác nhau: MyFlow báo khi khoảng cách ngắn hơn phút đi lại bạn nhập cộng 10 phút đệm. '
          'Không dùng bản đồ, bạn tự nhập.',
          size: 12),
=======
      const SizedBox(height: 4),
      const Muted('Một nhân vật duy nhất đi cùng bạn. Không cần nuôi, không bị phạt, không có gì để mất.', size: 13),
      const SizedBox(height: 12),
      FlowCard(
        child: CompanionPicker(
          species: data.avatarSpecies,
          home: data.homeBgId,
          onSpecies: (v) => _save('avatar_species', v),
          onHome: (v) => _save('home_bg', v),
        ),
      ),
      ListGroup(children: [
        SwitchListTile(
          value: data.mascot,
          secondary: const LeadIcon(AppIcons.smile, tone: Tone.deadline, size: 34),
          title: const Text('Hiện avatar', style: TextStyle(fontWeight: FontWeight.w700)),
          subtitle: const Text('Tắt thì chỉ còn chữ'),
          onChanged: (v) => _save('mascot', v ? '1' : '0'),
        ),
      ]),
>>>>>>> Stashed changes
      const SizedBox(height: 8),
      Container(
        decoration:
            BoxDecoration(color: p.surface, borderRadius: BorderRadius.circular(16), border: Border.all(color: p.line)),
        child: Column(children: [
          _tableHead(context, const ['Mã phòng bắt đầu bằng', 'Thuộc cơ sở', '']),
          for (var i = 0; i < prefixes.length; i++)
            _tableRow(context, [
              Text(prefixes[i].key, style: const TextStyle(fontFamily: 'monospace')),
              Text(prefixes[i].value, style: const TextStyle(fontWeight: FontWeight.w600)),
              IconButton(
                icon: Icon(LucideIcons.x, size: 18, color: p.ink3),
                onPressed: () => savePrefixes([...prefixes]..removeAt(i)),
              ),
            ], flex: const [
              3,
              2,
              1
            ]),
        ]),
      ),
      TextButton.icon(
        onPressed: () async {
          final r = await _twoFields(context, 'Thêm tiền tố phòng', 'Tiền tố (ví dụ B1)', 'Cơ sở (ví dụ B)');
          if (r != null) await savePrefixes([...prefixes, MapEntry(r.$1.toUpperCase(), r.$2.toUpperCase())]);
        },
        icon: const Icon(LucideIcons.plus),
        label: const Text('Thêm tiền tố'),
      ),
      Container(
        decoration:
            BoxDecoration(color: p.surface, borderRadius: BorderRadius.circular(16), border: Border.all(color: p.line)),
        child: Column(children: [
          _tableHead(context, const ['Từ ↔ đến', 'Phút', '']),
          for (var i = 0; i < travel.length; i++)
            _tableRow(context, [
              Text(travel[i].key.replaceAll('|', ' ↔ '), style: const TextStyle(fontWeight: FontWeight.w600)),
              InkWell(
                onTap: () async {
                  final r = await _number(context, 'Phút đi ${travel[i].key.replaceAll('|', ' ↔ ')}', travel[i].value);
                  if (r != null) {
                    final l = [...travel];
                    l[i] = MapEntry(travel[i].key, r);
                    await saveTravel(l);
                  }
                },
                child: Padding(
                  padding: const EdgeInsets.symmetric(vertical: 8),
                  child: Text('${travel[i].value} phút',
                      style: TextStyle(color: p.strong(Tone.klass), fontWeight: FontWeight.w600)),
                ),
              ),
              IconButton(
                  icon: Icon(LucideIcons.x, size: 18, color: p.ink3),
                  onPressed: () => saveTravel([...travel]..removeAt(i))),
            ], flex: const [
              3,
              2,
              1
            ]),
        ]),
      ),
      TextButton.icon(
        onPressed: () async {
          final r = await _twoFields(context, 'Thêm cặp cơ sở', 'Cơ sở 1 (ví dụ B)', 'Cơ sở 2 (ví dụ N)');
          if (r == null || !context.mounted) return;
          final m = await _number(context, 'Phút đi lại giữa ${r.$1.toUpperCase()} và ${r.$2.toUpperCase()}', 30);
          if (m != null) await saveTravel([...travel, MapEntry('${r.$1.toUpperCase()}|${r.$2.toUpperCase()}', m)]);
        },
        icon: const Icon(LucideIcons.plus),
        label: const Text('Thêm cặp cơ sở'),
      ),
    ];
  }

  // ---- Bảng mã ca ----
  List<Widget> _shiftCodes(BuildContext context, AppData data) {
    final codes = data.shiftCodes.codes.entries.map((e) => MapEntry(e.key, [...e.value])).toList();
    final p = context.flow;
    Future<void> save(List<MapEntry<String, List<int>>> l) =>
        _save('shift_codes', ShiftCodeTable(Map.fromEntries(l)).encode());
    return [
      SectionHeader('Bảng mã ca · A6', key: _shiftKey),
      const Muted('Mã trong ảnh bảng ca (S, C, T…) đổi sang giờ. Nhập một lần.', size: 12),
      const SizedBox(height: 8),
      Container(
        decoration:
            BoxDecoration(color: p.surface, borderRadius: BorderRadius.circular(16), border: Border.all(color: p.line)),
        child: Column(children: [
          _tableHead(context, const ['Mã', 'Bắt đầu', 'Kết thúc', '']),
          for (var i = 0; i < codes.length; i++)
            _tableRow(context, [
              Text(codes[i].key, style: const TextStyle(fontWeight: FontWeight.w700)),
              _timeButton(codes[i].value[0], () async {
                final v = await _pickTime(codes[i].value[0]);
                if (v == null) return;
                codes[i].value[0] = v;
                if (codes[i].value[1] <= v) codes[i].value[1] = v + 240;
                await save(codes);
              }),
              _timeButton(codes[i].value[1], () async {
                final v = await _pickTime(codes[i].value[1]);
                if (v == null || v <= codes[i].value[0]) return;
                codes[i].value[1] = v;
                await save(codes);
              }),
              IconButton(
                  icon: Icon(AppIcons.x, size: 18, color: p.ink3),
                  onPressed: codes.length <= 1 ? null : () => save([...codes]..removeAt(i))),
            ]),
        ]),
      ),
      TextButton.icon(
        onPressed: () async {
          final r = await _twoFields(context, 'Thêm mã ca', 'Mã (ví dụ G)', 'Giờ, ví dụ 10:00-14:00');
          if (r == null) return;
          final t = ShiftCodeTable.decode('${r.$1}=${r.$2.replaceAll(' ', '')}');
          final v = t.codes[r.$1.toUpperCase()];
          if (v == null) {
            if (context.mounted) showFlowSnack(context, 'Giờ chưa đúng dạng 10:00-14:00');
            return;
          }
          await save([...codes, MapEntry(r.$1.toUpperCase(), v)]);
        },
        icon: const Icon(AppIcons.plus),
        label: const Text('Thêm mã ca'),
      ),
    ];
  }

  // ---- Nhắc ----
  List<Widget> _reminders(BuildContext context, AppData data) {
    Widget tog(String key, String title, String sub) => ListRow(
          title: title,
          subtitle: sub,
          trailing: Switch(value: data.flag(key), onChanged: (v) => _save(key, v ? '1' : '0')),
        );
    return [
      const SectionHeader('Nhắc · B3'),
      ListGroup(children: [
        tog('rem_class', 'Trước giờ học', '30 phút trước'),
        tog('rem_exam', 'Trước giờ thi', '1 ngày và 60 phút trước'),
        tog('rem_shift', 'Trước ca làm', '45 phút trước'),
        tog('rem_room', 'Khi đổi phòng', 'Báo ngay, nhắc lại 30 phút trước'),
        tog('rem_task', 'Trước hạn nộp', '1 ngày và 3 giờ trước'),
      ]),
    ];
  }

  // ---- Nguồn dữ liệu ----
  List<Widget> _sources(BuildContext context, AppData data) => [
        const SectionHeader('Nguồn dữ liệu'),
        ListGroup(children: [
          ListRow(
            lead: const LeadIcon(LucideIcons.calendar, tone: Tone.klass),
            title: 'Lịch điện thoại',
            subtitle: data.deviceCalendarIds.isEmpty
                ? 'Chưa bật · chỉ đọc giờ bận'
                : '${data.deviceCalendarIds.length} lịch · chỉ đọc giờ bận',
            chevron: true,
            onTap: () => pushScreen(context, const PhoneCalendarScreen()),
          ),
          ListRow(
            lead: const LeadIcon(LucideIcons.layoutGrid),
            title: 'Widget màn hình chính',
            subtitle: 'Lớp hoặc ca kế tiếp',
            chevron: true,
            onTap: () => pushScreen(context, const WidgetPreviewScreen()),
          ),
          ListRow(
            lead: const LeadIcon(LucideIcons.checkCheck, tone: Tone.group),
            title: 'Tự nhận mục từ 0,8',
            subtitle: 'Mục đạt ngưỡng vào lịch ngay sau khi đọc ảnh; mục thấp hơn luôn vào hộp duyệt',
            trailing: Switch(
                value: data.settings['auto_accept_80'] == '1',
                onChanged: (v) => _save('auto_accept_80', v ? '1' : '0')),
          ),
        ]),
      ];

  // ---- Mã đã phát ----
  List<Widget> _codes(BuildContext context, AppData data) {
    final codes = ref.watch(issuedCodesProvider).value ?? const <IssuedCode>[];
    return [
      const SectionHeader('Mã đã phát · F4'),
      if (codes.isEmpty)
        const Muted('Chưa phát mã lịch nào. Mã trả lời Hỏi giờ chỉ là vài bit, không cần thu hồi.', size: 12)
      else
        ListGroup(children: [
          for (final c in codes.take(8))
            ListRow(
<<<<<<< Updated upstream
              lead: LeadIcon(LucideIcons.qrCode, tone: c.active ? Tone.group : Tone.neutral),
              title: '${shareLevelLabels[c.level] ?? c.level} · ${data.team(c.teamId ?? '')?.name ?? 'không gắn nhóm'}',
=======
              lead: LeadIcon(AppIcons.qrCode, tone: c.active ? Tone.group : Tone.neutral),
              title: '${shareLevelLabel(c.level)} · ${data.team(c.teamId ?? '')?.name ?? 'không gắn nhóm'}',
>>>>>>> Stashed changes
              subtitle: 'Hết hạn ${dm(c.expires)}',
              trailing: c.revoked
                  ? const ToneChip('Đã thu hồi', tone: Tone.alert)
                  : !c.active
                      ? const ToneChip('Hết hạn')
                      : ToneButton(
                          label: 'Thu hồi',
                          tone: Tone.alert,
                          soft: true,
                          small: true,
                          onPressed: () async {
                            final repo = await ref.read(repoProvider.future);
                            await repo.revokeCode(c.code);
                            ref.invalidate(appDataProvider);
                            if (context.mounted) showFlowSnack(context, 'Đã thu hồi mã. Nhóm sẽ thấy “hết hiệu lực”.');
                          },
                        ),
            ),
        ]),
    ];
  }

  // ---- Quyền ----
  List<Widget> _permissions(BuildContext context) => [
        const SectionHeader('Quyền'),
        ListGroup(children: [
          const ListRow(
            lead: LeadIcon(AppIcons.bell),
            title: 'Gửi thông báo',
            subtitle: 'Để nhắc giờ học, thi, ca, đổi phòng',
            trailing: ToneChip('Hỏi khi mở app'),
          ),
          ListRow(
            lead: const LeadIcon(AppIcons.calendarRange),
            title: 'Lịch',
            subtitle: 'Đọc giờ bận, ghi buổi học',
            trailing: _calPermission == true
                ? const ToneChip('Đã cho', tone: Tone.group)
                : ToneChip(_calPermission == null ? '…' : 'Chưa cho'),
            onTap: () => pushScreen(context, const PhoneCalendarScreen()),
          ),
          const ListRow(
            lead: LeadIcon(AppIcons.camera),
            title: 'Camera',
            subtitle: 'Chỉ khi quét QR',
            trailing: ToneChip('Hỏi khi cần'),
          ),
        ]),
        const Padding(
          padding: EdgeInsets.fromLTRB(2, 8, 2, 0),
          child: Muted('Không xin: đọc toàn bộ ảnh, đọc thông báo, vị trí, danh bạ.', size: 12),
        ),
        const SizedBox(height: 8),
        ListGroup(children: [
          ListRow(
            lead: const LeadIcon(AppIcons.shieldCheck, tone: Tone.suggest),
            title: 'Quyền riêng tư',
            subtitle: 'Dữ liệu nào ở đâu, gửi gì đi, xoá thế nào',
            chevron: true,
            onTap: () => pushScreen(context, const PrivacyScreen()),
          ),
        ]),
      ];

  // ---- Dữ liệu ----
  List<Widget> _dataSection(BuildContext context, AppData data) {
    final classes = data.events.where((e) => e.weekly).length;
    return [
      const SectionHeader('Dữ liệu'),
      const Muted('Mọi dữ liệu nằm trong một file SQLite trên máy. Chỉ mã bạn chủ động gửi mới rời máy.', size: 12),
      const SizedBox(height: 8),
      ListGroup(children: [
        ListRow(
          lead: const LeadIcon(AppIcons.rotateCcw),
          title: 'Nạp lại dữ liệu mẫu',
          subtitle: 'Học kỳ mẫu để demo; xoá dữ liệu hiện có',
          onTap: () async {
            if (!await confirmDialog(context, 'Nạp lại dữ liệu mẫu?', message: 'Dữ liệu hiện có sẽ bị xoá.')) return;
            final repo = await ref.read(repoProvider.future);
            await repo.clearAll();
            await seedIfNeeded(repo, force: true);
            ref.invalidate(appDataProvider);
            if (context.mounted) showFlowSnack(context, 'Đã nạp lại học kỳ mẫu.');
          },
        ),
        ListRow(
<<<<<<< Updated upstream
          lead: const LeadIcon(LucideIcons.braces),
          title: 'Chép dữ liệu JSON (gỡ lỗi)',
          subtitle: 'Chỉ dùng khi gửi chẩn đoán; dữ liệu vẫn nằm trên máy',
=======
          lead: const LeadIcon(AppIcons.scanText),
          title: 'Kiểm tra OCR bằng bộ ảnh mẫu',
          subtitle: 'Gate G1: đọc ảnh mẫu trên máy, so với nhãn, xem đúng bao nhiêu',
          chevron: true,
          onTap: () => pushScreen(context, const OcrCheckScreen()),
        ),
        ListRow(
          lead: const LeadIcon(AppIcons.braces),
          title: 'Chép dữ liệu để gửi chẩn đoán',
          subtitle: 'Chép dạng JSON vào bộ nhớ tạm; dữ liệu vẫn nằm trên máy',
>>>>>>> Stashed changes
          onTap: () async {
            final repo = await ref.read(repoProvider.future);
            await Clipboard.setData(ClipboardData(text: await repo.exportJson()));
            if (context.mounted) showFlowSnack(context, 'Đã chép JSON dữ liệu.');
          },
        ),
      ]),
      const SizedBox(height: 12),
      if (!_wipe)
        ToneButton(
          label: 'Xoá toàn bộ dữ liệu trên máy',
          icon: AppIcons.trash2,
          tone: Tone.alert,
          soft: true,
          expand: true,
          onPressed: () => setState(() => _wipe = true),
        )
      else
        FlowCard(
          tone: Tone.alert,
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(
                'Xoá $classes môn lặp, ${data.events.length - classes} buổi khác, ${data.tasks.length} việc, ${data.teams.length} nhóm '
                'và mọi ảnh nguồn?',
                style: const TextStyle(fontWeight: FontWeight.w700)),
            const Muted('Không hoàn tác được.'),
            const SizedBox(height: 10),
            Row(children: [
              Expanded(
                  child: OutlinedButton(onPressed: () => setState(() => _wipe = false), child: const Text('Giữ lại'))),
              const SizedBox(width: 8),
              Expanded(
                child: ToneButton(
                  label: 'Xoá hẳn',
                  tone: Tone.alert,
                  onPressed: () async {
                    final repo = await ref.read(repoProvider.future);
                    await repo.clearAll();
                    await repo.setSetting('seeded', '1');
                    setState(() => _wipe = false);
                    ref.invalidate(appDataProvider);
                    if (context.mounted) showFlowSnack(context, 'Đã xoá mọi bảng trong myflow.db (giữ cài đặt).');
                  },
                ),
              ),
            ]),
          ]),
        ),
      const SizedBox(height: 16),
      const Center(child: Muted('MyFlow 0.1 · chạy không cần mạng · Be Vietnam Pro (OFL)', size: 11)),
    ];
  }

  // ---- Thành phần bảng ----
  Widget _tableHead(BuildContext context, List<String> cols) {
    final p = context.flow;
    return Padding(
      padding: const EdgeInsets.fromLTRB(12, 8, 4, 6),
      child: Row(children: [
        for (var i = 0; i < cols.length; i++)
          Expanded(
            flex: cols.length == 3 ? const [3, 2, 1][i] : (i == cols.length - 1 ? 1 : 2),
            child: Text(cols[i], style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.w600, color: p.ink2)),
          ),
      ]),
    );
  }

  Widget _tableRow(BuildContext context, List<Widget> cells, {List<int>? flex}) {
    final p = context.flow;
    return Container(
      decoration: BoxDecoration(border: Border(top: BorderSide(color: p.line))),
      padding: const EdgeInsets.only(left: 12, right: 4),
      child: Row(children: [
        for (var i = 0; i < cells.length; i++)
          Expanded(
              flex: flex?[i] ?? (i == cells.length - 1 ? 1 : 2),
              child: Align(alignment: Alignment.centerLeft, child: cells[i])),
      ]),
    );
  }

  Widget _timeButton(int minutes, VoidCallback onTap) => InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(8),
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 2),
          child: Text(_hm(minutes),
              style: TextStyle(
                  fontWeight: FontWeight.w600,
                  color: context.flow.strong(Tone.klass),
                  fontFeatures: const [FontFeature.tabularFigures()])),
        ),
      );

  Future<(String, String)?> _twoFields(BuildContext context, String title, String a, String b) async {
    final x = TextEditingController();
    final y = TextEditingController();
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(title),
        content: Column(mainAxisSize: MainAxisSize.min, children: [
          TextField(controller: x, autofocus: true, decoration: InputDecoration(labelText: a)),
          const SizedBox(height: 10),
          TextField(controller: y, decoration: InputDecoration(labelText: b)),
        ]),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Huỷ')),
          FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Thêm')),
        ],
      ),
    );
    if (ok != true || x.text.trim().isEmpty || y.text.trim().isEmpty) return null;
    return (x.text.trim(), y.text.trim());
  }

<<<<<<< Updated upstream
  Future<int?> _number(BuildContext context, String title, int initial) async {
    final c = TextEditingController(text: '$initial');
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(title),
        content: TextField(
            controller: c,
            autofocus: true,
            keyboardType: TextInputType.number,
            decoration: const InputDecoration(suffixText: 'phút')),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Huỷ')),
          FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Lưu')),
        ],
      ),
=======
/// Lưới bảng màu (mục 7): sáu bảng nền và "Theo hình nền máy" (Android 12+).
class PaletteGrid extends StatelessWidget {
  const PaletteGrid({super.key, required this.selected, required this.onPick});
  final String selected;
  final ValueChanged<String> onPick;

  @override
  Widget build(BuildContext context) {
    final p = context.flow;
    final dark = p.isDark;
    Widget tile(String id, String name, Color bg, Color surface, {IconData? icon}) {
      final on = selected == id;
      return Semantics(
        button: true,
        selected: on,
        label: 'Bảng màu $name',
        child: GestureDetector(
          onTap: () => onPick(id),
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 180),
            padding: const EdgeInsets.all(6),
            decoration: BoxDecoration(
              color: p.surface,
              borderRadius: BorderRadius.circular(16),
              border: Border.all(color: on ? p.base(Tone.klass) : p.line, width: on ? 2 : 1),
              boxShadow: on ? p.cardShadow : null,
            ),
            child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
              Container(
                height: 46,
                decoration: BoxDecoration(color: bg, borderRadius: BorderRadius.circular(11)),
                padding: const EdgeInsets.all(6),
                child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                  Container(
                    height: 12,
                    decoration: BoxDecoration(color: surface, borderRadius: BorderRadius.circular(4)),
                    child: icon == null ? null : Icon(icon, size: 10, color: p.ink3),
                  ),
                  const Spacer(),
                  Row(children: [
                    for (final t in const [Tone.klass, Tone.deadline, Tone.group]) ...[
                      Expanded(
                        child: Container(
                            height: 7,
                            decoration: BoxDecoration(color: p.base(t), borderRadius: BorderRadius.circular(3))),
                      ),
                      if (t != Tone.group) const SizedBox(width: 3),
                    ],
                  ]),
                ]),
              ),
              const SizedBox(height: 6),
              Row(mainAxisAlignment: MainAxisAlignment.center, children: [
                if (on) ...[Icon(AppIcons.check, size: 13, color: p.strong(Tone.klass)), const SizedBox(width: 3)],
                Flexible(
                  child: Text(name,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                          fontSize: 12, fontWeight: FontWeight.w700, color: on ? p.strong(Tone.klass) : p.ink2)),
                ),
              ]),
            ]),
          ),
        ),
      );
    }

    final specs = Palettes.all;
    final scale = MediaQuery.textScalerOf(context).scale(1);
    return GridView(
      shrinkWrap: true,
      physics: const NeverScrollableScrollPhysics(),
      gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
          crossAxisCount: 3, mainAxisSpacing: 10, crossAxisSpacing: 10, mainAxisExtent: 76 + 18 * scale),
      children: [
        for (final s in specs)
          tile(s.id, s.name, dark ? s.dark.paper : s.light.paper, dark ? s.dark.surface : s.light.surface),
        tile(Palettes.dynamicId, 'Theo hình nền', p.surface2, p.surface, icon: AppIcons.wallpaper),
      ],
>>>>>>> Stashed changes
    );
    if (ok != true) return null;
    final v = int.tryParse(c.text.trim());
    return (v == null || v < 0) ? null : v;
  }
}
