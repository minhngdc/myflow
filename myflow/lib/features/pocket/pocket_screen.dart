import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../core/theme.dart';
import '../../core/time_utils.dart';
import '../../data/app_data.dart';
import '../../state/providers.dart';
import '../calendar/event_detail_screen.dart';
import '../widgets/wallpaper.dart';
import '../widgets/kind_style.dart';
import '../widgets/mascot.dart';
import '../widgets/ui.dart';

/// Túi sự kiện (V14 mục 7): những thứ đi kèm từng sự kiện — đếm ngược của dịp đặc biệt, ảnh nguồn, vé, nơi đến,
/// link họp. Không phải một kho riêng: mọi mục mở về đúng sự kiện. Mã vé chỉ có khi có trong ảnh gốc.
class PocketScreen extends ConsumerWidget {
  const PocketScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final async = ref.watch(appDataProvider);
    return Scaffold(
      appBar: AppBar(title: const Text('Túi sự kiện')),
      body: async.when(
        loading: () => const LoadingView(),
        error: (e, _) => ErrorView(e),
        data: (data) {
          final now = DateTime.now();
          final cds = data.countdowns(now);
          final withSource = data
              .occurrences(dateOnly(now), addDays(dateOnly(now), 120))
              .where((o) => o.event.sourceId != null && !o.event.recurring && !o.event.isPrivate)
              .toList();
          return CustomScrollView(slivers: [
            SliverPadding(
              padding: const EdgeInsets.fromLTRB(16, 4, 16, 0),
              sliver: SliverToBoxAdapter(
                child: FadeSlideIn(
                  child: FlowCard(
                    child: Row(children: [
                      const KitIcon('event_pocket', size: 48),
                      const SizedBox(width: 14),
                      Expanded(
                        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                          Text('Mọi thứ đi cùng một sự kiện', style: context.text.titleMedium),
                          const Muted('Vé, ảnh gốc, nơi đến và link nằm ngay trong sự kiện. Không tạo mã vé giả.',
                              size: 13),
                        ]),
                      ),
                    ]),
                  ),
                ),
              ),
            ),
            SliverPadding(
              padding: const EdgeInsets.symmetric(horizontal: 16),
              sliver: SliverToBoxAdapter(
                child: Row(children: [
                  const KitIcon('countdown', size: 26),
                  const SizedBox(width: 8),
                  Expanded(child: SectionHeader('Đếm ngược', count: cds.isEmpty ? null : cds.length, first: true)),
                ]),
              ),
            ),
            if (cds.isEmpty)
              const SliverPadding(
                padding: EdgeInsets.symmetric(horizontal: 16),
                sliver: SliverToBoxAdapter(
                  child: NoteBox(
                    icon: LucideIcons.timer,
                    child: Text('Chưa có sự kiện nào bật “Đếm ngược”. Bật trong chi tiết sự kiện '
                        '(vé, sinh nhật, chuyến đi, ngày chuyển nhà…).'),
                  ),
                ),
              )
            else
              SliverPadding(
                padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
                sliver: SliverGrid(
                  gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                      crossAxisCount: 2, mainAxisSpacing: 12, crossAxisSpacing: 12, childAspectRatio: 1.05),
                  delegate: SliverChildBuilderDelegate(
                    (context, i) => CountdownCard(item: cds[i], cover: data.eventCover(cds[i].event.id), now: now),
                    childCount: cds.length,
                  ),
                ),
              ),
            SliverPadding(
              padding: const EdgeInsets.symmetric(horizontal: 16),
              sliver: SliverToBoxAdapter(
                child: SectionHeader('Có ảnh gốc, vé, tin nhắn', count: withSource.isEmpty ? null : withSource.length),
              ),
            ),
            SliverPadding(
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 40),
              sliver: SliverToBoxAdapter(
                child: withSource.isEmpty
                    ? const Muted('Chia sẻ ảnh vé hoặc tin nhắn vào MyFlow, ảnh gốc sẽ gắn vào đúng sự kiện.')
                    : ListGroup(inset: 64, children: [
                        for (final o in withSource)
                          ListRow(
                            lead: LeadIcon(kindIcon(o.event.kind), tone: kindTone(o.event.kind)),
                            title: o.event.title,
                            subtitle: '${whenLabel(o.start, now)}${o.location == null ? '' : ' · ${o.location}'}',
                            trailing: const ToneChip('Ảnh gốc', icon: LucideIcons.image),
                            onTap: () => pushScreen(context, EventDetailScreen(eventId: o.event.id, focus: o.start)),
                          ),
                      ]),
              ),
            ),
          ]);
        },
      ),
    );
  }
}

