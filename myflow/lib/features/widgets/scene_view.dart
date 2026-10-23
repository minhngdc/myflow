import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../core/theme.dart';
import '../../core/time_utils.dart';
import '../../data/app_data.dart';
import '../../domain/nudges.dart';
import '../../domain/scene_state.dart';
import '../../state/providers.dart';
import 'scene_svg.dart';
import 'ui.dart';

/// Ngọn lửa streak (N2): số luôn đi kèm một ngọn lửa có hình thái.
class FlameIcon extends StatelessWidget {
  const FlameIcon(this.stage, {super.key, this.size = 20});
  final FlameStage stage;
  final double size;

  @override
  Widget build(BuildContext context) => SizedBox.square(
        dimension: size,
        child: SvgPicture.string(flameSvg(stage), width: size, height: size),
      );
}

/// Chip lửa: ngọn lửa + số kỳ + nhãn ("3 tuần", "kỷ lục 4"). Lửa nhạt thì kèm đồng hồ cát.
class FlameChip extends StatelessWidget {
  const FlameChip(this.stage, {super.key, this.count, this.label, this.onScene = false});
  final FlameStage stage;
  final int? count;
  final String? label;

  /// Đặt trên khung cảnh (nền giấy kem, chữ nâu).
  final bool onScene;

  @override
  Widget build(BuildContext context) {
    final p = context.flow;
    final fg = onScene
        ? (stage == FlameStage.blue ? const Color(0xFF1D4FB8) : const Color(0xFF5A2E10))
        : (stage == FlameStage.blue ? p.strong(Tone.klass) : p.strong(Tone.deadline));
    final muted = stage == FlameStage.ember || stage == FlameStage.faint;
    return Container(
      padding: const EdgeInsets.fromLTRB(4, 2, 9, 2),
      decoration: BoxDecoration(
        color: onScene ? const Color(0xEBFFFDF6) : (muted ? p.surface2 : p.soft(Tone.deadline)),
        borderRadius: BorderRadius.circular(999),
        border: onScene ? Border.all(color: const Color(0x2E3B2A20)) : null,
      ),
      child: Row(mainAxisSize: MainAxisSize.min, children: [
        FlameIcon(stage, size: 18),
        if (count != null) ...[
          const SizedBox(width: 2),
          Text('$count',
              style: TextStyle(
                  fontSize: 12.5,
                  fontWeight: FontWeight.w800,
                  color: muted ? (onScene ? const Color(0xFF7A5A44) : p.ink2) : fg,
                  fontFeatures: const [FontFeature.tabularFigures()])),
        ],
        if (label != null) ...[
          const SizedBox(width: 3),
          Text(label!,
              style: TextStyle(
                  fontSize: 11.5, fontWeight: FontWeight.w700, color: (muted ? p.ink2 : fg).withValues(alpha: 0.85))),
        ],
        if (stage == FlameStage.faint) ...[
          const SizedBox(width: 3),
          Icon(LucideIcons.hourglass, size: 12, color: onScene ? const Color(0xFF7A5A44) : p.ink2),
        ],
      ]),
    );
  }
}

/// Đầu nhân vật trong ô vuông (chọn bạn đồng hành, bản đồ giờ rảnh, tường ảnh).
class AvatarHead extends StatelessWidget {
  const AvatarHead({super.key, required this.species, required this.color, this.size = 40, this.pose = Pose.normal});
  final String species;
  final int color;
  final double size;
  final Pose pose;

  @override
  Widget build(BuildContext context) => SizedBox.square(
        dimension: size,
        child: SvgPicture.string(avatarHeadSvg(species, color, pose: pose), width: size, height: size),
      );
}

/// Khung cảnh 2:1 (320×150) vẽ từ SVG.
class SceneArt extends StatelessWidget {
  const SceneArt(this.svg, {super.key, this.label});
  final String svg;
  final String? label;

  @override
  Widget build(BuildContext context) => AspectRatio(
        aspectRatio: 320 / 150,
        child: SvgPicture.string(svg, fit: BoxFit.cover, semanticsLabel: label),
      );
}

/// Khung cảnh tuần ở đầu màn Hôm nay (N8): nhân vật của bạn diễn lại tuần, Ghim là tờ note trên tường và là
/// nhân vật duy nhất nói. Bấm vào cảnh để xem vì sao.
class SceneCard extends StatelessWidget {
  const SceneCard({
    super.key,
    required this.scene,
    required this.species,
    required this.color,
    this.flame,
    this.flameCount,
    this.onTap,
    this.preview,
    this.compact = false,
  });
  final SceneResult scene;
  final String species;
  final int color;
  final FlameStage? flame;
  final int? flameCount;
  final VoidCallback? onTap;
  final String? preview;
  final bool compact;

