import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../core/theme.dart';
import '../../services/device_calendar_service.dart';
import '../../services/notification_service.dart';
import '../../state/providers.dart';
import '../widgets/mascot.dart';
import '../widgets/scene_view.dart';
import '../widgets/ui.dart';

/// Onboarding (màn 1): giới thiệu một câu; nói rõ từng quyền xin để làm gì và hỏi có đọc giờ bận từ lịch điện thoại
/// không; rồi chọn bạn đồng hành (loài, màu áo, nền nhà, đã chọn sẵn mặc định). Không hỏi "Bạn là ai", không có hồ sơ.
/// Bỏ qua được; mọi thứ sửa lại trong Cài đặt.
class OnboardingScreen extends ConsumerStatefulWidget {
  const OnboardingScreen({super.key, this.replay = false});

  /// Mở lại từ Cài đặt: xong thì quay về, không mở bảng chọn ảnh.
  final bool replay;

  @override
  ConsumerState<OnboardingScreen> createState() => _OnboardingScreenState();
}

class _OnboardingScreenState extends ConsumerState<OnboardingScreen> {
  int _page = 0;
  final TextEditingController _name = TextEditingController();
  bool _notif = false;
  bool _cal = false;
  bool _loaded = false;
  String _species = 'cat';
  int _color = 0;
  String _home = 'ban_hoc';

  static const _pages = 3;

  @override
  void dispose() {
    _name.dispose();
    super.dispose();
  }

  Future<void> _finish({bool capture = false}) async {
    final repo = await ref.read(repoProvider.future);
    if (_name.text.trim().isNotEmpty) await repo.setSetting('my_name', _name.text.trim());
    await repo.setSetting('avatar_species', _species);
    await repo.setSetting('avatar_color', '$_color');
    await repo.setSetting('home_bg', _home);
    await repo.setSetting('onboarded', '1');
    if (!widget.replay && capture) ref.read(pendingCaptureProvider.notifier).set(true);
    ref.invalidate(appDataProvider);
    if (widget.replay && mounted) Navigator.pop(context);
  }

  Future<void> _askNotif() async {
    final ok = await ref.read(notificationServiceProvider).requestPermission();
    if (mounted) setState(() => _notif = ok);
  }

  Future<void> _askCal() async {
    final svc = DeviceCalendarService();
    final ok = await svc.ensurePermission();
    if (ok) {
      final ids = [
        for (final c in await svc.calendars())
          if (c.id != null) c.id!
      ];
      final repo = await ref.read(repoProvider.future);
      await repo.setSetting('device_calendars', ids.join(','));
    }
    if (!mounted) return;
    setState(() => _cal = ok);
    if (!ok) showFlowSnack(context, 'Chưa có quyền Lịch. Bạn bật lại được trong Cài đặt bất kỳ lúc nào.');
  }

