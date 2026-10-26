import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../core/theme.dart';
import '../../core/time_utils.dart';
import '../../data/app_data.dart';
import '../../domain/scene_state.dart';
import '../../domain/streaks.dart';
import '../../state/providers.dart';
import '../settings/companion_screen.dart';
import '../widgets/scene_view.dart';
import '../widgets/ui.dart';

/// Nhãn trạng thái hiện trên khung cảnh: thiếu dữ liệu thì "Chưa rõ", không tự phán nhẹ hay nặng (V15 mục 7).
String sceneLabel(SceneResult r, AppData data, DateTime now) {
  if (r.mood == SceneMood.normal && !data.weekMetrics(now).enoughData) return 'Chưa rõ';
  if (r.mood == SceneMood.busy && r.dream != null) return 'Chiến và mơ';
  return sceneMoodLabel(r.mood);
}

/// Khung cảnh tuần N8 ở Hôm nay (V15 mục 7): nhân vật diễn lại tuần của bạn từ dữ liệu lịch và việc. Không phải
/// ảnh nền app. Chạm để xem vì sao, phản hồi và xem thử các trạng thái khác.
class SceneCard extends ConsumerWidget {
  const SceneCard({super.key, required this.data, this.celebrating = false});
  final AppData data;
  final bool celebrating;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final now = DateTime.now();
    final r = data.scene(now, reading: ref.watch(readingProvider));
    final pose = celebrating ? poseForMood(SceneMood.celebrate) : poseOfResult(r, now);
    final label = celebrating ? 'Ăn mừng' : sceneLabel(r, data, now);
    final say = celebrating ? 'Xếp xong hết rồi!' : r.say;
    return N8Scene(
      bg: r.bg,
      pose: pose,
      say: say,
      semanticLabel: 'Khung cảnh tuần: $label. ${say.isEmpty ? '' : '$say. '}Chạm để xem vì sao.',
      badge: SceneBadge(label: label, icon: LucideIcons.sparkles, trailing: 'Vì sao?'),
      onTap: () => showSceneSheet(context, ref),
    );
  }
}

/// Bảng "Vì sao nhân vật thế này?": điều kiện đã khớp và số liệu dẫn tới, nút phản hồi chỉnh ngưỡng riêng, và
/// xem thử các trạng thái (có nhãn "Xem thử", không ghi gì vào dữ liệu).
Future<void> showSceneSheet(BuildContext context, WidgetRef ref) => showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      builder: (_) => const _SceneSheet(),
    );

class _SceneSheet extends ConsumerStatefulWidget {
  const _SceneSheet();

  @override
  ConsumerState<_SceneSheet> createState() => _SceneSheetState();
}

class _SceneSheetState extends ConsumerState<_SceneSheet> {
  SceneMood? _preview;
  bool _previewDream = false;

  static const _previewable = [
    (SceneMood.normal, false, 'Bình thường'),
    (SceneMood.chill, false, 'Thong thả'),
    (SceneMood.busy, false, 'Chiến'),
    (SceneMood.busy, true, 'Chiến và mơ'),
    (SceneMood.trip, false, 'Đi chơi'),
    (SceneMood.meetup, false, 'Hẹn hội'),
    (SceneMood.reading, false, 'Đọc ảnh'),
    (SceneMood.night, false, 'Đêm'),
    (SceneMood.celebrate, false, 'Ăn mừng'),
  ];

  Future<void> _feedback(AppData data, SceneResult r, String label) async {
    final repo = await ref.read(repoProvider.future);
    final now = DateTime.now();
    final before = data.theta;
    final after = WeekMetrics.adjustTheta(before, label);
    await repo.upsertWeekLabel(
      week: Streak.dayKey(startOfWeek(now)),
      appState: r.mood.name,
      userLabel: label,
      thetaBefore: before,
      thetaAfter: after,
    );
    await repo.setSetting('theta_user', '$after');
    await repo.setSetting('scene_feedback_${Streak.dayKey(startOfWeek(now))}', label);
    ref.invalidate(appDataProvider);
    if (!mounted) return;
    showFlowSnack(
        context,
        label == 'ok'
            ? 'Cảm ơn! Đã ghi: app đoán đúng tuần này.'
            : 'Đã ghi. Ngưỡng ngày bận của riêng bạn: ${(after * 100).round()}% giờ thức.');
  }

