import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../core/app_icons.dart';

import '../../core/theme.dart';
import '../../core/time_utils.dart';
import '../../domain/period_table.dart';
import '../../domain/quick_parser.dart';
import '../../domain/vn_datetime_parser.dart';
import '../../state/providers.dart';
import '../review/review_screen.dart';
import '../widgets/ui.dart';

const _examples = [
  'mai 7h tối họp nhóm ở thư viện',
  'CN tuần sau tiết 1-3 học bù KTL',
  'thứ 6 này 23h59 nộp tiểu luận'
];

Tone _toneOf(QuickKind k) => switch (k) {
      QuickKind.task || QuickKind.exam => Tone.deadline,
      QuickKind.meeting => Tone.group,
      QuickKind.klass => Tone.klass,
      QuickKind.event => Tone.suggest,
    };

IconData _iconOf(QuickKind k) => switch (k) {
<<<<<<< Updated upstream
      QuickKind.task => LucideIcons.clipboardList,
      QuickKind.exam => LucideIcons.squarePen,
      QuickKind.meeting => LucideIcons.users,
      QuickKind.klass => LucideIcons.graduationCap,
      QuickKind.event => LucideIcons.calendarClock,
=======
      QuickKind.deadline => AppIcons.hourglass,
      QuickKind.exam => AppIcons.squarePen,
      QuickKind.meeting => AppIcons.users,
      QuickKind.klass => AppIcons.graduationCap,
      QuickKind.event => AppIcons.calendarClock,
>>>>>>> Stashed changes
    };

/// Gõ nhanh (A5): gõ như nhắn tin, app hiểu ngày giờ tiếng Việt ngay trên máy rồi đưa vào hộp duyệt.
Future<void> showQuickAddSheet(BuildContext context, WidgetRef ref, {String? initial}) async {
  final messenger = ScaffoldMessenger.of(context);
  final navigator = Navigator.of(context);
  final data = await ref.read(appDataProvider.future);
  if (!context.mounted) return;
  final added = await showModalBottomSheet<bool>(
    context: context,
    isScrollControlled: true,
    builder: (ctx) =>
        _QuickAdd(periods: data.periods, initial: initial, onSave: (t) => ref.read(captureProvider).fromQuick(t)),
  );
  if (added == true) {
    messenger.showSnackBar(SnackBar(
      content: const Text('Đã thêm vào hộp duyệt'),
      action: SnackBarAction(
        label: 'Mở',
        onPressed: () => navigator.push(MaterialPageRoute(builder: (_) => const ReviewScreen())),
      ),
    ));
  }
}

class _QuickAdd extends StatefulWidget {
  const _QuickAdd({required this.periods, required this.onSave, this.initial});
  final PeriodTable periods;
  final Future<Object?> Function(String) onSave;
  final String? initial;

  @override
  State<_QuickAdd> createState() => _QuickAddState();
}

class _QuickAddState extends State<_QuickAdd> {
  late final TextEditingController _text = TextEditingController(text: widget.initial ?? '');
  late final QuickParser _parser = QuickParser(VnDateTimeParser(periods: widget.periods));
  final DateTime _anchor = DateTime.now();
  bool _saving = false;

  @override
  void dispose() {
    _text.dispose();
    super.dispose();
  }

<<<<<<< Updated upstream
=======
  Future<void> _pickDate() async {
    final now = DateTime.now();
    final d = await showDatePicker(
      context: context,
      initialDate: _at ?? now,
      firstDate: DateTime(now.year - 1),
      lastDate: DateTime(now.year + 2),
      helpText: 'Chọn ngày',
    );
    if (d == null || !mounted) return;
    final t = await showTimePicker(
      context: context,
      initialTime: TimeOfDay.fromDateTime(_at ?? DateTime(2000, 1, 1, 23, 59)),
      helpText: 'Chọn giờ',
    );
    setState(() => _at = DateTime(d.year, d.month, d.day, t?.hour ?? 23, t?.minute ?? 59));
  }