  @override
  Widget build(BuildContext context) {
    final data = ref.watch(appDataProvider).value;
    if (!_loaded && data != null) {
      _loaded = true;
      _name.text = data.settings['my_name'] ?? '';
      _cal = data.deviceCalendarIds.isNotEmpty;
      _species = data.avatarSpecies;
      _color = data.avatarColor;
      _home = data.homeBgId;
    }
    final p = context.flow;
    return Scaffold(
      appBar: AppBar(
        automaticallyImplyLeading: widget.replay,
        title: Text('Bước ${_page + 1}/$_pages'),
        actions: [
          if (!widget.replay) TextButton(onPressed: () => _finish(), child: const Text('Bỏ qua')),
        ],
      ),
      body: SafeArea(
        child: Column(children: [
          Expanded(
            child: AnimatedSwitcher(
              duration: const Duration(milliseconds: 260),
              child: FlowList(
                key: ValueKey(_page),
                bottom: 16,
                children: [
                  switch (_page) {
                    0 => _intro(context),
                    1 => _perms(context),
                    _ => _companion(context),
                  },
                ],
              ),
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
            child: Column(children: [
              Row(mainAxisAlignment: MainAxisAlignment.center, children: [
                for (var i = 0; i < _pages; i++)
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
              const SizedBox(height: 14),
              if (_page < _pages - 1) ...[
                ToneButton(
                    label: 'Tiếp',
                    icon: LucideIcons.arrowRight,
                    iconEnd: true,
                    expand: true,
                    onPressed: () => setState(() => _page++)),
                if (_page > 0)
                  Align(
                    alignment: Alignment.centerLeft,
                    child: TextButton.icon(
                      onPressed: () => setState(() => _page--),
                      icon: const Icon(LucideIcons.arrowLeft, size: 18),
                      label: const Text('Quay lại'),
                    ),
                  ),
              ] else ...[
                ToneButton(
                  label: widget.replay ? 'Xong' : 'Chọn ảnh lịch đầu tiên',
                  icon: widget.replay ? LucideIcons.check : LucideIcons.imagePlus,
                  expand: true,
                  onPressed: () => _finish(capture: true),
                ),
                Row(children: [
                  TextButton.icon(
                    onPressed: () => setState(() => _page--),
                    icon: const Icon(LucideIcons.arrowLeft, size: 18),
                    label: const Text('Quay lại'),
                  ),
                  const Spacer(),
                  if (!widget.replay) TextButton(onPressed: () => _finish(), child: const Text('Để sau')),
                ]),
              ],
            ]),
          ),
        ]),
      ),
    );
  }

  Widget _intro(BuildContext context) {
    final p = context.flow;
    Widget row(IconData icon, Tone tone, String title, String sub) => ListRow(
          lead: LeadIcon(icon, tone: tone),
          title: title,
          subtitle: sub,
        );
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Container(
        padding: const EdgeInsets.fromLTRB(20, 22, 20, 22),
        decoration: BoxDecoration(color: p.soft(Tone.klass), borderRadius: BorderRadius.circular(26)),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          const Ghim(mood: GhimMood.happy, size: 76),
          const SizedBox(height: 14),
          Text('Lịch nằm trong ảnh và tin nhắn', style: context.text.headlineSmall),
          const SizedBox(height: 6),
          Text(
            MascotScope.of(context)
                ? 'Mình là Ghim. Bạn chụp hoặc chia sẻ, MyFlow xếp vào lịch. Mọi thứ xử lý ngay trên máy của bạn.'
                : 'Bạn chụp hoặc chia sẻ, MyFlow xếp vào lịch. Mọi thứ xử lý ngay trên máy của bạn.',
            style: TextStyle(fontFamily: flowBodyFont, fontSize: 15, height: 1.45, color: p.ink2),
          ),
        ]),
      ),
      const SizedBox(height: 16),
      ListGroup(inset: 64, children: [
        row(LucideIcons.camera, Tone.klass, 'Chụp là xếp', 'Thời khoá biểu, bảng ca, vé, giao hàng, thiệp mời'),
        row(LucideIcons.refreshCw, Tone.suggest, 'Đổi thì sửa',
            'Tin nghỉ, dời phòng, học bù sửa đúng buổi, không tạo trùng'),
        row(LucideIcons.usersRound, Tone.group, 'Hẹn nhóm không lộ lịch', 'Máy mỗi người tự trả lời được hay không'),
        row(LucideIcons.images, Tone.deadline, 'Lịch nhớ cả những buổi đã qua',
            'Khoảnh khắc sau buổi hẹn, tường ảnh tháng'),
      ]),
    ]);
  }

  Widget _companion(BuildContext context) {
    final p = context.flow;
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Container(
        padding: const EdgeInsets.fromLTRB(20, 20, 20, 20),
        decoration: BoxDecoration(color: p.soft(Tone.deadline), borderRadius: BorderRadius.circular(26)),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Icon(LucideIcons.sparkles, size: 28, color: p.strong(Tone.deadline)),
          const SizedBox(height: 10),
          Text('Chọn bạn đồng hành', style: context.text.headlineSmall),
          const SizedBox(height: 6),
          Text(
            'Nhân vật này diễn lại tuần của bạn: tuần căng thì “chiến”, sắp đi chơi thì mơ về chuyến đi. '
            'Không cần nuôi, không có gì để mất.',
            style: TextStyle(fontFamily: flowBodyFont, fontSize: 15, height: 1.45, color: p.ink2),
          ),
        ]),
      ),
      const SizedBox(height: 16),
      CompanionPicker(
        species: _species,
        color: _color,
        home: _home,
        onSpecies: (v) => setState(() => _species = v),
        onColor: (v) => setState(() => _color = v),
        onHome: (v) => setState(() => _home = v),
      ),
      const SizedBox(height: 10),
      const Muted('Đổi lại bất kỳ lúc nào: bấm vào khung cảnh ở màn Hôm nay.', size: 12.5),
    ]);
  }

  Widget _perms(BuildContext context) {
    final p = context.flow;
    Widget perm(IconData icon, String title, String sub, Widget trailing) => ListRow(
          lead: LeadIcon(icon),
          title: title,
          subtitle: sub,
          trailing: trailing,
        );
    Widget allow(bool granted, VoidCallback onTap) => granted
        ? const ToneChip('Đã cho phép', icon: LucideIcons.check, tone: Tone.group)
        : TextButton(onPressed: onTap, child: const Text('Cho phép'));
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Container(
        padding: const EdgeInsets.fromLTRB(20, 20, 20, 20),
        decoration: BoxDecoration(color: p.soft(Tone.group), borderRadius: BorderRadius.circular(26)),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Icon(LucideIcons.shieldCheck, size: 30, color: p.strong(Tone.group)),
          const SizedBox(height: 10),
          Text('Ba quyền, nói rõ từng cái', style: context.text.headlineSmall),
          const SizedBox(height: 6),
          Text('Không cần tài khoản, không cần mạng. Ảnh và lịch không rời máy.',
              style: TextStyle(fontFamily: flowBodyFont, fontSize: 15, height: 1.45, color: p.ink2)),
        ]),
      ),
      const SizedBox(height: 16),
      ListGroup(inset: 64, children: [
        perm(LucideIcons.bell, 'Thông báo', 'Nhắc trước giờ học, giờ thi, ca làm và khi đổi phòng',
            allow(_notif, _askNotif)),
        perm(LucideIcons.calendarDays, 'Lịch điện thoại',
            'Chỉ đọc giờ bắt đầu và kết thúc, không đọc tiêu đề. Ghi buổi hẹn đã chốt', allow(_cal, _askCal)),
        perm(LucideIcons.camera, 'Camera', 'Chỉ hỏi khi bạn chụp ảnh hoặc quét mã QR', const ToneChip('Hỏi khi cần')),
      ]),
      const SizedBox(height: 12),
      const NoteBox(
        icon: LucideIcons.image,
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
      const SizedBox(height: 10),
      const Muted('Giờ tiết hoặc giờ ca (nếu có) nhập sau trong Cài đặt.', size: 13),
    ]);
  }
}
