import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../core/app_lock.dart';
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
import '../auth/pin_setup.dart';
import '../groups/team_detail_screen.dart';
import '../phonecal/phone_calendar_screen.dart';
import '../widgets/ui.dart';
import 'privacy_screen.dart';
import 'widget_preview_screen.dart';

/// Các trang con của Cài đặt.
enum SettingsSection { profile, periods, campus, shift, codes, permissions, data }

const _sectionTitles = {
  SettingsSection.profile: 'Hồ sơ',
  SettingsSection.periods: 'Bảng giờ tiết',
  SettingsSection.campus: 'Cơ sở và giờ di chuyển',
  SettingsSection.shift: 'Bảng mã ca',
  SettingsSection.codes: 'Mã giờ rảnh đã gửi',
  SettingsSection.permissions: 'Quyền của app',
  SettingsSection.data: 'Dữ liệu trên máy',
};

/// Cài đặt (F3, F4, B3, B4, C3): trang chính gom theo nhóm (kiểu TickTick), bảng chi tiết nằm ở trang con.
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

  SettingsSection? get _section => widget.focusShiftCodes ? SettingsSection.shift : widget.section;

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
        context: context, helpText: help, initialTime: TimeOfDay(hour: minutes ~/ 60 % 24, minute: minutes % 60));
    return t == null ? null : t.hour * 60 + t.minute;
  }

  void _open(SettingsSection s) => pushScreen(context, SettingsScreen(section: s));

  @override
  Widget build(BuildContext context) {
    final async = ref.watch(appDataProvider);
    final section = _section;
    return Scaffold(
      appBar: AppBar(title: Text(section == null ? 'Cài đặt' : _sectionTitles[section]!)),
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
            SettingsSection.profile => _profile(context, data),
            SettingsSection.periods => _periods(context, data),
            SettingsSection.campus => _campus(context, data),
            SettingsSection.shift => _shiftCodes(context, data),
            SettingsSection.codes => _codes(context, data),
            SettingsSection.permissions => _permissions(context),
            SettingsSection.data => _dataSection(context, data),
          };
          return ListView(padding: const EdgeInsets.fromLTRB(16, 0, 16, 40), children: children);
        },
      ),
    );
  }

  // ---- Trang chính ----
  List<Widget> _main(BuildContext context, AppData data) {
    final p = context.flow;
    final profile = Profile.of(data.profile);
    final pin = AppLock.enabled(data.settings);
    final mode = data.settings['theme'] ?? 'system';
    final usesPeriods = profile.id == 'student' || profile.id == 'learner_worker';
    Widget row(IconData icon, Tone tone, String title, {String? sub, Widget? trailing, VoidCallback? onTap}) => ListRow(
          lead: LeadIcon(icon, tone: tone, size: 34),
          title: title,
          subtitle: sub,
          trailing: trailing,
          chevron: onTap != null && trailing == null,
          onTap: onTap,
          dense: true,
        );
    Widget tog(String key, String title, String sub) => row(LucideIcons.bell, Tone.deadline, title,
        sub: sub, trailing: Switch(value: data.flag(key), onChanged: (v) => _save(key, v ? '1' : '0')));
    return [
      FlowCard(
        onTap: () => _open(SettingsSection.profile),
        child: Row(children: [
          LetterAvatar(data.myName, size: 52, solid: true),
          const SizedBox(width: 14),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(data.myName, style: context.text.titleLarge),
              Muted('${profile.label} · ${profile.blurb}', size: 13),
            ]),
          ),
          Icon(LucideIcons.chevronRight, color: p.ink3),
        ]),
      ),
      const SectionHeader('Bảo mật', first: true),
      ListGroup(inset: 60, children: [
        row(LucideIcons.lock, Tone.klass, 'Khoá app bằng mã PIN',
            sub: pin ? 'Đang bật · hỏi mã khi mở app' : 'Đang tắt',
            trailing: Switch(
              value: pin,
              onChanged: (v) async {
                if (v) {
                  if (await setupPin(context, ref) && context.mounted) showFlowSnack(context, 'Đã bật khoá PIN');
                } else if (await confirmDialog(context, 'Tắt khoá PIN?',
                    message: 'Ai cầm máy cũng mở được MyFlow.', ok: 'Tắt')) {
                  await removePin(ref);
                }
              },
            )),
        if (pin)
          row(LucideIcons.keyRound, Tone.klass, 'Đổi mã PIN', onTap: () async {
            if (await setupPin(context, ref) && context.mounted) showFlowSnack(context, 'Đã đổi mã PIN');
          }),
      ]),
      const SectionHeader('Giờ giấc'),
      ListGroup(inset: 60, children: [
        row(LucideIcons.handshake, Tone.group, 'Giờ nhận hẹn',
            sub: '${hmMin(data.meetFrom)}–${hmMin(data.meetTo)} · app chỉ gợi ý và tự trả lời “được” trong giờ này',
            onTap: () => _editMeetWindow(data)),
        if (usesPeriods)
          row(LucideIcons.listOrdered, Tone.klass, 'Bảng giờ tiết',
              sub: '${data.periods.periods.length} tiết', onTap: () => _open(SettingsSection.periods)),
        if (profile.usesShifts)
          row(LucideIcons.table, Tone.shift, 'Bảng mã ca',
              sub: data.shiftCodes.codes.keys.join(', '), onTap: () => _open(SettingsSection.shift)),
        row(LucideIcons.footprints, Tone.deadline, 'Cơ sở và giờ di chuyển',
            sub: '${data.travelTimes.length} cặp cơ sở', onTap: () => _open(SettingsSection.campus)),
      ]),
      const SectionHeader('Nhắc nhở'),
      ListGroup(inset: 60, children: [
        tog('rem_class', 'Trước giờ học', '30 phút trước'),
        tog('rem_exam', 'Trước giờ thi', '1 ngày và 60 phút trước'),
        tog('rem_shift', 'Trước ca làm', '45 phút trước'),
        tog('rem_room', 'Khi đổi phòng', 'Báo ngay và nhắc lại 30 phút trước'),
        tog('rem_task', 'Trước hạn nộp', '1 ngày và 3 giờ trước'),
      ]),
      const SectionHeader('Giao diện'),
      FlowSegmented<String>(
        values: const ['system', 'light', 'dark'],
        labels: const ['Theo máy', 'Sáng', 'Tối'],
        selected: mode,
        onChanged: (v) => _save('theme', v),
      ),
      const SectionHeader('Kết nối'),
      ListGroup(inset: 60, children: [
        row(LucideIcons.smartphone, Tone.klass, 'Lịch điện thoại',
            sub: data.deviceCalendarIds.isEmpty
                ? 'Chưa bật · chỉ đọc giờ bận'
                : '${data.deviceCalendarIds.length} lịch · chỉ đọc giờ bận',
            onTap: () => pushScreen(context, const PhoneCalendarScreen())),
        row(LucideIcons.layoutPanelTop, Tone.suggest, 'Widget màn hình chính',
            sub: 'Buổi tiếp theo và phòng', onTap: () => pushScreen(context, const WidgetPreviewScreen())),
        row(LucideIcons.checkCheck, Tone.group, 'Tự thêm mục app chắc chắn',
            sub: 'Mục chưa chắc vẫn vào hộp duyệt',
            trailing: Switch(
                value: data.settings['auto_accept_80'] == '1',
                onChanged: (v) => _save('auto_accept_80', v ? '1' : '0'))),
      ]),
      const SectionHeader('Riêng tư và dữ liệu'),
      ListGroup(inset: 60, children: [
        row(LucideIcons.shieldCheck, Tone.suggest, 'Quyền riêng tư',
            sub: 'Dữ liệu nào ở đâu, gửi gì đi', onTap: () => pushScreen(context, const PrivacyScreen())),
        row(LucideIcons.qrCode, Tone.group, 'Mã giờ rảnh đã gửi',
            sub: 'Xem hạn dùng, thu hồi', onTap: () => _open(SettingsSection.codes)),
        row(LucideIcons.keySquare, Tone.neutral, 'Quyền của app', onTap: () => _open(SettingsSection.permissions)),
        row(LucideIcons.database, Tone.neutral, 'Dữ liệu trên máy',
            sub: 'Dữ liệu mẫu, sao lưu, xoá', onTap: () => _open(SettingsSection.data)),
      ]),
      const SizedBox(height: 22),
      Center(child: Image.asset('assets/images/logo_word.png', height: 22, excludeFromSemantics: true)),
      const SizedBox(height: 6),
      const Center(child: Muted('Phiên bản 0.1 · chạy trên máy, không cần mạng', size: 12)),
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
      showFlowSnack(context, 'Giờ nhận hẹn: ${hmMin(from)}–${hmMin(to)}. Mã giờ rảnh mới sẽ mang theo giờ này.');
    }
  }

  // ---- Hồ sơ ----
  List<Widget> _profile(BuildContext context, AppData data) {
    final p = context.flow;
    final cur = Profile.of(data.profile);
    return [
      const SectionHeader('Bạn là', first: true),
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
          ('Hiện trước', cur.pillars),
        ]),
      ),
      TextField(
        controller: _name,
        decoration: InputDecoration(
          labelText: 'Tên hiện với nhóm',
          suffixIcon: IconButton(
            tooltip: 'Lưu tên',
            icon: const Icon(LucideIcons.check),
            onPressed: () => _save('my_name', _name.text.trim(), toast: true),
          ),
        ),
        onSubmitted: (v) => _save('my_name', v.trim(), toast: true),
      ),
    ];
  }

  // ---- Bảng giờ tiết ----
  List<Widget> _periods(BuildContext context, AppData data) {
    final list = data.periods.periods.map((e) => [...e]).toList();
    Future<void> save(List<List<int>> l) => _save('periods', PeriodTable(l).encode());
    final p = context.flow;
    return [
      const SizedBox(height: 4),
      const Muted('Giờ tiết khác nhau giữa các trường. Chạm vào giờ để sửa.', size: 13),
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
      const SizedBox(height: 4),
      const Muted(
          'Hai buổi liền nhau ở hai cơ sở khác nhau: MyFlow báo khi khoảng cách ngắn hơn phút đi lại bạn nhập cộng 10 phút đệm. '
          'Không dùng bản đồ, bạn tự nhập.',
          size: 13),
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
      const SizedBox(height: 4),
      const Muted('Mã trong ảnh bảng ca (S, C, T…) đổi sang giờ. Nhập một lần.', size: 13),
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
                  icon: Icon(LucideIcons.x, size: 18, color: p.ink3),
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
        const Muted('Chưa gửi mã giờ rảnh nào. Câu trả lời lời hẹn chỉ là được/không nên không cần thu hồi.', size: 13)
      else
        ListGroup(children: [
          for (final c in codes.take(8))
            ListRow(
              lead: LeadIcon(LucideIcons.qrCode, tone: c.active ? Tone.group : Tone.neutral),
              title: '${shareLevelLabels[c.level] ?? c.level} · ${data.team(c.teamId ?? '')?.name ?? 'không gắn nhóm'}',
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
        const SizedBox(height: 4),
        ListGroup(children: [
          const ListRow(
            lead: LeadIcon(LucideIcons.bell),
            title: 'Gửi thông báo',
            subtitle: 'Để nhắc giờ học, thi, ca, đổi phòng',
            trailing: ToneChip('Hỏi khi mở app'),
          ),
          ListRow(
            lead: const LeadIcon(LucideIcons.calendarRange),
            title: 'Lịch',
            subtitle: 'Đọc giờ bận, ghi buổi học',
            trailing: _calPermission == true
                ? const ToneChip('Đã cho', tone: Tone.group)
                : ToneChip(_calPermission == null ? '…' : 'Chưa cho'),
            onTap: () => pushScreen(context, const PhoneCalendarScreen()),
          ),
          const ListRow(
            lead: LeadIcon(LucideIcons.camera),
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
      const Muted('Mọi dữ liệu nằm trong một file trên máy. Chỉ mã bạn chủ động gửi mới rời máy.', size: 13),
      const SizedBox(height: 8),
      ListGroup(children: [
        ListRow(
          lead: const LeadIcon(LucideIcons.rotateCcw),
          title: 'Nạp lại dữ liệu mẫu',
          subtitle: 'Một học kỳ mẫu để thử app; xoá dữ liệu hiện có',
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
          lead: const LeadIcon(LucideIcons.braces),
          title: 'Chép dữ liệu để gửi chẩn đoán',
          subtitle: 'Chép dạng JSON vào bộ nhớ tạm; dữ liệu vẫn nằm trên máy',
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
          icon: LucideIcons.trash2,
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
                    if (context.mounted) showFlowSnack(context, 'Đã xoá dữ liệu. Cài đặt và hồ sơ vẫn giữ.');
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
          child: Text(hmMin(minutes),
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
    );
    if (ok != true) return null;
    final v = int.tryParse(c.text.trim());
    return (v == null || v < 0) ? null : v;
  }
}
