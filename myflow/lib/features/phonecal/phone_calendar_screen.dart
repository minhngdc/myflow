import 'package:device_calendar/device_calendar.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../core/app_icons.dart';

import '../../core/ids.dart';
import '../../core/theme.dart';
import '../../core/time_utils.dart';
import '../../domain/models.dart';
import '../../services/device_calendar_service.dart';
import '../../state/providers.dart';
import '../widgets/phone_calendar_write.dart';
import '../widgets/ui.dart';

/// Lịch điện thoại (A7, F2): cửa vào cho người đi làm không chụp ảnh.
/// Chỉ đọc giờ bắt đầu và kết thúc của các lịch bạn chọn; tiêu đề, địa điểm, người tham dự không được lưu, không được gửi.
class PhoneCalendarScreen extends ConsumerStatefulWidget {
  const PhoneCalendarScreen({super.key});

  @override
  ConsumerState<PhoneCalendarScreen> createState() => _PhoneCalendarScreenState();
}

class _PhoneCalendarScreenState extends ConsumerState<PhoneCalendarScreen> {
  final _svc = DeviceCalendarService();
  bool? _granted;
  List<Calendar> _cals = const [];
  Map<String, List<TimeRange>> _busy = const {};
  late final DateTime _monday = startOfWeek(DateTime.now());

  @override
  void initState() {
    super.initState();
    _load(ask: false);
  }

  Future<void> _load({required bool ask}) async {
    try {
      final ok = ask ? await _svc.ensurePermission() : await _svc.hasPermission();
      if (!ok) {
        if (mounted) setState(() => _granted = false);
        return;
      }
      final cals = await _svc.calendars();
      final busy = <String, List<TimeRange>>{};
      for (final c in cals) {
        if (c.id == null) continue;
        try {
          busy[c.id!] = await _svc.busy([c.id!], _monday, addDays(_monday, 7));
        } catch (_) {
          busy[c.id!] = const [];
        }
      }
      if (mounted) {
        setState(() {
          _granted = true;
          _cals = cals.where((c) => c.id != null).toList();
          _busy = busy;
        });
      }
    } catch (_) {
      if (mounted) setState(() => _granted = false);
    }
  }

  Future<void> _toggle(List<String> current, String id, bool on) async {
    final s = current.toSet();
    on ? s.add(id) : s.remove(id);
    final repo = await ref.read(repoProvider.future);
    await repo.setSetting('device_calendars', s.join(','));
    ref.invalidate(appDataProvider);
  }

  Future<void> _manualBusy() async {
    final now = DateTime.now();
    final d = await showDatePicker(
        context: context, initialDate: now, firstDate: dateOnly(now), lastDate: now.add(const Duration(days: 120)));
    if (d == null || !mounted) return;
    final s = await showTimePicker(context: context, initialTime: const TimeOfDay(hour: 9, minute: 0));
    if (s == null || !mounted) return;
    final e = await showTimePicker(context: context, initialTime: TimeOfDay(hour: (s.hour + 1) % 24, minute: s.minute));
    if (e == null || !mounted) return;
    final weekly = await confirmDialog(context, 'Lặp hằng tuần?',
        message: 'Ví dụ giờ làm cố định mỗi thứ Hai.', ok: 'Lặp hằng tuần');
    final start = DateTime(d.year, d.month, d.day, s.hour, s.minute);
    var end = DateTime(d.year, d.month, d.day, e.hour, e.minute);
    if (!end.isAfter(start)) end = start.add(const Duration(hours: 1));
    final repo = await ref.read(repoProvider.future);
    await repo.insertEvent(CalEvent(
      id: newId(),
      kind: EventKind.event,
      title: 'Bận',
      start: start,
      end: end,
      weekly: weekly,
      until: weekly ? start.add(const Duration(days: 7 * 26)) : null,
      isPrivate: true,
    ));
    ref.invalidate(appDataProvider);
    if (mounted) showFlowSnack(context, 'Đã thêm khung bận riêng tư. Nhóm chỉ thấy “bận”.');
  }

