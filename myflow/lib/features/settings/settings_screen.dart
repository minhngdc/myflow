import 'package:flutter/foundation.dart' show kReleaseMode;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../core/kit.dart';
import '../../core/theme.dart';
import '../../core/time_utils.dart';
import '../../data/app_data.dart';
import '../../data/seed.dart';
import '../../domain/models.dart';
import '../../domain/period_table.dart';
import '../../domain/shift_parser.dart';
import '../../services/device_calendar_service.dart';
import '../../state/account.dart';
import '../../state/providers.dart';
import '../auth/auth_screen.dart';
import '../groups/team_detail_screen.dart';
import '../onboarding/onboarding_screen.dart';
import '../phonecal/phone_calendar_screen.dart';
import '../widgets/mascot.dart';
import '../widgets/scene_view.dart';
import '../widgets/ui.dart';
import '../widgets/wallpaper.dart';
import 'account_screen.dart';
import 'appearance_screen.dart';
import 'companion_screen.dart';
import 'ocr_check_screen.dart';
import 'privacy_screen.dart';
import 'widget_preview_screen.dart';

/// Các trang con của Cài đặt.
enum SettingsSection { periods, shift, memory, codes, permissions, data }

const _sectionTitles = {
  SettingsSection.periods: 'Bảng giờ tiết',
  SettingsSection.shift: 'Bảng mã ca',
  SettingsSection.memory: 'Bạn đồng hành',
  SettingsSection.codes: 'Mã đã phát',
  SettingsSection.permissions: 'Quyền của app',
  SettingsSection.data: 'Dữ liệu trên máy',
};

/// Cài đặt và quyền riêng tư (màn 13): giờ tiết hoặc giờ ca (tuỳ chọn), nhắc (D3), lịch nhớ, mã đã phát (H2),
/// đọc lịch điện thoại (V5), xoá dữ liệu. Mỗi lần chia sẻ là một lần đồng ý rõ, có hạn dùng và thu hồi được.
/// Không có hồ sơ người dùng.
class SettingsScreen extends ConsumerStatefulWidget {
  const SettingsScreen({super.key, this.focusShiftCodes = false, this.section});
  final bool focusShiftCodes;
  final SettingsSection? section;

  @override
  ConsumerState<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends ConsumerState<SettingsScreen> {
  final _name = TextEditingController();
  bool _loaded = false;
  bool _wipe = false;
  bool? _calPermission;

  SettingsSection? get _section =>
      widget.focusShiftCodes ? SettingsSection.shift : widget.section;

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

  Future<int?> _pickTime(int minutes, {String? help}) async {
    final t = await showTimePicker(
        context: context,
        helpText: help,
        initialTime: TimeOfDay(hour: minutes ~/ 60 % 24, minute: minutes % 60));
    return t == null ? null : t.hour * 60 + t.minute;
  }

  void _open(SettingsSection s) =>
      pushScreen(context, SettingsScreen(section: s));

  @override
  Widget build(BuildContext context) {
    final async = ref.watch(appDataProvider);
    final section = _section;
    return Scaffold(
      appBar: AppBar(
          title: Text(section == null ? 'Cài đặt' : _sectionTitles[section]!)),
      body: async.when(
        loading: () => const LoadingView(),
        error: (e, _) => ErrorView(e),
        data: (data) {
          if (!_loaded) {
            _name.text = data.settings['my_name'] ?? '';
            _loaded = true;
          }
          final children = switch (section) {
            null => _main(context, data),
            SettingsSection.periods => _periods(context, data),
            SettingsSection.shift => _shiftCodes(context, data),
            SettingsSection.memory => _memory(context, data),
            SettingsSection.codes => _codes(context, data),
            SettingsSection.permissions => _permissions(context),
            SettingsSection.data => _dataSection(context, data),
          };
          return ListView(
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 40),
              children: children);
        },
      ),
    );
  }

