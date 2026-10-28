import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../core/theme.dart';
import '../../core/time_utils.dart';
import '../../domain/period_table.dart';
import '../../domain/quick_parser.dart';
import '../../domain/vn_datetime_parser.dart';
import '../../services/voice_service.dart';
import '../../state/providers.dart';
import '../change/change_screen.dart';
import '../groups/groups_screen.dart';
import '../review/review_screen.dart';
import '../widgets/ui.dart';
import 'capture_actions.dart';

const _examples = [
  'mai 7h tối họp nhóm ở thư viện',
  'thứ 6 này 23h59 nộp tiểu luận',
  'CN tuần sau tiết 1-3 học bù KTL',
  '20/11 9h30 khám răng ở Nha khoa Việt',
];

Tone _toneOf(QuickKind k) => switch (k) {
      QuickKind.deadline || QuickKind.exam => Tone.deadline,
      QuickKind.meeting => Tone.group,
      QuickKind.klass => Tone.klass,
      QuickKind.event => Tone.event,
    };

IconData _iconOf(QuickKind k) => switch (k) {
      QuickKind.deadline => LucideIcons.hourglass,
      QuickKind.exam => LucideIcons.squarePen,
      QuickKind.meeting => LucideIcons.users,
      QuickKind.klass => LucideIcons.graduationCap,
      QuickKind.event => LucideIcons.calendarClock,
    };

Tone _spanTone(SpanKind k) => switch (k) {
      SpanKind.date => Tone.klass,
      SpanKind.time => Tone.deadline,
      SpanKind.place => Tone.group,
    };

/// Gõ hoặc nói nhanh (V3, V6): gõ như nhắn tin hoặc bấm mic để nói một câu. Ngày, giờ, nơi được tô màu ngay khi
/// app nhận ra (như TickTick làm với NLP); phần nào đọc nhầm thì chạm "bỏ". Neo theo lúc bạn gõ.
/// Chắc chắn (có ngày, tin cậy cao, không trùng lịch) thì ghi thẳng, kèm Hoàn tác; chưa chắc thì đưa vào hộp duyệt.
/// [voice] = true: mở và bắt đầu nghe ngay (giữ nút Chụp, nút Nói trên widget).
Future<void> showQuickAddSheet(BuildContext context, WidgetRef ref,
    {String? initial, bool voice = false}) async {
  final messenger = ScaffoldMessenger.of(context);
  final navigator = Navigator.of(context);
  final data = await ref.read(appDataProvider.future);
  if (!context.mounted) return;
  final result = await showModalBottomSheet<_QuickResult>(
    context: context,
    isScrollControlled: true,
    showDragHandle: true,
    builder: (ctx) => _QuickAdd(
      periods: data.periods,
      initial: initial,
      startListening: voice,
      cloudOk: data.settings['voice_cloud'] == '1',
      onCloudAlways: () async {
        final repo = await ref.read(repoProvider.future);
        await repo.setSetting('voice_cloud', '1');
        ref.invalidate(appDataProvider);
      },
    ),
  );
  if (result == null || !context.mounted) return;
  switch (result.action) {
    case _QuickAction.camera:
      await takePhotoAndCapture(context, ref);
      return;
    case _QuickAction.gallery:
      await pickAndCapture(context, ref);
      return;
    case _QuickAction.paste:
      final clip = await Clipboard.getData(Clipboard.kTextPlain);
      navigator.push(MaterialPageRoute(
          builder: (_) => ChangeScreen(initialText: clip?.text)));
      return;
    case _QuickAction.scan:
      if (context.mounted) await scanAndHandle(context, ref);
      return;
    case _QuickAction.save:
      break;
  }
  final capture = ref.read(captureProvider);
  final x = await capture.fromQuick(result.text,
      at: result.at, ignored: result.ignored, voice: result.voice);
  if (x == null) return;
  final sure = x.kind != 'change' &&
      x.confidence >= 0.8 &&
      x.payload['ask'] == null &&
      x.payload['warn'] == null &&
      !result.voice;
  if (sure && await capture.apply(x) == null) {
    messenger.hideCurrentSnackBar();
    messenger.showSnackBar(SnackBar(
      duration: const Duration(seconds: 4),
      content: Text('Đã thêm vào lịch: ${x.payload['title'] ?? ''}'),
      action: SnackBarAction(
        label: 'Hoàn tác',
        onPressed: () async {
          if (await capture.undo(x.id)) await capture.reject(x);
        },
      ),
    ));
    return;
  }
  messenger.hideCurrentSnackBar();
  messenger.showSnackBar(SnackBar(
    content: Text(x.payload['warn'] != null
        ? 'Có thể trùng lịch, đã đưa vào hộp duyệt để bạn xem lại'
        : (result.voice
            ? 'Đã đưa câu vừa nói vào hộp duyệt'
            : 'App chưa chắc ngày giờ, đã đưa vào hộp duyệt')),
    action: SnackBarAction(
      label: 'Duyệt',
      onPressed: () => navigator
          .push(MaterialPageRoute(builder: (_) => const ReviewScreen())),
    ),
  ));
}

