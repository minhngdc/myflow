import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../core/app_icons.dart';

import '../../core/profile.dart';
import '../../core/theme.dart';
import '../../data/seed.dart';
import '../../domain/period_table.dart';
import '../../services/device_calendar_service.dart';
import '../../services/notification_service.dart';
import '../../state/providers.dart';
import '../widgets/ui.dart';
import 'package:google_fonts/google_fonts.dart';

const Map<String, String> profileLabels = {
  'student': 'Sinh viên',
  'learner_worker': 'Vừa học vừa làm',
  'shift_worker': 'Đi làm theo ca',
  'office': 'Đi làm giờ hành chính',
};

/// Onboarding 3 trang (màn 1): hỏi "Bạn là…" rồi đổi cấu hình, không tách app. Nói rõ từng quyền xin để làm gì.
/// Bỏ qua được; mọi thứ sửa lại trong Cài đặt.
class OnboardingScreen extends ConsumerStatefulWidget {
  const OnboardingScreen({super.key, this.replay = false});

  /// Mở lại từ menu: xong thì quay về, không mở bảng chọn ảnh.
  final bool replay;

  @override
  ConsumerState<OnboardingScreen> createState() => _OnboardingScreenState();
}

class _OnboardingScreenState extends ConsumerState<OnboardingScreen> {
  int _page = 0;
  String _profile = 'student';
  String _school = 'ueh';
  final TextEditingController _name = TextEditingController();
  bool _notif = false;
  bool _cal = false;
  bool _loaded = false;

  @override
  void dispose() {
    _name.dispose();
    super.dispose();
  }

  Future<void> _finish({bool skip = false}) async {
    final repo = await ref.read(repoProvider.future);
    await repo.setSetting('profile', skip ? 'student' : _profile);
    if (_name.text.trim().isNotEmpty) await repo.setSetting('my_name', _name.text.trim());
    if (!skip) {
      await repo.setSetting(
          'periods', PeriodTable(_school == 'ueh' ? uehPeriods : PeriodTable.defaults().periods).encode());
    }
    await repo.setSetting('onboarded', '1');
    if (!widget.replay && !skip) ref.read(pendingCaptureProvider.notifier).set(true);
    ref.invalidate(appDataProvider);
    if (widget.replay && mounted) Navigator.pop(context);
    if (skip && mounted && !widget.replay) {
      showFlowSnack(context, 'Dùng hồ sơ mặc định Sinh viên. Sửa lại trong Cài đặt.');
    }
  }

  Future<void> _askNotif() async {
    final ok = await ref.read(notificationServiceProvider).requestPermission();
    if (mounted) setState(() => _notif = ok);
  }

  Future<void> _askCal() async {
    final svc = DeviceCalendarService();
    final ok = await svc.ensurePermission();
    if (ok && (_profile == 'office' || _profile == 'learner_worker')) {
      final ids = [
        for (final c in await svc.calendars())
          if (c.id != null) c.id!
      ];
      final repo = await ref.read(repoProvider.future);
      await repo.setSetting('device_calendars', ids.join(','));
    }
    if (mounted) setState(() => _cal = ok);
  }