  @override
  Widget build(BuildContext context) {
    final data = ref.watch(appDataProvider).value;
    if (data == null) return const SizedBox(height: 200, child: LoadingView());
    final p = context.flow;
    final now = DateTime.now();
    final r = data.scene(now);
    final preview = _preview;
    final week = Streak.dayKey(startOfWeek(now));
    final fb = data.settings['scene_feedback_$week'];
    final dreamBg = r.dream ?? SceneBg.mountain;
    final bg = switch (preview) {
      null => r.bg,
      SceneMood.trip => r.trip == null ? SceneBg.beach : placeBg(r.trip!.event.place),
      SceneMood.meetup => SceneBg.cafe,
      _ => homeBg(data.homeBgId),
    };
    final pose = preview == null ? poseOfResult(r, now) : poseForMood(preview, dream: _previewDream);
    final label = preview == null ? sceneLabel(r, data, now) : sceneMoodLabel(preview);
    IconData whyIcon(String kind) => switch (kind) {
          'data' => LucideIcons.database,
          'due' => LucideIcons.hourglass,
          'relative' => LucideIcons.trendingUp,
          'trip' => LucideIcons.plane,
          'meetup' => LucideIcons.usersRound,
          _ => LucideIcons.gauge,
        };
    return DraggableScrollableSheet(
      expand: false,
      initialChildSize: 0.86,
      maxChildSize: 0.95,
      minChildSize: 0.5,
      builder: (context, scroll) =>
          ListView(controller: scroll, padding: const EdgeInsets.fromLTRB(20, 0, 20, 28), children: [
        Text('Vì sao nhân vật thế này?', style: context.text.titleLarge),
        const SizedBox(height: 4),
        Muted(
            preview == null
                ? 'Tự tính lúc ${hm(now)} từ lịch và việc trên máy. Đây là phép đo thử nghiệm, không phải nhãn tâm lý.'
                : 'Đang xem thử “$label”. Chỉ để xem, không ghi vào dữ liệu.',
            size: 13),
        const SizedBox(height: 12),
        N8Scene(
          bg: bg,
          pose: pose,
          say: preview == null ? r.say : null,
          badge: preview == null
              ? SceneBadge(label: label, icon: LucideIcons.sparkles)
              : SceneBadge(label: 'Xem thử · $label', icon: LucideIcons.eye, preview: true),
        ),
        if (preview == null) ...[
          const SizedBox(height: 14),
          ListGroup(children: [
            for (final w in r.why)
              ListRow(
                dense: true,
                lead: LeadIcon(w.matched ? LucideIcons.circleCheck : whyIcon(w.kind),
                    tone: w.matched ? Tone.group : Tone.neutral, size: 34),
                title: w.rule,
                subtitle: w.detail,
                titleColor: w.matched ? null : p.ink2,
              ),
          ]),
          if (r.dream != null) ...[
            const SizedBox(height: 10),
            NoteBox(
              icon: LucideIcons.cloud,
              tone: Tone.suggest,
              child: Text('Bong bóng mơ có từ chuyến đi “${r.trip?.event.title ?? 'sắp tới'}” '
                  '(${placeName(dreamBg)}). Xoá chuyến đi thì bong bóng mất.'),
            ),
          ],
          const SectionHeader('Tuần này đúng là vậy không?'),
          Wrap(spacing: 8, runSpacing: 8, children: [
            for (final (k, t) in const [('ok', 'Đúng'), ('lighter', 'Không nặng vậy'), ('heavier', 'Còn nặng hơn')])
              ChoiceChip(label: Text(t), selected: fb == k, onSelected: (_) => _feedback(data, r, k)),
          ]),
          const SizedBox(height: 6),
          Muted(
              'Ngưỡng ngày bận của riêng bạn: ${(data.theta * 100).round()}% giờ thức (dịch 5% mỗi lần sửa, '
              'trong khoảng 45–75%). Lưu trên máy, chỉ để app đoán sát hơn.',
              size: 12.5),
        ],
        const SectionHeader('Xem thử trạng thái'),
        Wrap(spacing: 8, runSpacing: 8, children: [
          for (final (m, dream, t) in _previewable)
            ChoiceChip(
              label: Text(t),
              selected: preview == m && _previewDream == dream,
              onSelected: (_) => setState(() {
                _preview = m;
                _previewDream = dream;
              }),
            ),
          if (preview != null)
            ActionChip(
              avatar: const Icon(LucideIcons.rotateCcw, size: 15),
              label: const Text('Về tự tính'),
              onPressed: () => setState(() => _preview = null),
            ),
        ]),
        const SizedBox(height: 18),
        ToneButton(
          label: 'Đổi nhân vật và Nền nhà',
          icon: LucideIcons.palette,
          soft: true,
          expand: true,
          onPressed: () {
            Navigator.pop(context);
            pushScreen(context, const CompanionScreen());
          },
        ),
      ]),
    );
  }
}

/// Tên điểm đến của nền chuyến đi.
String placeName(SceneBg bg) => switch (bg) {
      SceneBg.mountain => 'núi rừng',
      SceneBg.city => 'thành phố',
      _ => 'biển',
    };