  void _close(_QuickAction a) => Navigator.pop(context, _QuickResult(a));

  Future<void> _toggleMic() async {
    HapticFeedback.mediumImpact();
    if (_listening) {
      await VoiceService.instance.stop();
      if (mounted) setState(() => _listening = false);
      return;
    }
    _focus.unfocus();
    setState(() {
      _listening = true;
      _voiceNote = null;
    });
    await VoiceService.instance.listen(
      onDevice: !_cloud,
      onResult: (words, isFinal) {
        if (!mounted) return;
        setState(() {
          _text.text = words;
          _text.selection = TextSelection.collapsed(offset: words.length);
          _ignored.clear();
          _fromVoice = true;
          if (isFinal) _listening = false;
        });
      },
      onLevel: (l) {
        if (mounted) setState(() => _level = ((l + 2) / 12).clamp(0.0, 1.0));
      },
      onListening: (on) {
        if (mounted && !on) setState(() => _listening = false);
      },
      onFailure: (f) async {
        if (!mounted) return;
        setState(() => _listening = false);
        if (f.needsCloud && !_cloud) {
          final ok = await _askCloud();
          if (ok && mounted) {
            setState(() => _cloud = true);
            await _toggleMic();
          }
          return;
        }
        setState(() => _voiceNote = f.message);
        // Không nghe được thì vẫn gõ tay ngay (A08).
        _focus.requestFocus();
      },
    );
  }

  /// Hỏi đồng ý một lần trước khi âm thanh đi qua dịch vụ nhận giọng của Google (mục 10Q).
  Future<bool> _askCloud() async {
    final p = context.flow;
    final r = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        icon: Icon(AppIcons.cloud, color: p.strong(Tone.klass)),
        title: const Text('Nhận giọng qua Google?'),
        content: const Text(
            'Máy chưa có gói nhận giọng tiếng Việt ngoại tuyến. Nếu bạn đồng ý, âm thanh câu nói sẽ đi qua dịch vụ '
            'nhận giọng của Google để đổi ra chữ. MyFlow không lưu và không gửi âm thanh đi đâu khác.\n\n'
            'Hoặc dùng mic của bàn phím trong ô gõ.'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, 'no'), child: const Text('Dùng bàn phím')),
          TextButton(onPressed: () => Navigator.pop(ctx, 'once'), child: const Text('Chỉ lần này')),
          FilledButton(onPressed: () => Navigator.pop(ctx, 'always'), child: const Text('Luôn cho phép')),
        ],
      ),
    );
    if (r == 'always') await widget.onCloudAlways();
    if (r == 'no' && mounted) _focus.requestFocus();
    return r == 'once' || r == 'always';
  }