  @override
  Widget build(BuildContext context) {
    final data = ref.watch(appDataProvider).value;
    if (!_loaded && data != null) {
      _loaded = true;
      _profile = Profile.of(data.profile).id;
      _name.text = data.settings['my_name'] ?? '';
    }
    final p = context.flow;
    final pages = [_who(context), _place(context), _perms(context)];
    return Scaffold(
      appBar: AppBar(
        automaticallyImplyLeading: widget.replay,
        title: const Text('Bắt đầu'),
        actions: [
          if (!widget.replay) TextButton(onPressed: () => _finish(skip: true), child: const Text('Bỏ qua')),
        ],
      ),
      body: SafeArea(
        child: Column(children: [
          Expanded(child: FlowList(bottom: 16, children: [pages[_page]])),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
            child: Column(children: [
              Row(mainAxisAlignment: MainAxisAlignment.center, children: [
                for (var i = 0; i < 3; i++)
                  AnimatedContainer(
                    duration: const Duration(milliseconds: 200),
                    width: i == _page ? 22 : 8,
                    height: 8,
                    margin: const EdgeInsets.symmetric(horizontal: 3),
                    decoration: BoxDecoration(
                      color: i == _page ? p.base(Tone.klass) : p.surface3,
                      borderRadius: BorderRadius.circular(4),
                    ),
                  ),
              ]),
<<<<<<< Updated upstream
              const SizedBox(height: 12),
              Row(children: [
                if (_page > 0) ...[
                  Expanded(
                      child: OutlinedButton(onPressed: () => setState(() => _page--), child: const Text('Quay lại'))),
                  const SizedBox(width: 8),
                ],
                Expanded(
                  flex: 2,
                  child: ToneButton(
                    label: _page < 2 ? 'Tiếp' : (widget.replay ? 'Lưu' : _finalLabel()),
                    expand: true,
                    onPressed: () => _page < 2 ? setState(() => _page++) : _finish(),
                  ),
                ),
              ]),
=======
              const SizedBox(height: 14),
              if (_page < _pages - 1) ...[
                ToneButton(
                    label: 'Tiếp',
                    icon: AppIcons.arrowRight,
                    iconEnd: true,
                    expand: true,
                    onPressed: () => setState(() {
                          _forward = true;
                          _page++;
                        })),
                if (_page > 0)
                  Align(
                    alignment: Alignment.centerLeft,
                    child: TextButton.icon(
                      onPressed: () => setState(() {
                        _forward = false;
                        _page--;
                      }),
                      icon: const Icon(AppIcons.arrowLeft, size: 18),
                      label: const Text('Quay lại'),
                    ),
                  ),
              ] else ...[
                ToneButton(
                  label: widget.replay ? 'Xong' : 'Chọn ảnh lịch đầu tiên',
                  icon: widget.replay ? AppIcons.check : AppIcons.imagePlus,
                  expand: true,
                  onPressed: () => _finish(capture: true),
                ),
                Row(children: [
                  TextButton.icon(
                    onPressed: () => setState(() {
                      _forward = false;
                      _page--;
                    }),
                    icon: const Icon(AppIcons.arrowLeft, size: 18),
                    label: const Text('Quay lại'),
                  ),
                  const Spacer(),
                  if (!widget.replay) TextButton(onPressed: () => _finish(), child: const Text('Để sau')),
                ]),
              ],
>>>>>>> Stashed changes
            ]),
          ),
        ]),
      ),
    );
  }

  String _finalLabel() => switch (_profile) {
        'shift_worker' => 'Chia sẻ bảng ca đầu tiên',
        'office' => 'Chọn lịch điện thoại',
        _ => 'Chia sẻ thời khoá biểu đầu tiên',
      };

  Widget _hero(BuildContext context, IconData icon, String title, String sub, Tone tone) {
    final p = context.flow;
<<<<<<< Updated upstream
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(color: p.soft(tone), borderRadius: BorderRadius.circular(24)),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Icon(icon, size: 30, color: p.strong(tone)),
        const SizedBox(height: 6),
        Text(title, style: TextStyle(fontSize: 24, fontWeight: FontWeight.w700, color: p.ink, letterSpacing: -0.3)),
        const SizedBox(height: 4),
        Text(sub, style: TextStyle(fontSize: 13, color: p.ink2)),
=======
    Widget row(String icon, String title, String sub) => ListRow(
          lead: KitIcon(icon, size: 40),
          title: title,
          subtitle: sub,
        );
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Container(
        padding: const EdgeInsets.fromLTRB(20, 18, 20, 22),
        decoration: BoxDecoration(color: p.surface, borderRadius: BorderRadius.circular(26), boxShadow: p.cardShadow),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          if (MascotScope.of(context))
            Center(child: FadeSlideIn(child: KitImage(Kit.portrait(_species), width: 132, height: 132))),
          const SizedBox(height: 10),
          Text('Lịch nằm trong ảnh và tin nhắn', style: context.text.headlineSmall),
          const SizedBox(height: 6),
          Text(
            MascotScope.of(context)
                ? 'Mình là bạn đồng hành của bạn. Chụp, nói hoặc gõ, MyFlow xếp vào lịch. Lịch cá nhân nằm ngay trên máy của bạn.'
                : 'Bạn chụp hoặc chia sẻ, MyFlow xếp vào lịch. Mọi thứ xử lý ngay trên máy của bạn.',
            style: GoogleFonts.quicksand(fontSize: 15, height: 1.45, color: p.ink2),
          ),
        ]),
      ),
      const SizedBox(height: 16),
      ListGroup(inset: 68, children: [
        row('ocr', 'Chụp, nói hoặc gõ là xếp', 'Ảnh lịch, vé, tin nhắn, câu nói → xem lại → vào lịch'),
        row('tasks', 'Lịch và Việc tách rõ', 'Việc chỉ cần tên; hạn tuỳ chọn, không chiếm giờ bận'),
        row('diff', 'Đổi thì sửa', 'Tin nghỉ, dời phòng, học bù sửa đúng buổi, có Hoàn tác'),
        row('groups', 'Hẹn nhóm không lộ lịch', 'Chỉ chia sẻ giờ bận/rảnh khi bạn đồng ý'),
>>>>>>> Stashed changes
      ]),
    );
  }

  Widget _who(BuildContext context) {
    final p = context.flow;
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      _hero(
          context,
          LucideIcons.hand,
          'Bạn là…',
          'Không nhập, chụp là xếp. App dùng cùng một bộ máy cho mọi người, chỉ đổi cách nói và nguồn lịch mặc định.',
          Tone.klass),
      const SizedBox(height: 12),
      for (final pr in Profile.all)
        Padding(
          padding: const EdgeInsets.only(bottom: 8),
          child: Material(
            color: pr.id == _profile ? p.soft(Tone.klass) : p.surface,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(18),
              side:
                  BorderSide(color: pr.id == _profile ? p.base(Tone.klass) : p.line, width: pr.id == _profile ? 2 : 1),
            ),
            child: InkWell(
              borderRadius: BorderRadius.circular(18),
              onTap: () => setState(() => _profile = pr.id),
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                child: Row(children: [
                  LeadIcon(pr.icon, tone: pr.id == _profile ? Tone.klass : Tone.neutral),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      Text(pr.id == 'office' ? 'Đi làm giờ hành chính' : pr.label,
                          style: const TextStyle(fontWeight: FontWeight.w600)),
                      Muted(pr.blurb, size: 12),
                    ]),
                  ),
                ]),
              ),
            ),
          ),
        ),
      const SizedBox(height: 4),
      TextField(
        controller: _name,
        decoration: const InputDecoration(labelText: 'Tên hiện khi trả lời nhóm', hintText: 'Ví dụ: Minh'),
      ),
    ]);
  }

  Widget _place(BuildContext context) {
    final p = context.flow;
    final usesPeriods = _profile == 'student' || _profile == 'learner_worker';
    final table = PeriodTable(_school == 'ueh' ? uehPeriods : PeriodTable.defaults().periods);
    String hm(int m) => '${(m ~/ 60).toString().padLeft(2, '0')}:${(m % 60).toString().padLeft(2, '0')}';
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      _hero(
          context,
          LucideIcons.building2,
          'Nơi học hoặc làm',
          usesPeriods
              ? 'Giờ tiết khác nhau giữa các trường, nên bạn đặt một lần.'
              : 'Mã ca trong bảng ca đổi sang giờ, đặt một lần.',
          Tone.shift),
      const SizedBox(height: 12),
      if (usesPeriods) ...[
        DropdownButtonFormField<String>(
          initialValue: _school,
          isExpanded: true,
          decoration: const InputDecoration(labelText: 'Trường'),
          items: const [
            DropdownMenuItem(value: 'ueh', child: Text('Đại học Kinh tế TP.HCM (UEH) · thí điểm')),
            DropdownMenuItem(value: 'other', child: Text('Trường khác · tiết 50 phút, sửa sau')),
          ],
          onChanged: (v) => setState(() => _school = v ?? _school),
        ),
        const SizedBox(height: 12),
        FlowCard(
          child: Column(children: [
            for (final (a, b) in const [(1, 3), (7, 9), (13, 15)])
              if (table.startOf(a) != null && table.endOf(b) != null)
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 4),
                  child: Row(children: [
                    Expanded(child: Text('Tiết $a–$b', style: const TextStyle(fontWeight: FontWeight.w600))),
                    Text('${hm(table.startOf(a)!)}–${hm(table.endOf(b)!)}', style: TextStyle(color: p.ink2)),
                  ]),
                ),
          ]),
<<<<<<< Updated upstream
        ),
        const Wrap(spacing: 6, runSpacing: 6, children: [
          ToneChip('Cơ sở A'),
          ToneChip('Cơ sở B'),
          ToneChip('Cơ sở N · Bình Hưng'),
          ToneChip('Thêm trong Cài đặt', icon: LucideIcons.plus, outline: true),
=======
          const SizedBox(height: 6),
          Text(
            'Nhân vật này diễn lại tuần của bạn: tuần căng thì “chiến”, sắp đi chơi thì mơ về chuyến đi. '
            'Không cần nuôi, không có gì để mất.',
            style: GoogleFonts.quicksand(fontSize: 15, height: 1.45, color: p.ink2),
          ),
>>>>>>> Stashed changes
        ]),
      ],
      if (_profile == 'shift_worker' || _profile == 'learner_worker') ...[
        const SectionHeader('Bảng mã ca'),
        FlowCard(
          child: Column(children: [
            for (final (c, t) in const [('S', '07:00–11:00'), ('C', '13:00–17:00'), ('T', '18:00–22:00')])
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 4),
                child: Row(children: [
                  Expanded(child: Text('Ca $c', style: const TextStyle(fontWeight: FontWeight.w600))),
                  Text(t, style: TextStyle(color: p.ink2)),
                ]),
              ),
          ]),
        ),
        const Muted('Sửa mã và giờ trong Cài đặt → Bảng mã ca.', size: 12),
      ],
      if (_profile == 'office')
        NoteBox.text('Không cần bảng tiết. MyFlow đọc giờ bận từ Google Calendar hoặc Outlook trên máy ở bước sau.',
            icon: LucideIcons.calendar),
    ]);
  }

  Widget _perms(BuildContext context) {
    Widget row(IconData icon, String title, String sub, bool granted, VoidCallback? onAsk, {String later = 'Để sau'}) =>
        ListRow(
          lead: LeadIcon(icon),
          title: title,
          subtitle: sub,
          trailing: granted
              ? const ToneChip('Đã cho', icon: LucideIcons.check, tone: Tone.group)
              : onAsk == null
                  ? ToneChip(later)
                  : ToneButton(label: 'Cho phép', small: true, soft: true, tone: Tone.group, onPressed: onAsk),
        );
<<<<<<< Updated upstream
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      _hero(context, LucideIcons.shieldCheck, 'Ba quyền, nói rõ từng cái',
          'Mọi xử lý nằm trên máy. Không cần tài khoản, không cần mạng.', Tone.group),
      const SizedBox(height: 12),
      ListGroup(children: [
        row(LucideIcons.bell, 'Thông báo', 'Nhắc trước giờ học, giờ thi, ca làm, khi đổi phòng', _notif,
            _askNotif),
        row(LucideIcons.calendarRange, 'Lịch', 'Đọc giờ bận (không đọc tiêu đề), ghi buổi học', _cal, _askCal),
        row(LucideIcons.camera, 'Camera', 'Chỉ hỏi khi bạn quét mã QR', false, null),
      ]),
=======
    Widget allow(bool granted, VoidCallback onTap) => granted
        ? const ToneChip('Đã cho phép', icon: AppIcons.check, tone: Tone.group)
        : TextButton(onPressed: onTap, child: const Text('Cho phép'));
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Container(
        padding: const EdgeInsets.fromLTRB(20, 20, 20, 20),
        decoration: BoxDecoration(color: p.soft(Tone.group), borderRadius: BorderRadius.circular(26)),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Icon(AppIcons.shieldCheck, size: 30, color: p.strong(Tone.group)),
          const SizedBox(height: 10),
          Text('Ba quyền, nói rõ từng cái', style: context.text.headlineSmall),
          const SizedBox(height: 6),
          Text('Không cần tài khoản, không cần mạng. Ảnh và lịch không rời máy.',
              style: GoogleFonts.quicksand(fontSize: 15, height: 1.45, color: p.ink2)),
        ]),
      ),
      const SizedBox(height: 16),
      ListGroup(inset: 64, children: [
        perm(AppIcons.bell, 'Thông báo', 'Nhắc trước giờ học, giờ thi, ca làm và khi đổi phòng',
            allow(_notif, _askNotif)),
        perm(AppIcons.calendarDays, 'Lịch điện thoại',
            'Chỉ đọc giờ bắt đầu và kết thúc, không đọc tiêu đề. Ghi buổi hẹn đã chốt', allow(_cal, _askCal)),
        perm(AppIcons.camera, 'Camera', 'Chỉ hỏi khi bạn chụp ảnh hoặc quét mã QR', const ToneChip('Hỏi khi cần')),
      ]),
      const SizedBox(height: 12),
      const NoteBox(
        icon: AppIcons.image,
        child: Text('Ảnh đến qua Chia sẻ hoặc Photo Picker, nên app không cần quyền đọc toàn bộ thư viện ảnh.'),
      ),
      const SizedBox(height: 18),
      TextField(
        controller: _name,
        textCapitalization: TextCapitalization.words,
        decoration: const InputDecoration(
          labelText: 'Tên hiện với nhóm (tuỳ chọn)',
          hintText: 'Ví dụ: Minh',
          helperText: 'Chỉ dùng khi bạn trả lời Hỏi giờ có tên.',
        ),
      ),
>>>>>>> Stashed changes
      const SizedBox(height: 10),
      const Muted('Ảnh nhận qua Chia sẻ hoặc Photo Picker, nên app không cần quyền đọc toàn bộ thư viện ảnh.',
          size: 12),
      if (!widget.replay) ...[
        const SizedBox(height: 10),
        NoteBox.text('App đã có sẵn một học kỳ mẫu để bạn thử. Xoá trong Cài đặt khi dùng thật.',
            icon: LucideIcons.flaskConical),
      ],
    ]);
  }
}
