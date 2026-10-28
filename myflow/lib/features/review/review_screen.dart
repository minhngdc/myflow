import 'package:flutter/material.dart';
import 'package:flutter_card_swiper/flutter_card_swiper.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../core/app_icons.dart';

import '../../core/theme.dart';
import '../../domain/models.dart';
import '../../state/providers.dart';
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
  int _swiperKey = 0;
  final List<(Extraction, bool)> _log = [];

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  Future<bool> _onSwipe(int previousIndex, int? currentIndex, CardSwiperDirection direction) async {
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
      final edited = await showEditExtractionDialog(context, x, data.events, periods: data.periods);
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

  String _title(Extraction x) => (x.payload['title'] ?? x.payload['event_title'] ?? 'mục') as String;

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
    final sure = items.skip(_index).where((x) => x.confidence >= 0.85).toList();
    if (sure.isEmpty) {
      showFlowSnack(context, 'Không có mục nào đạt 0,85. Mục còn lại cần bạn xem.');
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
    showFlowSnack(context, 'Đã nhận $n mục chắc chắn. Mục còn lại cần bạn xem.');
  }

  @override
  Widget build(BuildContext context) {
    final async = ref.watch(appDataProvider);
    final p = context.flow;
    return Scaffold(
      appBar: AppBar(title: const Text('Hộp duyệt nhanh')),
      body: async.when(
        loading: () => const LoadingView(),
        error: (e, _) => ErrorView(e),
        data: (data) {
          _items ??= List<Extraction>.from(data.pending);
          final items = _items!;
          final left = items.length - _index;
          if (items.isEmpty || _finished || left <= 0) {
            return Center(
              child: SingleChildScrollView(
                child: EmptyState(
<<<<<<< Updated upstream
                  icon: LucideIcons.checkCheck,
                  title: 'Đã xếp xong',
=======
                  icon: AppIcons.partyPopper,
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
>>>>>>> Stashed changes
                  message: _accepted == 0
                      ? 'Không còn mục nào chờ duyệt. Chia sẻ ảnh hoặc gõ nhanh để thêm.'
                      : 'Bạn đã duyệt $_accepted mục vào lịch.',
                  actions: [
                    ToneButton(
<<<<<<< Updated upstream
                      label: 'Xem lịch tuần',
=======
                      label: 'Xem lịch',
                      icon: AppIcons.calendarDays,
>>>>>>> Stashed changes
                      onPressed: () {
                        ref.read(homeTabProvider.notifier).go(1);
                        Navigator.popUntil(context, (r) => r.isFirst);
                      },
                    ),
                    OutlinedButton(onPressed: () => Navigator.pop(context), child: const Text('Đóng')),
                  ],
                ),
              ),
            );
          }
          final sources = items.map((x) => x.sourceId).toSet().length;
          return Column(children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(18, 4, 10, 4),
              child: Row(children: [
                Expanded(
                  child: Text.rich(TextSpan(style: TextStyle(fontSize: 13, color: p.ink2), children: [
                    const TextSpan(text: 'Còn '),
                    TextSpan(text: '$left', style: TextStyle(fontWeight: FontWeight.w700, color: p.ink)),
                    TextSpan(text: ' mục · từ $sources nguồn'),
                  ])),
                ),
<<<<<<< Updated upstream
                TextButton(onPressed: _acceptAll, child: const Text('Nhận tất cả ≥ 0,85')),
=======
                TextButton.icon(
                  onPressed: _acceptAll,
                  icon: const Icon(AppIcons.checkCheck, size: 18),
                  label: const Text('Nhận mục chắc chắn'),
                ),
>>>>>>> Stashed changes
              ]),
            ),
            Expanded(
              child: CardSwiper(
                key: ValueKey(_swiperKey),
                controller: _controller,
                cardsCount: items.length,
                initialIndex: _index.clamp(0, items.length - 1),
                numberOfCardsDisplayed: left < 3 ? left.clamp(1, 3) : 3,
                isLoop: false,
                allowedSwipeDirection: const AllowedSwipeDirection.only(left: true, right: true, up: true),
                padding: const EdgeInsets.fromLTRB(16, 8, 16, 20),
                backCardOffset: const Offset(0, 14),
                onSwipe: _onSwipe,
                onEnd: () {
                  if (mounted) setState(() => _finished = true);
                },
                cardBuilder: (context, index, h, v) => ReviewCard(item: items[index], k: data.kFactor, dx: h, dy: v),
              ),
            ),
            Padding(
<<<<<<< Updated upstream
              padding: const EdgeInsets.only(bottom: 6),
              child: Row(mainAxisAlignment: MainAxisAlignment.center, children: [
                _Round(
                    icon: LucideIcons.x,
                    tone: Tone.alert,
                    size: 62,
                    label: 'Bỏ',
                    onTap: () => _controller.swipe(CardSwiperDirection.left)),
                const SizedBox(width: 26),
                _Round(
                    icon: LucideIcons.pencil,
                    tone: Tone.suggest,
                    size: 50,
                    label: 'Sửa',
                    onTap: () => _controller.swipe(CardSwiperDirection.top)),
                const SizedBox(width: 26),
                _Round(
                    icon: LucideIcons.check,
                    tone: Tone.group,
                    size: 62,
                    label: 'Nhận',
                    onTap: () => _controller.swipe(CardSwiperDirection.right)),
              ]),
            ),
            Padding(
              padding: const EdgeInsets.only(bottom: 18),
              child: Row(mainAxisAlignment: MainAxisAlignment.center, children: [
                Text('← Bỏ', style: TextStyle(fontSize: 11.5, color: p.ink3)),
                const SizedBox(width: 40),
                Text('↑ Sửa', style: TextStyle(fontSize: 11.5, color: p.ink3)),
                const SizedBox(width: 40),
                Text('Nhận →', style: TextStyle(fontSize: 11.5, color: p.ink3)),
              ]),
=======
              padding: const EdgeInsets.only(bottom: 22),
              child: Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    _Round(
                        icon: AppIcons.x,
                        tone: Tone.alert,
                        size: 62,
                        label: 'Bỏ',
                        onTap: () => _controller.swipe(CardSwiperDirection.left)),
                    const SizedBox(width: 26),
                    _Round(
                        icon: AppIcons.pencil,
                        tone: Tone.suggest,
                        size: 50,
                        label: 'Sửa',
                        onTap: () => _controller.swipe(CardSwiperDirection.top)),
                    const SizedBox(width: 26),
                    _Round(
                        icon: AppIcons.check,
                        tone: Tone.group,
                        size: 62,
                        label: 'Nhận',
                        onTap: () => _controller.swipe(CardSwiperDirection.right)),
                  ]),
>>>>>>> Stashed changes
            ),
          ]);
        },
      ),
    );
  }
}

class _Round extends StatelessWidget {
  const _Round({required this.icon, required this.tone, required this.size, required this.label, required this.onTap});
  final IconData icon;
  final Tone tone;
  final double size;
  final String label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final p = context.flow;
    final border = tone == Tone.suggest ? p.line : p.base(tone);
    return Semantics(
      button: true,
      label: label,
      child: Material(
        color: p.surface,
        shape: CircleBorder(side: BorderSide(color: border, width: 2)),
        child: InkWell(
          customBorder: const CircleBorder(),
          onTap: onTap,
          child: SizedBox(
            width: size,
            height: size,
            child: Icon(icon, size: size * 0.48, color: p.strong(tone)),
          ),
        ),
      ),
    );
  }
}