>>>>>>> Stashed changes
  @override
  Widget build(BuildContext context) {
    final p = context.flow;
    final txt = _text.text.trim();
<<<<<<< Updated upstream
    final r = txt.isEmpty ? null : _parser.parse(txt, _anchor);
    final s = r?.start;
    return Padding(
      padding: EdgeInsets.only(left: 20, right: 20, bottom: MediaQuery.of(context).viewInsets.bottom + 20),
      child: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('Gõ nhanh', style: context.text.titleLarge),
            Muted('Neo theo: ${weekdayName(_anchor)} ${dmy(_anchor)}, ${hm(_anchor)}'),
            const SizedBox(height: 10),
            TextField(
              controller: _text,
              autofocus: true,
              minLines: 2,
              maxLines: 4,
              onChanged: (_) => setState(() {}),
              decoration: const InputDecoration(hintText: 'Ví dụ: thứ 6 này 14h nộp báo cáo Marketing'),
            ),
            const SizedBox(height: 8),
            Wrap(spacing: 6, runSpacing: 6, children: [
              for (final e in _examples)
                PillButton(
                  label: e,
                  onTap: () => setState(() {
                    _text.text = e;
                    _text.selection = TextSelection.collapsed(offset: e.length);
                  }),
                ),
            ]),
            const SectionHeader('App hiểu được'),
            FlowCard(
              margin: EdgeInsets.zero,
              child: r == null
                  ? const Muted('Gõ một câu, app sẽ đoán loại mục, tên, ngày và giờ.')
                  : Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(children: [
                          ToneChip(quickKindLabel(r.kind), icon: _iconOf(r.kind), tone: _toneOf(r.kind)),
                          const Spacer(),
                          Text('tin cậy ${r.confidence.toStringAsFixed(2).replaceAll('.', ',')}',
                              style: TextStyle(fontFamily: 'monospace', fontSize: 12, color: p.ink2)),
                        ]),
                        const SizedBox(height: 8),
                        Text(r.title, style: context.text.titleMedium),
                        const SizedBox(height: 6),
                        KvList([
                          (
                            r.isTask ? 'Hạn' : 'Ngày',
                            s == null ? 'Chưa rõ, app sẽ hỏi lại' : '${weekdayName(s)}, ${dmy(s)}',
                          ),
                          (
                            'Giờ',
                            s == null || !r.hasTime
                                ? (r.isTask && s != null ? '23:59 (cuối ngày)' : '—')
                                : '${hm(s)}${r.end != null ? '–${hm(r.end!)}' : ''}'
                          ),
                          if (r.location != null) ('Ở đâu', r.location!),
                        ]),
                      ],
                    ),
            ),
            const SizedBox(height: 12),
            ToneButton(
              label: 'Thêm vào hộp duyệt',
              icon: LucideIcons.listPlus,
              expand: true,
              onPressed: txt.isEmpty || _saving
                  ? null
                  : () async {
                      setState(() => _saving = true);
                      await widget.onSave(txt);
                      if (context.mounted) Navigator.pop(context, true);
                    },
            ),
          ],
        ),