enum _QuickAction { save, camera, gallery, paste, scan }

class _QuickResult {
  const _QuickResult(this.action,
      {this.text = '', this.at, this.ignored = const [], this.voice = false});
  final _QuickAction action;
  final String text;
  final DateTime? at;
  final List<TextSpanHit> ignored;
  final bool voice;
}

/// Ô nhập tô màu các phần ngày (xanh), giờ (cam), nơi (xanh lá) ngay khi gõ.
class _HighlightController extends TextEditingController {
  _HighlightController({super.text});
  List<TextSpanHit> spans = const [];
  FlowPalette? palette;

  @override
  TextSpan buildTextSpan(
      {required BuildContext context,
      TextStyle? style,
      required bool withComposing}) {
    final p = palette;
    if (p == null ||
        spans.isEmpty ||
        value.composing.isValid && withComposing) {
      return super.buildTextSpan(
          context: context, style: style, withComposing: withComposing);
    }
    final t = text;
    final out = <InlineSpan>[];
    var k = 0;
    for (final s in spans) {
      if (s.start < k || s.end > t.length) continue;
      if (s.start > k) out.add(TextSpan(text: t.substring(k, s.start)));
      final tone = _spanTone(s.kind);
      out.add(TextSpan(
        text: t.substring(s.start, s.end),
        style: TextStyle(
            color: p.strong(tone),
            backgroundColor: p.soft(tone),
            fontWeight: FontWeight.w800),
      ));
      k = s.end;
    }
    if (k < t.length) out.add(TextSpan(text: t.substring(k)));
    return TextSpan(style: style, children: out);
  }
}

class _QuickAdd extends StatefulWidget {
  const _QuickAdd({
    required this.periods,
    this.initial,
    this.startListening = false,
    this.cloudOk = false,
    required this.onCloudAlways,
  });
  final PeriodTable periods;
  final String? initial;
  final bool startListening;
  final bool cloudOk;
  final Future<void> Function() onCloudAlways;

  @override
  State<_QuickAdd> createState() => _QuickAddState();
}

