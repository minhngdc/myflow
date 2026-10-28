import 'package:flutter/material.dart';
import 'package:flutter_card_swiper/flutter_card_swiper.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../core/kit.dart';
import '../../core/theme.dart';
import '../../domain/models.dart';
import '../../domain/scene_state.dart';
import '../../state/providers.dart';
import '../widgets/mascot.dart';
import '../widgets/scene_view.dart';
import '../widgets/ui.dart';
import 'edit_extraction_dialog.dart';
import 'review_card.dart';

/// Hộp Duyệt nhanh (A4): vuốt phải nhận, trái bỏ, lên để sửa. Mục kém chắc chắn hiện trước,
/// mục dưới ngưỡng tin cậy không bao giờ tự ghi. Mọi thao tác hoàn tác được.
class ReviewScreen extends ConsumerStatefulWidget {
  const ReviewScreen({super.key});

  @override
  ConsumerState<ReviewScreen> createState() => _ReviewScreenState();
}

class _ReviewScreenState extends ConsumerState<ReviewScreen> {
  final CardSwiperController _controller = CardSwiperController();
  List<Extraction>? _items; // giữ cố định danh sách trong lúc vuốt
  int _index = 0;
  int _accepted = 0;
  bool _finished = false;
  bool _celebrated = false;
  int _swiperKey = 0;
  final List<(Extraction, bool)> _log = [];

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  Future<bool> _onSwipe(int previousIndex, int? currentIndex,
      CardSwiperDirection direction) async {
    final items = _items;
    if (items == null || previousIndex >= items.length) return false;
    final x = items[previousIndex];
    final capture = ref.read(captureProvider);
    final repo = await ref.read(repoProvider.future);
    final data = await ref.read(appDataProvider.future);

    if (direction == CardSwiperDirection.left) {
      await capture.reject(x);
      _done(x, false, currentIndex);
      _snack('Đã bỏ “${_title(x)}”', x);
      return true;
    }
    if (direction == CardSwiperDirection.top) {
      if (!mounted) return false;
      final edited = await showEditExtractionDialog(context, x, data.events,
          periods: data.periods);
      if (edited == null) return false;
      await repo.updateExtraction(edited);
      final err = await capture.apply(edited);
      if (err != null) {
        if (mounted) showFlowSnack(context, err);
        return false;
      }
      items[previousIndex] = edited;
      _done(edited, true, currentIndex);
      _snack('Đã nhận “${_title(edited)}” (đã sửa)', edited);
      return true;
    }
    if (direction == CardSwiperDirection.right) {
      final err = await capture.apply(x);
      if (err != null) {
        if (mounted) showFlowSnack(context, err);
        return false;
      }
      _done(x, true, currentIndex);
      _snack('Đã nhận “${_title(x)}”', x);
      return true;
    }
    return false;
  }

  void _done(Extraction x, bool accepted, int? next) {
    _log.add((x, accepted));
    if (accepted) _accepted++;
    _index = next ?? (_items?.length ?? 0);
  }

  String _title(Extraction x) =>
      (x.payload['title'] ?? x.payload['event_title'] ?? 'mục') as String;

  void _snack(String msg, Extraction x) {
    if (!mounted) return;
    showFlowSnack(context, msg, action: 'Hoàn tác', onAction: () => _undo(x));
  }

  Future<void> _undo(Extraction x) async {
    if (_log.isEmpty || _log.last.$1.id != x.id) return;
    final (_, accepted) = _log.removeLast();
    await ref.read(captureProvider).undo(x.id);
    if (!mounted) return;
    setState(() {
      if (accepted) _accepted--;
      if (_finished) {
        _finished = false;
        _index = (_items?.length ?? 1) - 1;
        _swiperKey++;
      } else {
        _controller.undo();
        _index = (_index - 1).clamp(0, 1 << 20);
      }
    });
  }

  Future<void> _acceptAll() async {
    final items = _items;
    if (items == null) return;
    // Mục còn câu hỏi (thiếu ngày, chưa chắc môn) luôn để người dùng xem từng cái (A07).
    final sure = items
        .skip(_index)
        .where((x) =>
            x.confidence >= 0.85 &&
            x.payload['ask'] == null &&
            x.payload['warn'] == null)
        .toList();
    if (sure.isEmpty) {
      showFlowSnack(
          context, 'Chưa có mục nào app đủ chắc. Bạn xem từng mục giúp nhé.');
      return;
    }
    final capture = ref.read(captureProvider);
    var n = 0;
    for (final x in sure) {
      if (await capture.apply(x) == null) n++;
    }
    if (!mounted) return;
    setState(() {
      _accepted += n;
      _items = null;
      _index = 0;
      _swiperKey++;
      _log.clear();
    });
    showFlowSnack(
        context, 'Đã nhận $n mục app chắc chắn. Mục còn lại cần bạn xem.');
  }