  @override
  Widget build(BuildContext context) {
    final p = context.flow;
    final mood = scene.mood;
    final svg = sceneSvg(mood: mood, bg: scene.bg, species: species, color: color, dream: scene.dream);
    final say = scene.say;
    final r = BorderRadius.circular(24);
    return Semantics(
      button: onTap != null,
      label: 'Khung cảnh tuần: ${sceneMoodLabel(mood)}. ${say.isEmpty ? '' : say} Bấm để xem vì sao',
      child: DecoratedBox(
        decoration: BoxDecoration(borderRadius: r, boxShadow: p.liftShadow),
        child: ClipRRect(
          borderRadius: r,
          child: Material(
            color: const Color(0xFFF6EBD9),
            child: InkWell(
              onTap: onTap,
              child: Stack(children: [
                AnimatedSwitcher(
                  duration: const Duration(milliseconds: 420),
                  switchInCurve: Curves.easeOutCubic,
                  child: SceneArt(svg, key: ValueKey('${mood.name}|${scene.bg.name}|$species|$color|${scene.dream}')),
                ),
                if (say.isNotEmpty && !compact)
                  Positioned(
                    left: 0,
                    top: 0,
                    right: 0,
                    child: LayoutBuilder(
                      builder: (ctx, c) => Padding(
                        padding: EdgeInsets.only(left: c.maxWidth * 0.135, top: c.maxWidth * 0.028),
                        child: Align(
                          alignment: Alignment.topLeft,
                          child: ConstrainedBox(
                            constraints: BoxConstraints(maxWidth: c.maxWidth * 0.42),
                            child: _Bubble(say),
                          ),
                        ),
                      ),
                    ),
                  ),
                if (flame != null && flame != FlameStage.none)
                  // Góc dưới trái là sàn nhà: không che bong bóng mơ hay cửa sổ ở góc trên.
                  Positioned(
                    left: 10,
                    bottom: preview != null ? 44 : 10,
                    child: FlameChip(flame!, count: flameCount, label: 'tuần', onScene: true),
                  ),
                if (preview != null)
                  Positioned(
                    left: 10,
                    bottom: 10,
                    child: Container(
                      padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 3),
                      decoration: BoxDecoration(color: const Color(0xC71B2340), borderRadius: BorderRadius.circular(9)),
                      child: Text(preview!,
                          style: const TextStyle(color: Colors.white, fontSize: 11.5, fontWeight: FontWeight.w800)),
                    ),
                  ),
                if (onTap != null)
                  Positioned(
                    right: 10,
                    bottom: 10,
                    child: Container(
                      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                      decoration: BoxDecoration(color: const Color(0xD9FFFDF6), borderRadius: BorderRadius.circular(9)),
                      child: const Row(mainAxisSize: MainAxisSize.min, children: [
                        Icon(LucideIcons.info, size: 12, color: Color(0xFF5A4636)),
                        SizedBox(width: 4),
                        Text('Vì sao?',
                            style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.w800, color: Color(0xFF5A4636))),
                      ]),
                    ),
                  ),
              ]),
            ),
          ),
        ),
      ),
    );
  }
}

class _Bubble extends StatelessWidget {
  const _Bubble(this.text);
  final String text;

  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
        decoration: BoxDecoration(
          color: const Color(0xFFFFFDF6),
          borderRadius: const BorderRadius.only(
            topLeft: Radius.circular(12),
            topRight: Radius.circular(12),
            bottomRight: Radius.circular(12),
            bottomLeft: Radius.circular(3),
          ),
          border: Border.all(color: const Color(0xFF3B2A20), width: 1.5),
          boxShadow: const [BoxShadow(color: Color(0x263B2A20), offset: Offset(0, 2))],
        ),
        child: Text(text,
            style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700, color: Color(0xFF2A2018), height: 1.3)),
      );
}

/// Bảng "Vì sao nhân vật thế này?" (mục 6): in lại điều kiện đã khớp, cho sửa cảm nhận tuần, xem trước trạng thái,
/// đổi bạn đồng hành. Không có trạng thái buồn hay kiệt sức; không nuôi, không tiền tệ, không mở khoá.
Future<void> showSceneWhySheet(BuildContext context) => showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      builder: (_) => const _SceneWhySheet(),
    );

class _SceneWhySheet extends ConsumerStatefulWidget {
  const _SceneWhySheet();

  @override
  ConsumerState<_SceneWhySheet> createState() => _SceneWhySheetState();
}

class _SceneWhySheetState extends ConsumerState<_SceneWhySheet> {
  SceneMood? _preview;

