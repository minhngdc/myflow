import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../core/kit.dart';
import '../../core/theme.dart';
import '../../domain/scene_state.dart';
import '../../state/providers.dart';
import '../today/scene_card.dart';
import '../widgets/mascot.dart';
import '../widgets/scene_view.dart';
import '../widgets/ui.dart';
import 'appearance_screen.dart';

/// Bạn đồng hành và Nền nhà (V15 mục 7, 7.1): một nhân vật duy nhất (mèo, cún, bạn nam, bạn nữ), Nền nhà của khung
/// cảnh N8 và ảnh đại diện tròn. Nền nhà chỉ đổi căn phòng phía sau nhân vật; hình nền toàn app nằm ở Giao diện.
/// Không nuôi, không tiền tệ, không mở khoá.
class CompanionScreen extends ConsumerWidget {
  const CompanionScreen({super.key});

  Future<void> _set(WidgetRef ref, String key, String value) async {
    HapticFeedback.selectionClick();
    final repo = await ref.read(repoProvider.future);
    await repo.setSetting(key, value);
    ref.invalidate(appDataProvider);
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final data = ref.watch(appDataProvider).value;
    if (data == null) return const Scaffold(body: LoadingView());
    final p = context.flow;
    final now = DateTime.now();
    final r = data.scene(now);
    return Scaffold(
      appBar: AppBar(title: const Text('Bạn đồng hành và Nền nhà')),
      body: FlowList(bottom: 40, children: [
        FadeSlideIn(
          child: N8Scene(
            bg: r.mood == SceneMood.trip || r.mood == SceneMood.meetup ? r.bg : homeBg(data.homeBgId),
            pose: poseOfResult(r, now),
            say: r.say.isEmpty ? 'Mình ở đây nè!' : r.say,
            badge: SceneBadge(label: sceneLabel(r, data, now), icon: LucideIcons.sparkles, trailing: 'Vì sao?'),
            onTap: () => showSceneSheet(context, ref),
          ),
        ),
        const SizedBox(height: 6),
        const Muted('Trạng thái tự tính từ lịch và việc đã lưu. Chạm khung cảnh để xem vì sao hoặc xem thử.',
            size: 12.5),
        const SizedBox(height: 10),
        FlowCard(
          child: CompanionPicker(
            species: data.avatarSpecies,
            home: data.homeBgId,
            previewScene: false,
            onSpecies: (v) async {
              await _set(ref, 'avatar_species', v);
              // Ảnh đại diện chưa chọn riêng thì đổi theo nhân vật.
              if (!data.settings.containsKey('profile_avatar')) return;
              if (data.profileAvatar == Kit.defaultAvatar(data.avatarSpecies)) {
                await _set(ref, 'profile_avatar', Kit.defaultAvatar(v));
              }
            },
            onHome: (v) => _set(ref, 'home_bg', v),
          ),
        ),
        const SectionHeader('Ảnh đại diện'),
        FlowCard(
          padding: const EdgeInsets.fromLTRB(12, 14, 12, 10),
          child: Wrap(spacing: 10, runSpacing: 12, alignment: WrapAlignment.center, children: [
            for (final a in Kit.avatars)
              Semantics(
                button: true,
                selected: data.profileAvatar == a,
                label: 'Ảnh đại diện $a',
                child: GestureDetector(
                  onTap: () => _set(ref, 'profile_avatar', a),
                  child: AnimatedContainer(
                    duration: const Duration(milliseconds: 200),
                    curve: Curves.easeOutBack,
                    padding: const EdgeInsets.all(3),
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      border: Border.all(
                          color: data.profileAvatar == a ? p.base(Tone.klass) : Colors.transparent, width: 2.5),
                    ),
                    child: AnimatedScale(
                      scale: data.profileAvatar == a ? 1.06 : 1,
                      duration: const Duration(milliseconds: 200),
                      child: ProfileAvatar(avatar: a, size: 52, ring: false),
                    ),
                  ),
                ),
              ),
          ]),
        ),
        const SectionHeader('Hiển thị'),
        ListGroup(children: [
          SwitchListTile(
            value: data.sceneOn,
            secondary: const LeadIcon(LucideIcons.image, tone: Tone.suggest, size: 34),
            title: const Text('Khung cảnh tuần ở Hôm nay', style: TextStyle(fontWeight: FontWeight.w700)),
            subtitle: const Text('Tắt thì Hôm nay chỉ còn lời chào và danh sách'),
            onChanged: (v) => _set(ref, 'scene_on', v ? '1' : '0'),
          ),
          SwitchListTile(
            value: data.mascot,
            secondary: const LeadIcon(LucideIcons.smile, tone: Tone.deadline, size: 34),
            title: const Text('Hiện nhân vật trong app', style: TextStyle(fontWeight: FontWeight.w700)),
            subtitle: const Text('Sticker trạng thái, lời nhắn nhỏ. Tắt thì chỉ còn chữ'),
            onChanged: (v) => _set(ref, 'mascot', v ? '1' : '0'),
          ),
        ]),
        const SizedBox(height: 12),
        NoteBox(
          icon: LucideIcons.wallpaper,
          child: Row(children: [
            const Expanded(child: Text('Nền nhà chỉ đổi căn phòng sau nhân vật. Hình nền cả app chỉnh ở Giao diện.')),
            TextButton(
              onPressed: () => pushScreen(context, const AppearanceScreen()),
              child: const Text('Giao diện'),
            ),
          ]),
        ),
        const SizedBox(height: 8),
        const Muted('Khi máy bật giảm chuyển động, nhân vật đứng yên; trạng thái vẫn hiện bằng chữ.', size: 12.5),
      ]),
    );
  }
}