class _QuickAddState extends State<_QuickAdd>
    with SingleTickerProviderStateMixin {
  late final _HighlightController _text =
      _HighlightController(text: widget.initial ?? '');
  late final QuickParser _parser =
      QuickParser(VnDateTimeParser(periods: widget.periods));
  final FocusNode _focus = FocusNode();
  final DateTime _anchor = DateTime.now();
  DateTime? _at;
  final List<TextSpanHit> _ignored = [];
  bool _listening = false;
  bool _fromVoice = false;
  bool _cloud = false;
  String? _voiceNote;
  double _level = 0;
  late final AnimationController _wave = AnimationController(
      vsync: this, duration: const Duration(milliseconds: 900))
    ..repeat(reverse: true);

  @override
  void initState() {
    super.initState();
    _cloud = widget.cloudOk;
    if (widget.startListening) {
      WidgetsBinding.instance.addPostFrameCallback((_) => _toggleMic());
    } else {
      WidgetsBinding.instance
          .addPostFrameCallback((_) => _focus.requestFocus());
    }
  }

  @override
  void dispose() {
    VoiceService.instance.cancel();
    _wave.dispose();
    _text.dispose();
    _focus.dispose();
    super.dispose();
  }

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
    setState(() =>
        _at = DateTime(d.year, d.month, d.day, t?.hour ?? 23, t?.minute ?? 59));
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
        icon: Icon(LucideIcons.cloud, color: p.strong(Tone.klass)),
        title: const Text('Nhận giọng qua Google?'),
        content: const Text(
            'Máy chưa có gói nhận giọng tiếng Việt ngoại tuyến. Nếu bạn đồng ý, âm thanh câu nói sẽ đi qua dịch vụ '
            'nhận giọng của Google để đổi ra chữ. MyFlow không lưu và không gửi âm thanh đi đâu khác.\n\n'
            'Hoặc dùng mic của bàn phím trong ô gõ.'),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(ctx, 'no'),
              child: const Text('Dùng bàn phím')),
          TextButton(
              onPressed: () => Navigator.pop(ctx, 'once'),
              child: const Text('Chỉ lần này')),
          FilledButton(
              onPressed: () => Navigator.pop(ctx, 'always'),
              child: const Text('Luôn cho phép')),
        ],
      ),
    );
    if (r == 'always') await widget.onCloudAlways();
    if (r == 'no' && mounted) _focus.requestFocus();
    return r == 'once' || r == 'always';
  }

  @override
  Widget build(BuildContext context) {
    final p = context.flow;
    _text.palette = p;
    final txt = _text.text.trim();
    final r = txt.isEmpty
        ? null
        : _parser.parse(_text.text, _anchor, ignored: _ignored);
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

    TextSpanHit? spanOf(SpanKind k) =>
        r?.spans.where((x) => x.kind == k).firstOrNull;

    Widget part(SpanKind kind, IconData icon, String label, String value) {
      final sp = spanOf(kind);
      final tone = _spanTone(kind);
      return Padding(
        padding: const EdgeInsets.only(top: 8),
        child: Row(children: [
          LeadIcon(icon, tone: sp == null ? Tone.neutral : tone, size: 32),
          const SizedBox(width: 10),
          SizedBox(
              width: 38,
              child:
                  Text(label, style: TextStyle(fontSize: 12.5, color: p.ink2))),
          Expanded(
            child: Text(value,
                style: TextStyle(
                    fontSize: 14.5,
                    fontWeight: FontWeight.w700,
                    color: value.startsWith('Chưa rõ')
                        ? p.strong(Tone.alert)
                        : p.ink)),
          ),
          if (sp != null)
            TextButton.icon(
              style: TextButton.styleFrom(
                  minimumSize: const Size(40, 34),
                  visualDensity: VisualDensity.compact),
              onPressed: () => setState(() => _ignored.add(sp)),
              icon: const Icon(LucideIcons.x, size: 15),
              label: const Text('Bỏ'),
            ),
        ]),
      );
    }

    Widget tool(IconData icon, String tip, VoidCallback onTap,
            {Color? color}) =>
        IconButton(
          tooltip: tip,
          onPressed: onTap,
          icon: Icon(icon, size: 22, color: color ?? p.ink2),
        );

    return Padding(
      padding:
          EdgeInsets.only(bottom: MediaQuery.of(context).viewInsets.bottom),
      child: SafeArea(
        top: false,
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(20, 0, 16, 8),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(children: [
                Expanded(
                    child: Text('Gõ hoặc nói nhanh',
                        style: context.text.titleLarge)),
                ToneChip(
                    'Neo: ${shortWeekday(_anchor)} ${dm(_anchor)}, ${hm(_anchor)}',
                    icon: LucideIcons.anchor),
              ]),
              const SizedBox(height: 12),
              Container(
                padding: const EdgeInsets.fromLTRB(14, 6, 6, 6),
                decoration: BoxDecoration(
                  color: p.surface2,
                  borderRadius: BorderRadius.circular(20),
                  border: Border.all(
                      color:
                          _listening ? p.base(Tone.alert) : Colors.transparent,
                      width: 1.5),
                ),
                child: Row(
                    crossAxisAlignment: CrossAxisAlignment.center,
                    children: [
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
                          style: TextStyle(
                              fontSize: 17,
                              fontWeight: FontWeight.w600,
                              color: p.ink,
                              height: 1.45),
                          decoration: InputDecoration(
                            hintText: _listening
                                ? 'Đang nghe…'
                                : 'Gõ như nhắn tin: “mai 7h ở quán X”',
                            filled: false,
                            border: InputBorder.none,
                            enabledBorder: InputBorder.none,
                            focusedBorder: InputBorder.none,
                            contentPadding:
                                const EdgeInsets.symmetric(vertical: 10),
                            hintStyle: TextStyle(
                                fontSize: 17,
                                fontWeight: FontWeight.w600,
                                color: p.ink3),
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
                    builder: (_, __) => _Wave(
                        level: math.max(_level, 0.25), phase: _wave.value),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text(
                        _cloud
                            ? 'Đang nghe qua dịch vụ của Google… nói một câu có ngày giờ'
                            : 'Đang nghe trên máy… nói một câu có ngày giờ',
                        style: TextStyle(
                            fontSize: 13,
                            fontWeight: FontWeight.w700,
                            color: p.strong(Tone.alert))),
                  ),
                ]),
              ] else if (_voiceNote != null) ...[
                const SizedBox(height: 10),
                NoteBox.text(_voiceNote!,
                    icon: LucideIcons.micOff, tone: Tone.alert),
              ] else if (r == null) ...[
                const SizedBox(height: 8),
                Row(children: [
                  Icon(LucideIcons.mic, size: 14, color: p.ink3),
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
                        _text.selection =
                            TextSelection.collapsed(offset: e.length);
                        _ignored.clear();
                      }),
                    ),
                ])
              else
                FlowCard(
                  margin: EdgeInsets.zero,
                  padding: const EdgeInsets.fromLTRB(14, 12, 6, 12),
                  child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Row(children: [
                          Text('APP HIỂU ĐƯỢC',
                              style: TextStyle(
                                  fontSize: 11,
                                  letterSpacing: 0.8,
                                  fontWeight: FontWeight.w800,
                                  color: p.ink3)),
                          const Spacer(),
                          if (_fromVoice) ...[
                            const ToneChip('Từ giọng nói',
                                icon: LucideIcons.mic, tone: Tone.suggest),
                            const SizedBox(width: 6),
                          ],
                          ToneChip(quickKindLabel(r.kind),
                              icon: _iconOf(r.kind), tone: _toneOf(r.kind)),
                          const SizedBox(width: 8),
                        ]),
                        const SizedBox(height: 6),
                        Text(r.title, style: context.text.titleMedium),
                        part(SpanKind.date, LucideIcons.calendarDays, 'Ngày',
                            dayText()),
                        if (hasTime)
                          part(SpanKind.time, LucideIcons.clock, 'Giờ',
                              timeText()),
                        if (r.location != null)
                          part(SpanKind.place, LucideIcons.mapPin, 'Nơi',
                              r.location!),
                        const SizedBox(height: 8),
                        Row(children: [
                          Expanded(
                              child: FlowBar(
                                  value: r.confidence,
                                  height: 6,
                                  color: _confColor(p, r.confidence))),
                          const SizedBox(width: 8),
                          Text(
                              'tin cậy ${r.confidence.toStringAsFixed(2).replaceAll('.', ',')}',
                              style: TextStyle(
                                  fontSize: 11.5,
                                  color: p.ink2,
                                  fontWeight: FontWeight.w600)),
                          const SizedBox(width: 8),
                        ]),
                      ]),
                ),
              const SizedBox(height: 8),
              Row(children: [
                tool(LucideIcons.calendarDays, 'Chọn ngày giờ', _pickDate,
                    color: _at != null ? p.strong(Tone.klass) : null),
                Container(
                    width: 1,
                    height: 22,
                    color: p.line,
                    margin: const EdgeInsets.symmetric(horizontal: 2)),
                tool(LucideIcons.camera, 'Chụp ảnh',
                    () => _close(_QuickAction.camera)),
                tool(LucideIcons.image, 'Chọn ảnh',
                    () => _close(_QuickAction.gallery)),
                tool(LucideIcons.clipboardPaste, 'Dán tin đổi lịch',
                    () => _close(_QuickAction.paste)),
                tool(LucideIcons.scanLine, 'Quét mã nhóm',
                    () => _close(_QuickAction.scan)),
                const Spacer(),
                FilledButton.icon(
                  onPressed: txt.isEmpty
                      ? null
                      : () => Navigator.pop(
                          context,
                          _QuickResult(_QuickAction.save,
                              text: _text.text,
                              at: _at,
                              ignored: List.of(_ignored),
                              voice: _fromVoice)),
                  icon: const Icon(LucideIcons.arrowUp, size: 18),
                  label: const Text('Thêm'),
                ),
              ]),
            ],
          ),
        ),
      ),
    );
  }

  static Color _confColor(FlowPalette p, double c) => c >= 0.8
      ? p.base(Tone.group)
      : (c >= 0.6 ? p.base(Tone.deadline) : p.base(Tone.alert));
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
              child: Icon(listening ? LucideIcons.square : LucideIcons.mic,
                  color: p.onAccent, size: listening ? 18 : 22),
            ),
          ),
        ),
      ),
    );
  }
}

/// Sóng âm 5 vạch theo độ to giọng nói.
class _Wave extends StatelessWidget {
  const _Wave({required this.level, required this.phase});
  final double level;
  final double phase;

  @override
  Widget build(BuildContext context) {
    final c = context.flow.base(Tone.alert);
    return SizedBox(
      height: 24,
      child: Row(mainAxisSize: MainAxisSize.min, children: [
        for (var i = 0; i < 5; i++)
          Container(
            width: 4,
            margin: const EdgeInsets.symmetric(horizontal: 1.5),
            height: 5 +
                19 *
                    level *
                    (0.45 +
                        0.55 *
                            ((math.sin((phase + i * 0.22) * math.pi * 2) + 1) /
                                2)),
            decoration:
                BoxDecoration(color: c, borderRadius: BorderRadius.circular(2)),
          ),
      ]),
    );
  }
}