  // ---- Trang chính ----
  List<Widget> _main(BuildContext context, AppData data) {
    final mode = data.settings['theme'] ?? 'system';
    Widget row(IconData icon, Tone tone, String title,
            {String? sub, Widget? trailing, VoidCallback? onTap}) =>
        ListRow(
          lead: LeadIcon(icon, tone: tone, size: 34),
          title: title,
          subtitle: sub,
          trailing: trailing,
          chevron: onTap != null && trailing == null,
          onTap: onTap,
          dense: true,
        );
    Widget tog(String key, String title, String sub) =>
        row(LucideIcons.bell, Tone.deadline, title,
            sub: sub,
            trailing: Switch(
                value: data.flag(key),
                onChanged: (v) => _save(key, v ? '1' : '0')));
    final auth = ref.watch(authProvider);
    return [
      FlowCard(
        padding: const EdgeInsets.fromLTRB(14, 12, 12, 12),
        onTap: () => pushScreen(
            context,
            auth.signedIn
                ? const AccountScreen()
                : const AuthScreen(pushed: true)),
        child: Row(children: [
          const KitIcon('notification', size: 40),
          const SizedBox(width: 12),
          Expanded(
            child:
                Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(
                  auth.signedIn
                      ? (auth.user?.fullName ?? 'Tài khoản MyFlow')
                      : 'Đăng nhập hoặc đăng ký',
                  style: context.text.titleSmall
                      ?.copyWith(fontWeight: FontWeight.w800)),
              Muted(
                  auth.signedIn
                      ? '${auth.user?.email ?? ''} · ${!auth.canSync ? 'phiên hết hạn' : (data.settings['sync_on'] == '1' ? 'đang đồng bộ' : 'chưa bật đồng bộ')}'
                      : 'Sao lưu, đồng bộ giữa các máy, nhóm online',
                  size: 12.5),
            ]),
          ),
          Icon(LucideIcons.chevronRight, size: 18, color: context.flow.ink3),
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
                        border:
                            Border.all(color: context.flow.surface, width: 2)),
                    child: Icon(LucideIcons.pencil,
                        size: 11, color: context.flow.onAccent),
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
                  icon: const Icon(LucideIcons.check),
                  onPressed: () =>
                      _save('my_name', _name.text.trim(), toast: true),
                ),
              ),
              onSubmitted: (v) => _save('my_name', v.trim(), toast: true),
            ),
          ),
        ]),
      ),
      const SectionHeader('Giờ tiết hoặc giờ ca · tuỳ chọn', first: true),
      ListGroup(inset: 60, children: [
        row(LucideIcons.listOrdered, Tone.klass, 'Bảng giờ tiết',
            sub: '${data.periods.periods.length} tiết · nhập tay, sửa được',
            onTap: () => _open(SettingsSection.periods)),
        row(LucideIcons.table, Tone.shift, 'Bảng mã ca',
            sub:
                '${data.shiftCodes.codes.keys.join(', ')} · đổi mã ca trong ảnh sang giờ',
            onTap: () => _open(SettingsSection.shift)),
        row(LucideIcons.handshake, Tone.group, 'Giờ nhận hẹn',
            sub:
                '${hmMin(data.meetFrom)}–${hmMin(data.meetTo)} · app chỉ gợi ý và tự trả lời “được” trong giờ này',
            onTap: () => _editMeetWindow(data)),
      ]),
      const SectionHeader('Nhắc'),
      ListGroup(inset: 60, children: [
        tog('rem_class', 'Trước giờ học', '30 phút trước'),
        tog('rem_exam', 'Trước giờ thi', '1 ngày và 60 phút trước'),
        tog('rem_shift', 'Trước ca làm', '45 phút trước'),
        tog('rem_meet', 'Trước buổi hẹn, sự kiện', '45 phút trước'),
        tog('rem_deadline', 'Trước hạn của việc',
            '1 ngày và 3 giờ trước, hoặc mốc bạn đặt cho từng việc'),
        tog('rem_room', 'Khi đổi phòng', 'Báo ngay khi có thay đổi'),
        row(LucideIcons.bellRing, Tone.alert,
            'Nhắc kiên trì cho giờ thi, ca làm',
            sub: 'Chuông lặp đến khi bấm “Đã thấy”',
            trailing: Switch(
                value: data.flag('rem_insist'),
                onChanged: (v) => _save('rem_insist', v ? '1' : '0'))),
        row(LucideIcons.sunrise, Tone.klass, 'Bản tin sáng',
            sub: data.settings['brief'] == '1'
                ? 'Lúc ${hmMin(int.tryParse(data.settings['brief_at'] ?? '') ?? 420)} · hôm nay có gì, gì vừa đổi'
                : 'Tắt sẵn · một thông báo mỗi sáng',
            onTap: data.settings['brief'] == '1'
                ? () async {
                    final v = await _pickTime(
                        int.tryParse(data.settings['brief_at'] ?? '') ?? 420,
                        help: 'Giờ bản tin sáng');
                    if (v != null) await _save('brief_at', '$v');
                  }
                : null,
            trailing: Switch(
                value: data.settings['brief'] == '1',
                onChanged: (v) => _save('brief', v ? '1' : '0'))),
      ]),
      const SectionHeader('Lịch và nhắc'),
      ListGroup(inset: 60, children: [
        row(LucideIcons.timer, Tone.deadline, 'Khoảng đệm giữa hai lịch',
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
          subtitle:
              '${mode == 'dark' ? 'Tối' : (mode == 'light' ? 'Sáng' : 'Theo máy')} · '
              'hình nền ${wallpaperName(data.wallpaper).toLowerCase()}',
          chevron: true,
          dense: true,
          onTap: () => pushScreen(context, const AppearanceScreen()),
        ),
        ListRow(
          lead:
              KitImage(Kit.portrait(data.avatarSpecies), width: 38, height: 38),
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
        row(LucideIcons.smartphone, Tone.klass, 'Lịch điện thoại',
            sub: data.deviceCalendarIds.isEmpty
                ? 'Chưa bật · chỉ đọc giờ bận'
                : '${data.deviceCalendarIds.length} lịch · chỉ đọc giờ bận',
            onTap: () => pushScreen(context, const PhoneCalendarScreen())),
        row(LucideIcons.checkCheck, Tone.suggest, 'Tự ghi mục rất chắc',
            sub:
                'Chỉ mục từ 0,90 và không trùng lịch. Mục khác vẫn vào hộp duyệt',
            trailing: Switch(
                value: data.settings['auto_accept'] == '1',
                onChanged: (v) => _save('auto_accept', v ? '1' : '0'))),
        row(LucideIcons.layoutPanelTop, Tone.deadline, 'Widget màn hình chính',
            sub: 'Khung cảnh, sự kiện kế tiếp, nút Chụp và Nói',
            onTap: () => pushScreen(context, const WidgetPreviewScreen())),
        row(LucideIcons.mic, Tone.group, 'Nói nhanh qua dịch vụ của Google',
            sub: data.settings['voice_cloud'] == '1'
                ? 'Đang cho phép khi máy không có gói tiếng Việt ngoại tuyến'
                : 'Tắt: chỉ nhận giọng trên máy; nếu không được, app hỏi trước',
            trailing: Switch(
                value: data.settings['voice_cloud'] == '1',
                onChanged: (v) => _save('voice_cloud', v ? '1' : '0'))),
      ]),
      const SectionHeader('Riêng tư và dữ liệu'),
      ListGroup(inset: 60, children: [
        row(LucideIcons.shieldCheck, Tone.suggest, 'Quyền riêng tư',
            sub: 'Dữ liệu nào ở đâu, gửi gì đi',
            onTap: () => pushScreen(context, const PrivacyScreen())),
        row(LucideIcons.qrCode, Tone.group, 'Mã đã phát',
            sub: 'Xem hạn dùng, thu hồi',
            onTap: () => _open(SettingsSection.codes)),
        row(LucideIcons.keySquare, Tone.neutral, 'Quyền của app',
            onTap: () => _open(SettingsSection.permissions)),
        row(LucideIcons.database, Tone.neutral, 'Dữ liệu trên máy',
            sub: 'Dữ liệu mẫu, kiểm tra OCR, xoá',
            onTap: () => _open(SettingsSection.data)),
        row(LucideIcons.flag, Tone.neutral, 'Xem lại phần giới thiệu',
            onTap: () =>
                pushScreen(context, const OnboardingScreen(replay: true))),
      ]),
      const SizedBox(height: 22),
      Center(
          child: Image.asset('assets/images/logo_word.png',
              height: 22, excludeFromSemantics: true)),
      const SizedBox(height: 6),
      const Center(
          child:
              Muted('Chụp là xếp · chạy trên máy, không cần mạng', size: 12)),
    ];
  }

  Future<void> _editMeetWindow(AppData data) async {
    final from = await _pickTime(data.meetFrom, help: 'Nhận hẹn từ');
    if (from == null || !mounted) return;
    var to = await _pickTime(data.meetTo % (24 * 60), help: 'Nhận hẹn đến');
    if (to == null || !mounted) return;
    if (to == 0) to = 24 * 60;
    if (to <= from) {
      showFlowSnack(context, 'Giờ kết thúc phải sau giờ bắt đầu');
      return;
    }
    await _save('meet_from', '$from');
    await _save('meet_to', '$to');
    if (mounted) {
      showFlowSnack(context,
          'Giờ nhận hẹn: ${hmMin(from)}–${hmMin(to)}. Mã giờ rảnh mới sẽ mang theo giờ này.');
    }
  }

  // ---- Bảng giờ tiết ----
  List<Widget> _periods(BuildContext context, AppData data) {
    final list = data.periods.periods.map((e) => [...e]).toList();
    Future<void> save(List<List<int>> l) =>
        _save('periods', PeriodTable(l).encode());
    final p = context.flow;
    return [
      const SizedBox(height: 4),
      const Muted('Giờ tiết khác nhau giữa các trường. Chạm vào giờ để sửa.',
          size: 13),
      const SizedBox(height: 8),
      Container(
        decoration: BoxDecoration(
            color: p.surface,
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: p.line)),
        child: Column(children: [
          _tableHead(context, const ['Tiết', 'Bắt đầu', 'Kết thúc', '']),
          for (var i = 0; i < list.length; i++)
            _tableRow(context, [
              Text('${i + 1}',
                  style: const TextStyle(fontWeight: FontWeight.w600)),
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
                icon: Icon(LucideIcons.x, size: 18, color: p.ink3),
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
          icon: const Icon(LucideIcons.plus),
          label: const Text('Thêm tiết'),
        ),
        TextButton(
            onPressed: () => save(uehPeriods), child: const Text('Mẫu UEH')),
        TextButton(
            onPressed: () => save(PeriodTable.defaults().periods),
            child: const Text('Mẫu 50 phút')),
      ]),
    ];
  }

  // ---- Lịch nhớ ----
  List<Widget> _memory(BuildContext context, AppData data) {
    return [
      const SizedBox(height: 4),
      const Muted(
          'Một nhân vật duy nhất đi cùng bạn. Không cần nuôi, không bị phạt, không có gì để mất.',
          size: 13),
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
          secondary:
              const LeadIcon(LucideIcons.smile, tone: Tone.deadline, size: 34),
          title: const Text('Hiện avatar',
              style: TextStyle(fontWeight: FontWeight.w700)),
          subtitle: const Text('Tắt thì chỉ còn chữ'),
          onChanged: (v) => _save('mascot', v ? '1' : '0'),
        ),
      ]),
      const SizedBox(height: 8),
      const Muted(
          'Khi máy bật giảm chuyển động, avatar đứng yên; trạng thái vẫn hiện bằng chữ.',
          size: 12.5),
    ];
  }

  Future<void> _pickGap(AppData data) async {
    final v = await showModalBottomSheet<int>(
      context: context,
      builder: (ctx) => SafeArea(
        child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(24, 0, 24, 4),
                child: Text('Khoảng đệm giữa hai lịch',
                    style: ctx.text.titleLarge),
              ),
              const Padding(
                padding: EdgeInsets.fromLTRB(24, 0, 24, 8),
                child: Muted(
                    'Hai buổi liên tiếp cách nhau ít hơn mức này thì app nhắc nhẹ. App không biết quãng đường '
                    'nên không khẳng định kịp hay không.'),
              ),
              RadioGroup<int>(
                groupValue: data.gapMinutes,
                onChanged: (v) => Navigator.pop(ctx, v),
                child: Column(mainAxisSize: MainAxisSize.min, children: [
                  for (final m in const [0, 10, 15, 30, 45, 60])
                    RadioListTile<int>(
                      value: m,
                      title: Text(m == 0 ? 'Tắt' : '$m phút',
                          style: const TextStyle(fontWeight: FontWeight.w700)),
                    ),
                ]),
              ),
              const SizedBox(height: 8),
            ]),
      ),
    );
    if (v != null) await _save('gap_minutes', '$v');
  }

  // ---- Bảng mã ca ----
  List<Widget> _shiftCodes(BuildContext context, AppData data) {
    final codes = data.shiftCodes.codes.entries
        .map((e) => MapEntry(e.key, [...e.value]))
        .toList();
    final p = context.flow;
    Future<void> save(List<MapEntry<String, List<int>>> l) =>
        _save('shift_codes', ShiftCodeTable(Map.fromEntries(l)).encode());
    return [
      const SizedBox(height: 4),
      const Muted('Mã trong ảnh bảng ca (S, C, T…) đổi sang giờ. Nhập một lần.',
          size: 13),
      const SizedBox(height: 8),
      Container(
        decoration: BoxDecoration(
            color: p.surface,
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: p.line)),
        child: Column(children: [
          _tableHead(context, const ['Mã', 'Bắt đầu', 'Kết thúc', '']),
          for (var i = 0; i < codes.length; i++)
            _tableRow(context, [
              Text(codes[i].key,
                  style: const TextStyle(fontWeight: FontWeight.w700)),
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
                  icon: Icon(LucideIcons.x, size: 18, color: p.ink3),
                  onPressed: codes.length <= 1
                      ? null
                      : () => save([...codes]..removeAt(i))),
            ]),
        ]),
      ),
      TextButton.icon(
        onPressed: () async {
          final r = await _twoFields(
              context, 'Thêm mã ca', 'Mã (ví dụ G)', 'Giờ, ví dụ 10:00-14:00');
          if (r == null) return;
          final t =
              ShiftCodeTable.decode('${r.$1}=${r.$2.replaceAll(' ', '')}');
          final v = t.codes[r.$1.toUpperCase()];
          if (v == null) {
            if (context.mounted) {
              showFlowSnack(context, 'Giờ chưa đúng dạng 10:00-14:00');
            }
            return;
          }
          await save([...codes, MapEntry(r.$1.toUpperCase(), v)]);
        },
        icon: const Icon(LucideIcons.plus),
        label: const Text('Thêm mã ca'),
      ),
    ];
  }

  // ---- Mã đã phát ----
  List<Widget> _codes(BuildContext context, AppData data) {
    final codes = ref.watch(issuedCodesProvider).value ?? const <IssuedCode>[];
    return [
      const SizedBox(height: 4),
      if (codes.isEmpty)
        const Muted(
            'Chưa gửi mã giờ rảnh nào. Câu trả lời Hỏi giờ chỉ là được/không nên không cần thu hồi.',
            size: 13)
      else
        ListGroup(children: [
          for (final c in codes.take(8))
            ListRow(
              lead: LeadIcon(LucideIcons.qrCode,
                  tone: c.active ? Tone.group : Tone.neutral),
              title:
                  '${shareLevelLabel(c.level)} · ${data.team(c.teamId ?? '')?.name ?? 'không gắn nhóm'}',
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
                            if (context.mounted) {
                              showFlowSnack(context,
                                  'Đã thu hồi mã. Nhóm sẽ thấy “hết hiệu lực”.');
                            }
                          },
                        ),
            ),
        ]),
    ];
  }

  // ---- Quyền ----
  List<Widget> _permissions(BuildContext context) => [
        const SizedBox(height: 4),
        ListGroup(children: [
          const ListRow(
            lead: LeadIcon(LucideIcons.bell),
            title: 'Gửi thông báo',
            subtitle: 'Để nhắc giờ học, thi, ca làm, khi đổi phòng',
            trailing: ToneChip('Hỏi khi mở app'),
          ),
          ListRow(
            lead: const LeadIcon(LucideIcons.calendarRange),
            title: 'Lịch',
            subtitle: 'Đọc giờ bận (không đọc tiêu đề), ghi buổi hẹn',
            trailing: _calPermission == true
                ? const ToneChip('Đã cho', tone: Tone.group)
                : ToneChip(_calPermission == null ? '…' : 'Chưa cho'),
            onTap: () => pushScreen(context, const PhoneCalendarScreen()),
          ),
          const ListRow(
            lead: LeadIcon(LucideIcons.camera),
            title: 'Camera',
            subtitle: 'Chỉ khi chụp ảnh hoặc quét QR',
            trailing: ToneChip('Hỏi khi cần'),
          ),
        ]),
        const Padding(
          padding: EdgeInsets.fromLTRB(2, 8, 2, 0),
          child: Muted(
              'Không xin: đọc toàn bộ ảnh, đọc thông báo, vị trí, danh bạ.',
              size: 12),
        ),
        const SizedBox(height: 8),
        ListGroup(children: [
          ListRow(
            lead: const LeadIcon(LucideIcons.shieldCheck, tone: Tone.suggest),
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
      const SizedBox(height: 4),
      const Muted(
          'Mọi dữ liệu nằm trong một file trên máy. Chỉ mã bạn chủ động gửi mới rời máy.',
          size: 13),
      const SizedBox(height: 8),
      ListGroup(children: [
        ListRow(
          lead: const LeadIcon(LucideIcons.rotateCcw),
          title: 'Nạp lại dữ liệu mẫu',
          subtitle: 'Một học kỳ mẫu để thử app; xoá dữ liệu hiện có',
          onTap: () async {
            if (!await confirmDialog(context, 'Nạp lại dữ liệu mẫu?',
                message: 'Dữ liệu hiện có sẽ bị xoá.')) {
              return;
            }
            final repo = await ref.read(repoProvider.future);
            await repo.clearAll();
            // Liên kết đồng bộ cũ không còn đúng với dữ liệu mới: quên đi để không xoá nhầm trên máy chủ.
            await repo.setSetting('sync_tasks', '');
            await repo.setSetting('sync_events', '');
            await seedIfNeeded(repo, force: true);
            ref.invalidate(appDataProvider);
            if (context.mounted) {
              showFlowSnack(context, 'Đã nạp lại học kỳ mẫu.');
            }
          },
        ),
        if (!kReleaseMode)
          ListRow(
            lead: const LeadIcon(LucideIcons.scanText),
            title: 'Kiểm tra OCR bằng bộ ảnh mẫu',
            subtitle:
                'Gate G1: đọc ảnh mẫu trên máy, so với nhãn, xem đúng bao nhiêu',
            chevron: true,
            onTap: () => pushScreen(context, const OcrCheckScreen()),
          ),
        ListRow(
          lead: const LeadIcon(LucideIcons.braces),
          title: 'Chép dữ liệu để gửi chẩn đoán',
          subtitle: 'Chép dạng JSON vào bộ nhớ tạm; dữ liệu vẫn nằm trên máy',
          onTap: () async {
            final repo = await ref.read(repoProvider.future);
            await Clipboard.setData(
                ClipboardData(text: await repo.exportJson()));
            if (context.mounted) {
              showFlowSnack(context, 'Đã chép JSON dữ liệu.');
            }
          },
        ),
      ]),
      const SizedBox(height: 12),
      if (!_wipe)
        ToneButton(
          label: 'Xoá toàn bộ dữ liệu trên máy',
          icon: LucideIcons.trash2,
          tone: Tone.alert,
          soft: true,
          expand: true,
          onPressed: () => setState(() => _wipe = true),
        )
      else
        FlowCard(
          tone: Tone.alert,
          child:
              Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(
                'Xoá $classes môn lặp, ${data.events.length - classes} mục khác, ${data.teams.length} nhóm, '
                '${data.moments.length} khoảnh khắc và mọi ảnh nguồn?',
                style: const TextStyle(fontWeight: FontWeight.w700)),
            const Muted('Không hoàn tác được.'),
            const SizedBox(height: 10),
            Row(children: [
              Expanded(
                  child: OutlinedButton(
                      onPressed: () => setState(() => _wipe = false),
                      child: const Text('Giữ lại'))),
              const SizedBox(width: 8),
              Expanded(
                child: ToneButton(
                  label: 'Xoá hẳn',
                  tone: Tone.alert,
                  onPressed: () async {
                    final repo = await ref.read(repoProvider.future);
                    await repo.clearAll();
                    await repo.setSetting('seeded', '1');
                    await repo.setSetting('sync_tasks', '');
                    await repo.setSetting('sync_events', '');
                    setState(() => _wipe = false);
                    ref.invalidate(appDataProvider);
                    if (context.mounted) {
                      showFlowSnack(
                          context, 'Đã xoá dữ liệu. Cài đặt vẫn giữ.');
                    }
                  },
                ),
              ),
            ]),
          ]),
        ),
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
            flex: cols.length == 3
                ? const [3, 2, 1][i]
                : (i == cols.length - 1 ? 1 : 2),
            child: Text(cols[i],
                style: TextStyle(
                    fontSize: 11.5,
                    fontWeight: FontWeight.w600,
                    color: p.ink2)),
          ),
      ]),
    );
  }

  Widget _tableRow(BuildContext context, List<Widget> cells,
      {List<int>? flex}) {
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
          child: Text(hmMin(minutes),
              style: TextStyle(
                  fontWeight: FontWeight.w600,
                  color: context.flow.strong(Tone.klass),
                  fontFeatures: const [FontFeature.tabularFigures()])),
        ),
      );

  Future<(String, String)?> _twoFields(
      BuildContext context, String title, String a, String b) async {
    final x = TextEditingController();
    final y = TextEditingController();
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(title),
        content: Column(mainAxisSize: MainAxisSize.min, children: [
          TextField(
              controller: x,
              autofocus: true,
              decoration: InputDecoration(labelText: a)),
          const SizedBox(height: 10),
          TextField(controller: y, decoration: InputDecoration(labelText: b)),
        ]),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: const Text('Huỷ')),
          FilledButton(
              onPressed: () => Navigator.pop(ctx, true),
              child: const Text('Thêm')),
        ],
      ),
    );
    if (ok != true || x.text.trim().isEmpty || y.text.trim().isEmpty) {
      return null;
    }
    return (x.text.trim(), y.text.trim());
  }
}

