import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

import '../../core/theme.dart';
import '../../core/time_utils.dart';
import '../../data/app_data.dart';
import '../../domain/models.dart';
import '../../services/outbound_share.dart';
import '../../state/providers.dart';
import '../shell/home_shell.dart' show isoWeek;
import '../widgets/kind_style.dart';
import '../widgets/mascot.dart';
import '../widgets/ui.dart';

/// Ba mức riêng tư của thẻ tuần.
enum CardPrivacy { full, kinds, busy }

/// Thẻ lịch tuần để chia sẻ qua Zalo hoặc story (N6): ba mức riêng tư, Ghim nhỏ ở góc (tắt được).
/// Ảnh được tạo ngay trên máy; chỉ gửi đi khi bạn chọn app để chia sẻ.
class WeekCardScreen extends ConsumerStatefulWidget {
  const WeekCardScreen({super.key});

  @override
  ConsumerState<WeekCardScreen> createState() => _WeekCardScreenState();
}

class _WeekCardScreenState extends ConsumerState<WeekCardScreen> {
  final GlobalKey _card = GlobalKey();
  CardPrivacy _privacy = CardPrivacy.kinds;
  bool _ghim = true;
  int _week = 0;
  bool _busy = false;

  Future<void> _share(DateTime monday) async {
    setState(() => _busy = true);
    try {
      final boundary = _card.currentContext!.findRenderObject()! as RenderRepaintBoundary;
      final image = await boundary.toImage(pixelRatio: 3);
      final bytes = await image.toByteData(format: ui.ImageByteFormat.png);
      final dir = await getTemporaryDirectory();
      final file = File(p.join(dir.path, 'myflow_tuan_${monday.year}${two(monday.month)}${two(monday.day)}.png'));
      await file.writeAsBytes(bytes!.buffer.asUint8List());
      final ok = await OutboundShare.image(file.path, text: 'Lịch tuần ${monday.day}/${monday.month} của mình');
      if (!ok && mounted) showFlowSnack(context, 'Chưa mở được bảng Chia sẻ trên máy này.');
    } catch (_) {
      if (mounted) showFlowSnack(context, 'Chưa tạo được ảnh. Thử lại nhé.');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final async = ref.watch(appDataProvider);
    final mascotOn = MascotScope.of(context);
    return Scaffold(
      appBar: AppBar(title: const Text('Thẻ lịch tuần')),
      body: async.when(
        loading: () => const LoadingView(),
        error: (e, _) => ErrorView(e),
        data: (data) {
          final monday = addDays(startOfWeek(DateTime.now()), 7 * _week);
          return FlowList(bottom: 32, children: [
            FlowSegmented<int>(
              values: const [0, 1],
              labels: const ['Tuần này', 'Tuần sau'],
              selected: _week,
              onChanged: (v) => setState(() => _week = v),
            ),
            const SizedBox(height: 14),
            RepaintBoundary(
              key: _card,
              child: _WeekCard(data: data, monday: monday, privacy: _privacy, ghim: _ghim && mascotOn),
            ),
            const SectionHeader('Mức riêng tư'),
            FlowSegmented<CardPrivacy>(
              values: CardPrivacy.values,
              labels: const ['Đầy đủ', 'Chỉ loại', 'Chỉ bận/rảnh'],
              selected: _privacy,
              onChanged: (v) => setState(() => _privacy = v),
            ),
            const SizedBox(height: 6),
            Muted(
              switch (_privacy) {
                CardPrivacy.full => 'Hiện tên từng mục. Mục riêng tư vẫn chỉ hiện “Bận”.',
                CardPrivacy.kinds => 'Chỉ hiện loại: Buổi học, Ca làm, Buổi hẹn… Không lộ tên môn hay nơi.',
                CardPrivacy.busy => 'Chỉ hiện khối bận, không chữ nào. Ai xem cũng chỉ biết lúc nào bạn rảnh.',
              },
              size: 13,
            ),
            if (mascotOn) ...[
              const SizedBox(height: 10),
              FlowCard(
                padding: const EdgeInsets.fromLTRB(14, 4, 6, 4),
                child: Row(children: [
                  const Expanded(child: Text('Ghim nhỏ ở góc thẻ', style: TextStyle(fontWeight: FontWeight.w700))),
                  Switch(value: _ghim, onChanged: (v) => setState(() => _ghim = v)),
                ]),
              ),
            ],
            const SizedBox(height: 8),
            ToneButton(
              label: _busy ? 'Đang tạo ảnh…' : 'Chia sẻ ảnh thẻ tuần',
              icon: LucideIcons.share2,
              expand: true,
              onPressed: _busy ? null : () => _share(monday),
            ),
            const SizedBox(height: 8),
            const Muted('Ảnh tạo trên máy. Chỉ gửi đi khi bạn chọn Zalo, Messenger hay story.', size: 12.5),
          ]);
        },
      ),
    );
  }
}

class _WeekCard extends StatelessWidget {
  const _WeekCard({required this.data, required this.monday, required this.privacy, required this.ghim});
  final AppData data;
  final DateTime monday;
  final CardPrivacy privacy;
  final bool ghim;

  static const int _from = 7;
  static const int _to = 22;