/// Thẻ đếm ngược: ảnh (tuỳ chọn, mặc định theo ảnh mẫu), số ngày lớn, tên và ngày. Đã qua thì "Đã qua",
/// không bao giờ hiện số âm (mục 21). Giữ thẻ để đổi ảnh.
class CountdownCard extends ConsumerWidget {
  const CountdownCard({super.key, required this.item, required this.cover, required this.now});
  final CountdownItem item;
  final String? cover;
  final DateTime now;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final p = context.flow;
    final e = item.event;
    final img = coverProvider(cover, cacheWidth: 600) ?? coverProvider(fallbackCover(e.id), cacheWidth: 600)!;
    final n = item.daysLeft(now);
    final big = item.passed ? 'Đã qua' : (n == 0 ? 'Hôm nay' : '$n');
    final d = item.occurrence.start;
    return Semantics(
      button: true,
      label: '${e.title}: ${item.label(now)}',
      child: Material(
        color: p.surface,
        borderRadius: BorderRadius.circular(18),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: () => pushScreen(context, EventDetailScreen(eventId: e.id, focus: item.passed ? null : d)),
          onLongPress: () => pickAndSaveCover(context, ref, 'cover_event_${e.id}', title: 'Ảnh cho “${e.title}”'),
          child: Stack(fit: StackFit.expand, children: [
            Image(image: img, fit: BoxFit.cover, excludeFromSemantics: true),
            const DecoratedBox(
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                  stops: [0.25, 1],
                  colors: [Color(0x14000000), Color(0xB3000000)],
                ),
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(12, 10, 12, 10),
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
                  decoration: BoxDecoration(
                      color: Colors.white.withValues(alpha: 0.9), borderRadius: BorderRadius.circular(999)),
                  child: Row(mainAxisSize: MainAxisSize.min, children: [
                    Icon(kindIcon(e.kind), size: 12, color: p.strong(kindTone(e.kind))),
                    const SizedBox(width: 4),
                    Text(item.passed ? 'Kỷ niệm' : 'Đếm ngược',
                        style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w800, color: Brand.navy)),
                  ]),
                ),
                const Spacer(),
                Row(crossAxisAlignment: CrossAxisAlignment.baseline, textBaseline: TextBaseline.alphabetic, children: [
                  Flexible(
                    child: FittedBox(
                      fit: BoxFit.scaleDown,
                      alignment: Alignment.bottomLeft,
                      child: Text(big,
                          style: TextStyle(
                              fontSize: item.passed || n == 0 ? 22 : 34,
                              height: 1,
                              fontWeight: FontWeight.w800,
                              letterSpacing: -1,
                              color: Colors.white)),
                    ),
                  ),
                  if (!item.passed && n > 0) ...[
                    const SizedBox(width: 4),
                    const Text('ngày',
                        style: TextStyle(fontSize: 13, fontWeight: FontWeight.w800, color: Colors.white)),
                  ],
                ]),
                const SizedBox(height: 4),
                Text(e.title,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w800, color: Colors.white)),
                Text('${shortWeekday(d)} ${dmy(d)}',
                    style: const TextStyle(fontSize: 11.5, fontWeight: FontWeight.w600, color: Color(0xE6FFFFFF))),
              ]),
            ),
          ]),
        ),
      ),
    );
  }
}
