import 'package:flutter/material.dart';
import 'package:flutter_card_swiper/flutter_card_swiper.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../core/theme.dart';
import '../../domain/models.dart';
import '../../state/providers.dart';
import 'edit_extraction_dialog.dart';
import 'review_card.dart';

/// Hộp Duyệt nhanh (A4): vuốt phải nhận, trái bỏ, lên để sửa.
class ReviewScreen extends ConsumerStatefulWidget {
  const ReviewScreen({super.key});

  @override
  ConsumerState<ReviewScreen> createState() => _ReviewScreenState();
}

class _ReviewScreenState extends ConsumerState<ReviewScreen> {
  final CardSwiperController _controller = CardSwiperController();
  List<Extraction>? _items; // giữ cố định danh sách trong lúc vuốt
  List<CalEvent> _events = const [];
  bool _finished = false;

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  void _snack(String text) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(text)));
  }

  Future<bool> _onSwipe(int previousIndex, int? currentIndex, CardSwiperDirection direction) async {
    final items = _items;
    if (items == null || previousIndex >= items.length) return false;
    final x = items[previousIndex];
    final capture = ref.read(captureProvider);
    final repo = await ref.read(repoProvider.future);

    if (direction == CardSwiperDirection.left) {
      await repo.setExtractionState(x.id, 'rejected');
      return true;
    }
    if (direction == CardSwiperDirection.top) {
      if (!mounted) return false;
      final edited = await showEditExtractionDialog(context, x, _events);
      if (edited == null) return false;
      await repo.updateExtraction(edited);
      final err = await capture.apply(edited);
      if (err != null) {
        _snack(err);
        return false;
      }
      return true;
    }
    if (direction == CardSwiperDirection.right) {
      final err = await capture.apply(x);
      if (err != null) {
        _snack(err);
        return false;
      }
      return true;
    }
    return false;
  }

  @override
  Widget build(BuildContext context) {
    final async = ref.watch(appDataProvider);
    return Scaffold(
      appBar: AppBar(title: const Text('Duyệt nhanh')),
      body: async.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (e, _) => Center(child: Text('$e')),
        data: (data) {
          _items ??= List<Extraction>.from(data.pending);
          _events = data.events;
          final items = _items!;
          if (items.isEmpty || _finished) return const _Done();
          return Column(
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
                child: Text('Vuốt phải để nhận, trái để bỏ, lên để sửa. Mục độ tin cậy thấp hiện trước.',
                    style: Theme.of(context).textTheme.bodySmall),
              ),
              Expanded(
                child: CardSwiper(
                  controller: _controller,
                  cardsCount: items.length,
                  numberOfCardsDisplayed: items.length < 3 ? items.length : 3,
                  isLoop: false,
                  onSwipe: _onSwipe,
                  onEnd: () {
                    ref.invalidate(appDataProvider);
                    if (mounted) setState(() => _finished = true);
                  },
                  cardBuilder: (context, index, h, v) => ReviewCard(item: items[index]),
                ),
              ),
              Padding(
                padding: const EdgeInsets.only(bottom: 24),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                  children: [
                    _RoundAction(icon: LucideIcons.x, label: 'Bỏ', color: FlowColors.alert,
                        onTap: () => _controller.swipe(CardSwiperDirection.left)),
                    _RoundAction(icon: LucideIcons.pencil, label: 'Sửa', color: FlowColors.ink,
                        onTap: () => _controller.swipe(CardSwiperDirection.top)),
                    _RoundAction(icon: LucideIcons.check, label: 'Nhận', color: FlowColors.group,
                        onTap: () => _controller.swipe(CardSwiperDirection.right)),
                  ],
                ),
              ),
            ],
          );
        },
      ),
    );
  }
}

class _RoundAction extends StatelessWidget {
  const _RoundAction({required this.icon, required this.label, required this.color, required this.onTap});
  final IconData icon;
  final String label;
  final Color color;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          IconButton.outlined(
            onPressed: onTap,
            icon: Icon(icon, color: color),
            style: IconButton.styleFrom(side: BorderSide(color: color, width: 1.5), padding: const EdgeInsets.all(14)),
          ),
          const SizedBox(height: 4),
          Text(label),
        ],
      );
}

class _Done extends StatelessWidget {
  const _Done();

  @override
  Widget build(BuildContext context) => Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(LucideIcons.circleCheck, size: 48, color: FlowColors.group),
            const SizedBox(height: 12),
            const Text('Đã xếp xong'),
            const SizedBox(height: 12),
            OutlinedButton(onPressed: () => Navigator.pop(context), child: const Text('Về lịch')),
          ],
        ),
      );
}