  @override
  Widget build(BuildContext context) {
    final pal = context.flow;
    final occ = data.busyOccurrences(monday, addDays(monday, 7));
    final load = data.weekLoad(monday);
    final light = load.lightest();
    final end = addDays(monday, 6);
    final title = switch (load.level) { 'nặng' => 'Tuần khá nặng', 'nhẹ' => 'Tuần nhẹ nhàng', _ => 'Tuần vừa phải' };
    return Container(
      decoration: BoxDecoration(
        color: pal.surface,
        borderRadius: BorderRadius.circular(24),
        border: Border.all(color: pal.line),
        boxShadow: [BoxShadow(color: pal.shadow, blurRadius: 18, offset: const Offset(0, 6))],
      ),
      clipBehavior: Clip.antiAlias,
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Container(
          padding: const EdgeInsets.fromLTRB(18, 16, 14, 14),
          decoration: const BoxDecoration(gradient: Brand.heroGradient),
          child: Row(children: [
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text('Tuần ${isoWeek(monday)} · ${monday.day}/${monday.month}–${dm(end)}',
                    style: const TextStyle(color: Colors.white70, fontSize: 12.5, fontWeight: FontWeight.w700)),
                const SizedBox(height: 2),
                Text(title, style: const TextStyle(color: Colors.white, fontSize: 21, fontWeight: FontWeight.w800)),
                Text('Rảnh nhất: ${weekdayName(light.day)}',
                    style: const TextStyle(color: Colors.white, fontSize: 13, fontWeight: FontWeight.w600)),
              ]),
            ),
            if (ghim) const Ghim(mood: GhimMood.happy, size: 54),
          ]),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(10, 10, 12, 4),
          child: SizedBox(
            height: 300,
            child: Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              SizedBox(
                width: 26,
                child: LayoutBuilder(
                  builder: (_, c) => Stack(children: [
                    for (var h = _from; h <= _to; h += 3)
                      Positioned(
                        top: (18 + (h - _from) / (_to - _from) * (c.maxHeight - 18) - 6).clamp(0, c.maxHeight - 13).toDouble(),
                        right: 4,
                        child: Text('${h}h', style: TextStyle(fontSize: 9.5, color: pal.ink3, fontWeight: FontWeight.w600)),
                      ),
                  ]),
                ),
              ),
              for (var i = 0; i < 7; i++)
                Expanded(child: _DayCol(day: addDays(monday, i), occ: occ, privacy: privacy, from: _from, to: _to)),
            ]),
          ),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(14, 6, 14, 14),
          child: Row(children: [
            Icon(LucideIcons.camera, size: 14, color: pal.strong(Tone.klass)),
            const SizedBox(width: 6),
            Text('MyFlow · Chụp là xếp', style: TextStyle(fontSize: 12, fontWeight: FontWeight.w800, color: pal.ink2)),
            const Spacer(),
            Text('Bận ${(load.average * 100).round()}% giờ thức', style: TextStyle(fontSize: 11.5, color: pal.ink3)),
          ]),
        ),
      ]),
    );
  }
}

class _DayCol extends StatelessWidget {
  const _DayCol({required this.day, required this.occ, required this.privacy, required this.from, required this.to});
  final DateTime day;
  final List<Occurrence> occ;
  final CardPrivacy privacy;
  final int from;
  final int to;

  @override
  Widget build(BuildContext context) {
    final pal = context.flow;
    final list = occ.where((o) => sameDay(o.start, day)).toList();
    return Column(children: [
      Text(shortWeekday(day),
          style: TextStyle(
              fontSize: 11,
              fontWeight: FontWeight.w800,
              color: sameDay(day, DateTime.now()) ? pal.strong(Tone.klass) : pal.ink3)),
      const SizedBox(height: 2),
      Expanded(
        child: LayoutBuilder(builder: (_, c) {
          double y(DateTime t) =>
              ((t.hour + t.minute / 60 - from) / (to - from) * c.maxHeight).clamp(0, c.maxHeight).toDouble();
          return Container(
            margin: const EdgeInsets.symmetric(horizontal: 2),
            decoration: BoxDecoration(color: pal.surface2, borderRadius: BorderRadius.circular(8)),
            child: Stack(children: [
              for (final o in list)
                if (y(o.end) - y(o.start) > 1)
                  Positioned(
                    top: y(o.start),
                    height: y(o.end) - y(o.start),
                    left: 1,
                    right: 1,
                    child: _block(context, o),
                  ),
            ]),
          );
        }),
      ),
    ]);
  }

  Widget _block(BuildContext context, Occurrence o) {
    final pal = context.flow;
    final hidden = privacy == CardPrivacy.busy || o.event.isPrivate;
    final tone = kindTone(o.event.kind);
    final label = switch (privacy) {
      CardPrivacy.full => o.event.isPrivate ? 'Bận' : o.event.title,
      CardPrivacy.kinds => o.event.isPrivate ? 'Bận' : eventKindLabel(o.event.kind),
      CardPrivacy.busy => '',
    };
    return Container(
      padding: const EdgeInsets.fromLTRB(3, 2, 2, 1),
      decoration: BoxDecoration(
        color: hidden ? pal.surface3 : pal.soft(tone),
        borderRadius: BorderRadius.circular(5),
        border: Border(left: BorderSide(color: hidden ? pal.ink3 : pal.base(tone), width: 2.5)),
      ),
      child: label.isEmpty
          ? null
          : Text(label,
              maxLines: 3,
              overflow: TextOverflow.clip,
              style: TextStyle(
                  fontSize: 8.5, height: 1.15, fontWeight: FontWeight.w800, color: hidden ? pal.ink2 : pal.strong(tone))),
    );
  }
}