/// Lưới bảng màu (mục 7): sáu bảng nền và "Theo hình nền máy" (Android 12+).
class PaletteGrid extends StatelessWidget {
  const PaletteGrid({super.key, required this.selected, required this.onPick});
  final String selected;
  final ValueChanged<String> onPick;

  @override
  Widget build(BuildContext context) {
    final p = context.flow;
    final dark = p.isDark;
    Widget tile(String id, String name, Color bg, Color surface,
        {IconData? icon}) {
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
              border: Border.all(
                  color: on ? p.base(Tone.klass) : p.line, width: on ? 2 : 1),
              boxShadow: on ? p.cardShadow : null,
            ),
            child:
                Column(mainAxisAlignment: MainAxisAlignment.center, children: [
              Container(
                height: 46,
                decoration: BoxDecoration(
                    color: bg, borderRadius: BorderRadius.circular(11)),
                padding: const EdgeInsets.all(6),
                child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Container(
                        height: 12,
                        decoration: BoxDecoration(
                            color: surface,
                            borderRadius: BorderRadius.circular(4)),
                        child: icon == null
                            ? null
                            : Icon(icon, size: 10, color: p.ink3),
                      ),
                      const Spacer(),
                      Row(children: [
                        for (final t in const [
                          Tone.klass,
                          Tone.deadline,
                          Tone.group
                        ]) ...[
                          Expanded(
                            child: Container(
                                height: 7,
                                decoration: BoxDecoration(
                                    color: p.base(t),
                                    borderRadius: BorderRadius.circular(3))),
                          ),
                          if (t != Tone.group) const SizedBox(width: 3),
                        ],
                      ]),
                    ]),
              ),
              const SizedBox(height: 6),
              Row(mainAxisAlignment: MainAxisAlignment.center, children: [
                if (on) ...[
                  Icon(LucideIcons.check,
                      size: 13, color: p.strong(Tone.klass)),
                  const SizedBox(width: 3)
                ],
                Flexible(
                  child: Text(name,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w700,
                          color: on ? p.strong(Tone.klass) : p.ink2)),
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
          crossAxisCount: 3,
          mainAxisSpacing: 10,
          crossAxisSpacing: 10,
          mainAxisExtent: 76 + 18 * scale),
      children: [
        for (final s in specs)
          tile(s.id, s.name, dark ? s.dark.paper : s.light.paper,
              dark ? s.dark.surface : s.light.surface),
        tile(Palettes.dynamicId, 'Theo hình nền', p.surface2, p.surface,
            icon: LucideIcons.wallpaper),
      ],
    );
  }
}