  Future<void> _feedback(AppData data, SceneResult r, String label) async {
    final repo = await ref.read(repoProvider.future);
    final before = data.theta;
    final after = WeekMetrics.adjustTheta(before, label);
    await repo.upsertWeekLabel(
      week: Nudges.weekKey(DateTime.now()),
      appState: r.mood.name,
      userLabel: label,
      thetaBefore: before,
      thetaAfter: after,
    );
    await repo.setSetting('theta_user', '$after');
    await repo.setSetting('week_fb_${Nudges.weekKey(DateTime.now())}', label);
    ref.invalidate(appDataProvider);
    if (mounted) {
      showFlowSnack(
          context,
          label == 'ok'
              ? 'Cảm ơn bạn. App giữ cách đo hiện tại.'
              : 'Đã chỉnh ngưỡng ngày bận của riêng bạn thành ${(after * 100).round()}%.');
    }
  }

  Future<void> _set(String key, String value) async {
    final repo = await ref.read(repoProvider.future);
    await repo.setSetting(key, value);
    ref.invalidate(appDataProvider);
  }

  @override
  Widget build(BuildContext context) {
    final data = ref.watch(appDataProvider).value;
    if (data == null) return const SizedBox(height: 200, child: LoadingView());
    final p = context.flow;
    final now = DateTime.now();
    final auto = data.scene(now);
    final mood = _preview ?? auto.mood;
    final shown = _preview == null
        ? auto
        : SceneResult(
            mood: mood,
            bg: switch (mood) {
              SceneMood.trip => auto.trip == null ? SceneBg.beach : placeBg(auto.trip!.event.place),
              SceneMood.meetup => SceneBg.cafe,
              _ => homeBg(data.homeBgId),
            },
            dream: mood == SceneMood.busy
                ? (auto.dream ?? (auto.trip == null ? null : placeBg(auto.trip!.event.place)))
                : null,
            trip: auto.trip,
            why: auto.why,
            say: '',
          );
    final fb = data.settings['week_fb_${Nudges.weekKey(now)}'];
    return DraggableScrollableSheet(
      expand: false,
      initialChildSize: 0.86,
      maxChildSize: 0.95,
      builder: (_, scroll) => ListView(
        controller: scroll,
        padding: const EdgeInsets.fromLTRB(20, 0, 20, 28),
        children: [
          Text('Vì sao nhân vật thế này?', style: context.text.titleLarge),
          const SizedBox(height: 12),
          SceneCard(scene: shown, species: data.avatarSpecies, color: data.avatarColor, compact: _preview != null),
          const SizedBox(height: 12),
          Row(children: [
            ToneChip(sceneMoodLabel(mood), tone: Tone.suggest, icon: LucideIcons.sparkles),
            const SizedBox(width: 8),
            Expanded(
                child:
                    Muted(_preview == null ? 'Tự tính lúc ${hm(now)} từ lịch trên máy' : 'Đang xem trước', size: 12.5)),
          ]),
          if (_preview == null) ...[
            const SizedBox(height: 10),
            FlowCard(
              padding: const EdgeInsets.fromLTRB(14, 6, 14, 6),
              child: Column(children: [
                for (final (i, w) in auto.why.indexed) ...[
                  if (i > 0) Divider(height: 1, color: p.line),
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: 10),
                    child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      Icon(w.matched ? LucideIcons.circleCheck : LucideIcons.circleMinus,
                          size: 19, color: w.matched ? p.strong(Tone.group) : p.ink3),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                          Text(w.rule,
                              style: TextStyle(fontSize: 13.5, fontWeight: FontWeight.w700, color: p.ink, height: 1.3)),
                          const SizedBox(height: 2),
                          Muted(w.detail, size: 12.5),
                        ]),
                      ),
                    ]),
                  ),
                ],
              ]),
            ),
            if (auto.trip != null && (auto.dream != null || auto.mood == SceneMood.trip))
              NoteBox.text(
                'Bong bóng ${auto.trip!.event.place ?? 'chuyến đi'} có từ ảnh vé bạn đã nhận trên thẻ duyệt. Bỏ vé thì bong bóng mất.',
                icon: LucideIcons.ticket,
                margin: const EdgeInsets.only(bottom: 12),
              ),
            Text('Tuần này đúng là vậy không?', style: context.text.titleSmall?.copyWith(fontWeight: FontWeight.w800)),
            const SizedBox(height: 8),
            Wrap(spacing: 8, runSpacing: 8, children: [
              for (final (k, t) in const [('ok', 'Đúng'), ('lighter', 'Không nặng vậy'), ('heavier', 'Còn nặng hơn')])
                ChoiceChip(
                  label: Text(t),
                  selected: fb == k,
                  onSelected: (_) => _feedback(data, auto, k),
                ),
            ]),
            const SizedBox(height: 6),
            Muted(
                'Ngưỡng ngày bận của riêng bạn: ${(data.theta * 100).round()}% giờ thức (dịch 5% mỗi lần sửa, '
                'trong khoảng 45–75%). Câu trả lời chỉ lưu trên máy.',
                size: 12),
          ],
          const SectionHeader('Xem trước trạng thái'),
          Wrap(spacing: 6, runSpacing: 6, children: [
            for (final m in const [
              SceneMood.normal,
              SceneMood.busy,
              SceneMood.chill,
              SceneMood.trip,
              SceneMood.meetup,
              SceneMood.reading,
              SceneMood.night,
              SceneMood.celebrate,
              SceneMood.milestone,
            ])
              ChoiceChip(
                label: Text(sceneMoodLabel(m)),
                selected: mood == m && _preview != null,
                onSelected: (_) => setState(() => _preview = m),
              ),
            if (_preview != null)
              ActionChip(
                avatar: const Icon(LucideIcons.rotateCcw, size: 15),
                label: const Text('Về tự tính'),
                onPressed: () => setState(() => _preview = null),
              ),
          ]),
          const SectionHeader('Bạn đồng hành'),
          CompanionPicker(
            species: data.avatarSpecies,
            color: data.avatarColor,
            home: data.homeBgId,
            onSpecies: (v) => _set('avatar_species', v),
            onColor: (v) => _set('avatar_color', '$v'),
            onHome: (v) => _set('home_bg', v),
          ),
        ],
      ),
    );
  }
}