=======
    final r = txt.isEmpty ? null : _parser.parse(_text.text, _anchor, ignored: _ignored);
    _text.spans = r?.spans ?? const [];
    final s = _at ?? r?.start;
    final isDeadline = r == null || r.isDeadline;

    final hasTime = _at != null || (r?.hasTime ?? false);

    /// Dòng Ngày chỉ ghi ngày; giờ nằm ở dòng Giờ riêng để không lặp.
    String dayText() {
      if (s == null) return 'Chưa rõ, app sẽ hỏi lại';
      final day = '${weekdayName(s)}, ${dmy(s)}';
      return !hasTime && isDeadline ? '$day · hạn 23:59' : day;
    }

    String timeText() {
      if (s == null) return '—';
      final end = _at == null ? r?.end : null;
      return '${hm(s)}${end != null && !isDeadline ? '–${hm(end)}' : ''}';
    }

    TextSpanHit? spanOf(SpanKind k) => r?.spans.where((x) => x.kind == k).firstOrNull;

    Widget part(SpanKind kind, IconData icon, String label, String value) {
      final sp = spanOf(kind);
      final tone = _spanTone(kind);
      return Padding(
        padding: const EdgeInsets.only(top: 8),
        child: Row(children: [
          LeadIcon(icon, tone: sp == null ? Tone.neutral : tone, size: 32),
          const SizedBox(width: 10),
          SizedBox(width: 38, child: Text(label, style: TextStyle(fontSize: 12.5, color: p.ink2))),
          Expanded(
            child: Text(value,
                style: TextStyle(
                    fontSize: 14.5,
                    fontWeight: FontWeight.w700,
                    color: value.startsWith('Chưa rõ') ? p.strong(Tone.alert) : p.ink)),
          ),
          if (sp != null)
            TextButton.icon(
              style: TextButton.styleFrom(minimumSize: const Size(40, 34), visualDensity: VisualDensity.compact),
              onPressed: () => setState(() => _ignored.add(sp)),
              icon: const Icon(AppIcons.x, size: 15),
              label: const Text('Bỏ'),
            ),
        ]),
      );
    }

    Widget tool(IconData icon, String tip, VoidCallback onTap, {Color? color}) => IconButton(
          tooltip: tip,
          onPressed: onTap,
          icon: Icon(icon, size: 22, color: color ?? p.ink2),
        );

    return Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.of(context).viewInsets.bottom),
      child: SafeArea(
        top: false,
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(20, 0, 16, 8),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(children: [
                Expanded(child: Text('Gõ hoặc nói nhanh', style: context.text.titleLarge)),
                ToneChip('Neo: ${shortWeekday(_anchor)} ${dm(_anchor)}, ${hm(_anchor)}', icon: AppIcons.anchor),
              ]),
              const SizedBox(height: 12),
              Container(
                padding: const EdgeInsets.fromLTRB(14, 6, 6, 6),
                decoration: BoxDecoration(
                  color: p.surface2,
                  borderRadius: BorderRadius.circular(20),
                  border: Border.all(color: _listening ? p.base(Tone.alert) : Colors.transparent, width: 1.5),
                ),
                child: Row(crossAxisAlignment: CrossAxisAlignment.center, children: [
                  Expanded(
                    child: TextField(
                      controller: _text,
                      focusNode: _focus,
                      minLines: 1,
                      maxLines: 4,
                      textCapitalization: TextCapitalization.sentences,
                      onChanged: (_) => setState(() {
                        _ignored.clear();
                        _fromVoice = false;
                      }),
                      style: TextStyle(fontSize: 17, fontWeight: FontWeight.w600, color: p.ink, height: 1.45),
                      decoration: InputDecoration(
                        hintText: _listening ? 'Đang nghe…' : 'Gõ như nhắn tin: “mai 7h ở quán X”',
                        filled: false,
                        border: InputBorder.none,
                        enabledBorder: InputBorder.none,
                        focusedBorder: InputBorder.none,
                        contentPadding: const EdgeInsets.symmetric(vertical: 10),
                        hintStyle: TextStyle(fontSize: 17, fontWeight: FontWeight.w600, color: p.ink3),
                      ),
                    ),
                  ),
                  _MicButton(listening: _listening, onTap: _toggleMic),
                ]),
              ),
              if (_listening) ...[
                const SizedBox(height: 10),
                Row(children: [
                  AnimatedBuilder(
                    animation: _wave,
                    builder: (_, __) => _Wave(level: math.max(_level, 0.25), phase: _wave.value),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text(
                        _cloud
                            ? 'Đang nghe qua dịch vụ của Google… nói một câu có ngày giờ'
                            : 'Đang nghe trên máy… nói một câu có ngày giờ',
                        style: TextStyle(fontSize: 13, fontWeight: FontWeight.w700, color: p.strong(Tone.alert))),
                  ),
                ]),
              ] else if (_voiceNote != null) ...[
                const SizedBox(height: 10),
                NoteBox.text(_voiceNote!, icon: AppIcons.micOff, tone: Tone.alert),
              ] else if (r == null) ...[
                const SizedBox(height: 8),
                Row(children: [
                  Icon(AppIcons.mic, size: 14, color: p.ink3),
                  const SizedBox(width: 6),
                  Expanded(
                    child: Muted(
                        'Bấm mic để nói. Nhận giọng trên máy nếu có gói tiếng Việt ngoại tuyến; nếu không, app hỏi bạn '
                        'trước khi gửi âm thanh qua Google. Âm thanh không được lưu.',
                        size: 12),
                  ),
                ]),
              ],
              const SizedBox(height: 12),
              if (r == null)
                Wrap(spacing: 8, runSpacing: 8, children: [
                  for (final e in _examples)
                    ActionChip(
                      label: Text(e),
                      onPressed: () => setState(() {
                        _text.text = e;
                        _text.selection = TextSelection.collapsed(offset: e.length);
                        _ignored.clear();
                      }),
                    ),
                ])
              else
                FlowCard(
                  margin: EdgeInsets.zero,
                  padding: const EdgeInsets.fromLTRB(14, 12, 6, 12),
                  child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                    Row(children: [
                      Text('APP HIỂU ĐƯỢC',
                          style:
                              TextStyle(fontSize: 11, letterSpacing: 0.8, fontWeight: FontWeight.w800, color: p.ink3)),
                      const Spacer(),
                      if (_fromVoice) ...[
                        const ToneChip('Từ giọng nói', icon: AppIcons.mic, tone: Tone.suggest),
                        const SizedBox(width: 6),
                      ],
                      ToneChip(quickKindLabel(r.kind), icon: _iconOf(r.kind), tone: _toneOf(r.kind)),
                      const SizedBox(width: 8),
                    ]),
                    const SizedBox(height: 6),
                    Text(r.title, style: context.text.titleMedium),
                    part(SpanKind.date, AppIcons.calendarDays, 'Ngày', dayText()),
                    if (hasTime) part(SpanKind.time, AppIcons.clock, 'Giờ', timeText()),
                    if (r.location != null) part(SpanKind.place, AppIcons.mapPin, 'Nơi', r.location!),
                    const SizedBox(height: 8),
                    Row(children: [
                      Expanded(child: FlowBar(value: r.confidence, height: 6, color: _confColor(p, r.confidence))),
                      const SizedBox(width: 8),
                      Text('tin cậy ${r.confidence.toStringAsFixed(2).replaceAll('.', ',')}',
                          style: TextStyle(fontSize: 11.5, color: p.ink2, fontWeight: FontWeight.w600)),
                      const SizedBox(width: 8),
                    ]),
                  ]),
                ),
              const SizedBox(height: 8),
              Row(children: [
                tool(AppIcons.calendarDays, 'Chọn ngày giờ', _pickDate,
                    color: _at != null ? p.strong(Tone.klass) : null),
                Container(width: 1, height: 22, color: p.line, margin: const EdgeInsets.symmetric(horizontal: 2)),
                tool(AppIcons.camera, 'Chụp ảnh', () => _close(_QuickAction.camera)),
                tool(AppIcons.image, 'Chọn ảnh', () => _close(_QuickAction.gallery)),
                tool(AppIcons.clipboardPaste, 'Dán tin đổi lịch', () => _close(_QuickAction.paste)),
                tool(AppIcons.scanLine, 'Quét mã nhóm', () => _close(_QuickAction.scan)),
                const Spacer(),
                FilledButton.icon(
                  onPressed: txt.isEmpty
                      ? null
                      : () => Navigator.pop(
                          context,
                          _QuickResult(_QuickAction.save,
                              text: _text.text, at: _at, ignored: List.of(_ignored), voice: _fromVoice)),
                  icon: const Icon(AppIcons.arrowUp, size: 18),
                  label: const Text('Thêm'),
                ),
              ]),
            ],
          ),
        ),
      ),
    );
  }

  static Color _confColor(FlowPalette p, double c) =>
      c >= 0.8 ? p.base(Tone.group) : (c >= 0.6 ? p.base(Tone.deadline) : p.base(Tone.alert));
}

class _MicButton extends StatelessWidget {
  const _MicButton({required this.listening, required this.onTap});
  final bool listening;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final p = context.flow;
    final bg = listening ? p.base(Tone.alert) : p.base(Tone.klass);
    return Semantics(
      button: true,
      label: listening ? 'Dừng nghe' : 'Nói nhanh',
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 220),
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          boxShadow: [
            BoxShadow(
                color: bg.withValues(alpha: listening ? 0.35 : 0.25),
                blurRadius: listening ? 16 : 10,
                spreadRadius: listening ? 3 : 0),
          ],
        ),
        child: Material(
          color: bg,
          shape: const CircleBorder(),
          child: InkWell(
            customBorder: const CircleBorder(),
            onTap: onTap,
            child: SizedBox(
              width: 48,
              height: 48,
              child: Icon(listening ? AppIcons.square : AppIcons.mic, color: p.onAccent, size: listening ? 18 : 22),
            ),
          ),
        ),
>>>>>>> Stashed changes
      ),
    );
  }
}