  @override
  Widget build(BuildContext context) {
    final async = ref.watch(appDataProvider);
    final p = context.flow;
    return Scaffold(
      appBar: AppBar(title: const Text('Hộp duyệt')),
      body: async.when(
        loading: () => const LoadingView(),
        error: (e, _) => ErrorView(e),
        data: (data) {
          if (_items == null || (_items!.isEmpty && data.pending.isNotEmpty)) {
            _items = List<Extraction>.from(data.pending);
            _finished = false;
          }
          final items = _items!;
          final left = items.length - _index;
          if (items.isEmpty || _finished || left <= 0) {
            // Hộp duyệt về 0 sau khi duyệt: nhân vật ăn mừng 3 giây ở Hôm nay (N8).
            if (_log.isNotEmpty && !_celebrated) {
              _celebrated = true;
              WidgetsBinding.instance.addPostFrameCallback(
                  (_) => ref.read(celebrateProvider.notifier).fire());
            }
            return Center(
              child: SingleChildScrollView(
                child: EmptyState(
                  icon: LucideIcons.partyPopper,
                  tone: Tone.group,
                  sticker: Sticker.success,
                  art: data.sceneOn && MascotScope.of(context)
                      ? SizedBox(
                          width: 320,
                          child: N8Scene(
                            bg: homeBg(data.homeBgId),
                            pose: poseForMood(SceneMood.celebrate),
                            say: 'Xếp xong hết rồi!',
                          ),
                        )
                      : null,
                  title: 'Đã xếp xong!',
                  message: _accepted == 0
                      ? 'Không còn mục nào chờ duyệt. Chia sẻ ảnh hoặc bấm + để thêm.'
                      : 'Bạn vừa đưa $_accepted mục vào lịch và việc.',
                  actions: [
                    ToneButton(
                      label: 'Xem lịch',
                      icon: LucideIcons.calendarDays,
                      onPressed: () {
                        ref.read(homeTabProvider.notifier).go(Tabs.calendar);
                        Navigator.popUntil(context, (r) => r.isFirst);
                      },
                    ),
                    OutlinedButton(
                        onPressed: () => Navigator.pop(context),
                        child: const Text('Đóng')),
                  ],
                ),
              ),
            );
          }
          final sources = items.map((x) => x.sourceId).toSet().length;
          return Column(children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(18, 0, 10, 0),
              child: Row(children: [
                Expanded(
                  child: Text.rich(TextSpan(
                      style: TextStyle(fontSize: 14, color: p.ink2),
                      children: [
                        const TextSpan(text: 'Còn '),
                        TextSpan(
                            text: '$left',
                            style: TextStyle(
                                fontWeight: FontWeight.w800, color: p.ink)),
                        TextSpan(text: ' mục · từ $sources nguồn'),
                      ])),
                ),
                TextButton.icon(
                  onPressed: _acceptAll,
                  icon: const Icon(LucideIcons.checkCheck, size: 18),
                  label: const Text('Nhận mục chắc chắn'),
                ),
              ]),
            ),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 18),
              child: FlowBar(
                  value: items.isEmpty ? 0 : _index / items.length, height: 5),
            ),
            Expanded(
              child: CardSwiper(
                key: ValueKey(_swiperKey),
                controller: _controller,
                cardsCount: items.length,
                initialIndex: _index.clamp(0, items.length - 1),
                numberOfCardsDisplayed: left < 3 ? left.clamp(1, 3) : 3,
                isLoop: false,
                allowedSwipeDirection: const AllowedSwipeDirection.only(
                    left: true, right: true, up: true),
                padding: const EdgeInsets.fromLTRB(16, 8, 16, 20),
                backCardOffset: const Offset(0, 14),
                onSwipe: _onSwipe,
                onEnd: () {
                  if (mounted) setState(() => _finished = true);
                },
                cardBuilder: (context, index, h, v) =>
                    ReviewCard(item: items[index], dx: h, dy: v),
              ),
            ),
            Padding(
              padding: const EdgeInsets.only(bottom: 22),
              child: Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    _Round(
                        icon: LucideIcons.x,
                        tone: Tone.alert,
                        size: 62,
                        label: 'Bỏ',
                        onTap: () =>
                            _controller.swipe(CardSwiperDirection.left)),
                    const SizedBox(width: 26),
                    _Round(
                        icon: LucideIcons.pencil,
                        tone: Tone.suggest,
                        size: 50,
                        label: 'Sửa',
                        onTap: () =>
                            _controller.swipe(CardSwiperDirection.top)),
                    const SizedBox(width: 26),
                    _Round(
                        icon: LucideIcons.check,
                        tone: Tone.group,
                        size: 62,
                        label: 'Nhận',
                        onTap: () =>
                            _controller.swipe(CardSwiperDirection.right)),
                  ]),
            ),
          ]);
        },
      ),
    );
  }
}

class _Round extends StatelessWidget {
  const _Round(
      {required this.icon,
      required this.tone,
      required this.size,
      required this.label,
      required this.onTap});
  final IconData icon;
  final Tone tone;
  final double size;
  final String label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final p = context.flow;
    final solid = tone == Tone.group;
    return Semantics(
      button: true,
      label: label,
      child: Column(mainAxisSize: MainAxisSize.min, children: [
        Material(
          color: solid ? p.base(tone) : p.soft(tone),
          shape: const CircleBorder(),
          elevation: solid ? 3 : 0,
          shadowColor: p.base(tone).withValues(alpha: 0.5),
          child: InkWell(
            customBorder: const CircleBorder(),
            onTap: onTap,
            child: SizedBox(
              width: size,
              height: size,
              child: Icon(icon,
                  size: size * 0.46,
                  color: solid ? p.onBase(tone) : p.strong(tone)),
            ),
          ),
        ),
        const SizedBox(height: 6),
        Text(label,
            style: TextStyle(
                fontSize: 12.5, fontWeight: FontWeight.w700, color: p.ink2)),
      ]),
    );
  }
}