  @override
  Widget build(BuildContext context) {
    final async = ref.watch(appDataProvider);
    return Scaffold(
      appBar: AppBar(title: const Text('Lịch điện thoại')),
      body: async.when(
        loading: () => const LoadingView(),
        error: (e, _) => ErrorView(e),
        data: (data) {
          final p = context.flow;
          final selected = data.deviceCalendarIds;
          final seen = <TimeRange>[for (final id in selected) ...?_busy[id]]
            ..sort((a, b) => a.start.compareTo(b.start));
          String? writeName;
          for (final c in _cals) {
            if (c.id == data.writeCalendarId) writeName = c.name;
          }
          return FlowList(bottom: 32, children: [
            FlowCard(
              tone: Tone.klass,
              child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Icon(AppIcons.lock, color: p.strong(Tone.klass)),
                const SizedBox(width: 12),
                Expanded(
                  child: Text.rich(TextSpan(style: const TextStyle(fontSize: 13.5), children: [
                    const TextSpan(text: 'Chỉ đọc '),
                    const TextSpan(text: 'giờ bận', style: TextStyle(fontWeight: FontWeight.w700)),
                    const TextSpan(text: '. App không lưu tiêu đề hay nội dung, không gửi đi đâu.'),
                  ])),
                ),
              ]),
            ),
            if (_granted == null)
              const Padding(padding: EdgeInsets.all(24), child: LoadingView())
            else if (_granted == false) ...[
              EmptyState(
                icon: AppIcons.calendarX,
                tone: Tone.klass,
                title: 'Chưa có quyền Lịch',
                message: 'Cho phép để MyFlow biết giờ bạn bận (Google Calendar, Outlook…) khi tự trả lời Hỏi giờ. '
                    'Nếu đã từ chối, mở Cài đặt điện thoại → Ứng dụng → MyFlow → Quyền → Lịch.',
                actions: [
<<<<<<< Updated upstream
                  ToneButton(
                      label: 'Cho phép đọc Lịch',
                      icon: LucideIcons.shieldCheck,
                      onPressed: () => _load(ask: true)),
=======
                  ToneButton(label: 'Cho phép đọc Lịch', icon: AppIcons.shieldCheck, onPressed: () => _load(ask: true)),
>>>>>>> Stashed changes
                ],
              ),
              const SectionHeader('Hoặc nhập tay'),
              OutlinedButton.icon(
                  onPressed: _manualBusy,
                  icon: const Icon(AppIcons.calendarPlus),
                  label: const Text('Thêm khung bận tay')),
            ] else ...[
              SectionHeader('Lịch được đọc · ${selected.length}/${_cals.length}'),
              if (_cals.isEmpty)
                const Muted('Điện thoại chưa có lịch nào. Đăng nhập Google hoặc Outlook trên máy rồi quay lại.')
              else
                ListGroup(children: [
                  for (final c in _cals)
                    ListRow(
<<<<<<< Updated upstream
                      lead: LeadIcon(LucideIcons.calendar,
                          tone: selected.contains(c.id) ? Tone.klass : Tone.neutral),
=======
                      lead: LeadIcon(AppIcons.calendar, tone: selected.contains(c.id) ? Tone.klass : Tone.neutral),
>>>>>>> Stashed changes
                      title: c.name ?? 'Lịch',
                      subtitle: '${c.accountName ?? 'Trên máy'} · ${_busy[c.id]?.length ?? 0} khung tuần này',
                      trailing: Switch(value: selected.contains(c.id), onChanged: (v) => _toggle(selected, c.id!, v)),
                    ),
                ]),
              SectionHeader('App thấy gì · ${seen.length} khung tuần này'),
              FlowCard(
                child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                  if (seen.isEmpty) const Muted('Không đọc lịch nào, hoặc tuần này trống.'),
                  for (final b in seen.take(12))
                    Padding(
                      padding: const EdgeInsets.symmetric(vertical: 5),
                      child: Row(children: [
                        SizedBox(
                          width: 34,
                          child: Text(weekdayName(b.start).replaceFirst('Thứ ', 'T').replaceFirst('Chủ nhật', 'CN'),
                              style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 13)),
                        ),
                        Expanded(
                          child: Container(
                            height: 22,
                            decoration: BoxDecoration(
                              borderRadius: BorderRadius.circular(6),
                              gradient: LinearGradient(
                                begin: Alignment.topLeft,
                                end: const Alignment(-0.85, -0.2),
                                colors: [p.surface3, p.surface3, p.surface2, p.surface2],
                                stops: const [0, 0.5, 0.5, 1],
                                tileMode: TileMode.repeated,
                              ),
                            ),
                          ),
                        ),
                        const SizedBox(width: 10),
                        Text('${hm(b.start)}–${hm(b.end)}',
                            style: const TextStyle(fontFamily: 'monospace', fontSize: 12)),
                      ]),
                    ),
                  const SizedBox(height: 6),
                  const Muted('Chỉ có giờ. Không có chữ “Họp sprint” hay “Khám răng”.', size: 12),
                ]),
              ),
            ],
            const SectionHeader('Ghi ngược sang điện thoại · F2'),
            FlowCard(
              onTap: () => writeEventsToPhone(
                context,
                ref,
                data.events
                    .where((e) =>
                        !e.isPrivate &&
                        (e.kind == EventKind.klass ||
                            e.kind == EventKind.meeting ||
                            e.kind == EventKind.exam ||
                            e.kind == EventKind.shift) &&
                        (e.weekly || e.end.isAfter(DateTime.now())))
                    .toList(),
              ),
              child: const Row(children: [
                LeadIcon(AppIcons.share, tone: Tone.klass),
                SizedBox(width: 12),
                Expanded(
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text('Ghi buổi học, ca làm và buổi hẹn', style: TextStyle(fontWeight: FontWeight.w600)),
                    Muted('Môn lặp ghi một dòng có quy tắc lặp tuần', size: 12),
                  ]),
                ),
                Icon(AppIcons.chevronRight),
              ]),
            ),
            ListGroup(children: [
              ListRow(
                lead: const LeadIcon(AppIcons.calendarPlus),
                title: 'Lịch dùng để ghi',
                subtitle: writeName ?? (data.writeCalendarId == null ? 'Hỏi mỗi lần ghi' : 'Đã chọn'),
                chevron: true,
                onTap: () => pickWriteCalendar(context, ref, forceAsk: true),
              ),
              ListRow(
                lead: const LeadIcon(AppIcons.lock),
                title: 'Thêm khung bận tay',
                subtitle: 'Riêng tư: nhóm chỉ thấy “bận”',
                chevron: true,
                onTap: _manualBusy,
              ),
            ]),
          ]);
        },
      ),
    );
  }
}