/// Chọn bạn đồng hành: loài, màu áo, nền "nhà" (chọn một lần, sửa lại được; không mở khoá, không tiền tệ).
class CompanionPicker extends StatelessWidget {
  const CompanionPicker({
    super.key,
    required this.species,
    required this.color,
    required this.home,
    required this.onSpecies,
    required this.onColor,
    required this.onHome,
    this.previewScene = true,
  });
  final String species;
  final int color;
  final String home;
  final ValueChanged<String> onSpecies;
  final ValueChanged<int> onColor;
  final ValueChanged<String> onHome;
  final bool previewScene;

  @override
  Widget build(BuildContext context) {
    final p = context.flow;
    Widget label(String t) => Padding(
          padding: const EdgeInsets.only(bottom: 8, top: 4),
          child: Text(t, style: TextStyle(fontSize: 13, fontWeight: FontWeight.w800, color: p.ink2)),
        );
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      label('Nhân vật'),
      Row(children: [
        for (final e in speciesNames.entries)
          Expanded(
            child: Padding(
              padding: const EdgeInsets.only(right: 8),
              child: _PickTile(
                selected: species == e.key,
                onTap: () => onSpecies(e.key),
                child: Column(children: [
                  AvatarHead(species: e.key, color: color, size: 52),
                  const SizedBox(height: 4),
                  Text(e.value, style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700, color: p.ink)),
                ]),
              ),
            ),
          ),
      ]),
      label('Màu áo'),
      Row(children: [
        for (var i = 0; i < hoodColors.length; i++)
          Padding(
            padding: const EdgeInsets.only(right: 12),
            child: Semantics(
              button: true,
              selected: color == i,
              label: 'Áo ${hoodNames[i]}',
              child: InkResponse(
                onTap: () => onColor(i),
                radius: 24,
                child: AnimatedContainer(
                  duration: const Duration(milliseconds: 160),
                  width: 36,
                  height: 36,
                  decoration: BoxDecoration(
                    color: Color(int.parse('FF${hoodColors[i].substring(1)}', radix: 16)),
                    shape: BoxShape.circle,
                    border: Border.all(color: color == i ? p.base(Tone.klass) : p.surface, width: 3),
                    boxShadow: color == i ? p.cardShadow : null,
                  ),
                  child: color == i ? const Icon(LucideIcons.check, size: 18, color: Color(0xFF3B2A20)) : null,
                ),
              ),
            ),
          ),
      ]),
      label('Nền nhà'),
      Wrap(spacing: 8, runSpacing: 8, children: [
        for (final e in homeNames.entries)
          ChoiceChip(label: Text(e.value), selected: home == e.key, onSelected: (_) => onHome(e.key)),
      ]),
      if (previewScene) ...[
        const SizedBox(height: 12),
        ClipRRect(
          borderRadius: BorderRadius.circular(18),
          child: SceneArt(sceneSvg(mood: SceneMood.normal, bg: homeBg(home), species: species, color: color)),
        ),
      ],
    ]);
  }
}

class _PickTile extends StatelessWidget {
  const _PickTile({required this.selected, required this.onTap, required this.child});
  final bool selected;
  final VoidCallback onTap;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final p = context.flow;
    return Semantics(
      button: true,
      selected: selected,
      child: Material(
        color: selected ? p.soft(Tone.klass) : p.surface,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(16),
          side: BorderSide(color: selected ? p.base(Tone.klass) : p.line, width: selected ? 2 : 1),
        ),
        child: InkWell(
          onTap: onTap,
          customBorder: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
          child: Padding(padding: const EdgeInsets.symmetric(vertical: 10), child: child),
        ),
      ),
    );
  }
}
