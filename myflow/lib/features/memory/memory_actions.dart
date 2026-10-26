import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:image_picker/image_picker.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

import '../../core/ids.dart';
import '../../core/theme.dart';
import '../../core/time_utils.dart';
import '../../data/app_data.dart';
import '../../data/repo.dart';
import '../../domain/models.dart';
import '../../domain/nudges.dart';
import '../../domain/streaks.dart';
import '../../state/providers.dart';
import '../widgets/mascot.dart';
import '../widgets/ui.dart';

/// Cảm xúc chọn nhanh cho khoảnh khắc.
const List<String> momentEmojis = ['😄', '🥰', '😌', '🤩', '😂', '😴', '😮‍💨', '🥲'];

/// Ghi lại trạng thái streak sau mỗi lần dữ liệu đổi hoặc mở app (N2). Trả về true nếu có ghi.
/// Ngày đạt "Hộp duyệt sạch": mở app và không còn mục chờ duyệt quá 24 giờ. Nhận hay bỏ đều như nhau.
Future<bool> syncStreaks(Repo repo, AppData data, {DateTime? now}) async {
  final t = now ?? DateTime.now();
  var changed = false;
  if ((data.settings['streak_since'] ?? '').isEmpty) {
    await repo.setSetting('streak_since', dateOnly(t).toIso8601String());
    changed = true;
  }
  final today = Streak.dayKey(t);
  if (Streak.inboxCleanNow(data.pending, t) && !data.cleanDays.contains(today)) {
    final keep = data.cleanDays.where((k) => k.compareTo(Streak.dayKey(addDays(t, -400))) > 0).toList()..add(today);
    await repo.setSetting('inbox_days', keep.join(','));
    changed = true;
  }
  final inbox = data.inboxStreak(t);
  if (inbox.best > (int.tryParse(data.settings['best_inbox'] ?? '') ?? 0)) {
    await repo.setSetting('best_inbox', '${inbox.best}');
    changed = true;
  }
  for (final team in data.teams) {
    final s = data.meetStreak(team, t);
    if (s.best > (int.tryParse(data.settings['best_meet_${team.id}'] ?? '') ?? 0)) {
      await repo.setSetting('best_meet_${team.id}', '${s.best}');
      changed = true;
    }
  }
  return changed;
}

Future<void> _setList(WidgetRef ref, String key, Set<String> Function(Set<String>) edit) async {
  final repo = await ref.read(repoProvider.future);
  final data = await ref.read(appDataProvider.future);
  final cur = (data.settings[key] ?? '').split(',').where((s) => s.isNotEmpty).toSet();
  await repo.setSetting(key, edit(cur).join(','));
  ref.invalidate(appDataProvider);
}

Future<void> _set(WidgetRef ref, String key, String value) async {
  final repo = await ref.read(repoProvider.future);
  await repo.setSetting(key, value);
  ref.invalidate(appDataProvider);
}

/// "Để sau": ẩn nhắc rủ nhóm này tới hết tuần (tối đa 1 nhắc mỗi nhóm mỗi tuần).
Future<void> snoozeNudge(WidgetRef ref, String teamId) =>
    _set(ref, 'nudge_snooze_$teamId', Nudges.weekKey(DateTime.now()));

/// Tắt hẳn nhắc rủ cho một nhóm (bật lại trong Cài đặt).
Future<void> turnOffNudge(WidgetRef ref, String teamId) => _setList(ref, 'nudge_off', (s) => s..add(teamId));

Future<void> turnOnNudge(WidgetRef ref, String teamId) => _setList(ref, 'nudge_off', (s) => s..remove(teamId));

/// Đánh dấu tuần này là kỳ nghỉ cho streak Hộp duyệt sạch (bấm lại để bỏ).
Future<void> togglePauseInboxWeek(WidgetRef ref) {
  final key = Streak.dayKey(startOfWeek(DateTime.now()));
  return _setList(ref, 'inbox_pause', (s) => s.contains(key) ? (s..remove(key)) : (s..add(key)));
}

/// Đánh dấu tháng này là kỳ nghỉ cho streak Hội gặp đều của một nhóm.
Future<void> togglePauseMeetMonth(WidgetRef ref, String teamId) {
  final key = Streak.monthKey(DateTime.now());
  return _setList(ref, 'meet_pause_$teamId', (s) => s.contains(key) ? (s..remove(key)) : (s..add(key)));
}

/// Bỏ qua lời hỏi "Hôm đó thế nào?" cho một buổi.
Future<void> skipMoment(WidgetRef ref, Occurrence o) => _setList(ref, 'moment_skip', (s) => s..add(o.key));

/// Lưu một khoảnh khắc. [photo] là đường dẫn ảnh tạm từ camera hoặc Photo Picker: chép vào bộ nhớ app.
Future<void> saveMoment(WidgetRef ref, {Occurrence? o, DateTime? day, String? emoji, String? photo, String? note}) async {
  final repo = await ref.read(repoProvider.future);
  final id = newId();
  String? stored;
  if (photo != null) {
    final dir = Directory(p.join((await getApplicationDocumentsDirectory()).path, 'moments'));
    await dir.create(recursive: true);
    stored = p.join(dir.path, '$id${p.extension(photo).isEmpty ? '.jpg' : p.extension(photo)}');
    await File(photo).copy(stored);
  }
  await repo.upsertMoment(Moment(
    id: id,
    eventId: o?.key,
    day: dateOnly(o?.start ?? day ?? DateTime.now()),
    photoPath: stored,
    emoji: emoji,
    note: note,
    createdAt: DateTime.now(),
  ));
  ref.invalidate(appDataProvider);
}

Future<void> deleteMoment(WidgetRef ref, Moment m) async {
  final repo = await ref.read(repoProvider.future);
  await repo.deleteMoment(m.id);
  final path = m.photoPath;
  if (path != null) {
    try {
      await File(path).delete();
    } catch (_) {}
  }
  ref.invalidate(appDataProvider);
}

/// Chụp hoặc chọn một tấm (nén còn khoảng 1280px) rồi lưu làm khoảnh khắc.
Future<bool> pickMomentPhoto(BuildContext context, WidgetRef ref, {Occurrence? o, DateTime? day, bool camera = true}) async {
  XFile? f;
  try {
    f = await ImagePicker().pickImage(
      source: camera ? ImageSource.camera : ImageSource.gallery,
      maxWidth: 1280,
      imageQuality: 80,
    );
  } catch (_) {
    if (context.mounted) showFlowSnack(context, 'Chưa mở được ${camera ? 'camera' : 'ảnh'}. Kiểm tra quyền trong cài đặt máy.');
    return false;
  }
  if (f == null) return false;
  await saveMoment(ref, o: o, day: day, photo: f.path);
  return true;
}

/// Bảng "Hôm đó thế nào?" (N3): một tấm ảnh hoặc một emoji, gắn vào ngày.
Future<void> showMomentSheet(BuildContext context, WidgetRef ref, {Occurrence? o, DateTime? day}) {
  final when = o?.start ?? day ?? DateTime.now();
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    builder: (ctx) {
      final p = ctx.flow;
      return SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 0, 20, 20),
          child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            CompanionSays(
              mood: CompanionMood.happy,
              text: o == null ? 'Thêm khoảnh khắc ${dayLabel(when, DateTime.now()).toLowerCase()}' : '${o.event.title}. Hôm đó thế nào?',
              sub: 'Một tấm ảnh hoặc một cảm xúc là đủ. Ảnh nằm trong máy, không gửi đi đâu.',
            ),
            const SizedBox(height: 18),
            Wrap(spacing: 8, runSpacing: 8, alignment: WrapAlignment.center, children: [
              for (final e in momentEmojis)
                Material(
                  color: p.surface2,
                  shape: const CircleBorder(),
                  child: InkWell(
                    customBorder: const CircleBorder(),
                    onTap: () async {
                      Navigator.pop(ctx);
                      await saveMoment(ref, o: o, day: day, emoji: e);
                      if (context.mounted) showFlowSnack(context, 'Đã gắn $e vào ngày ${dm(when)}');
                    },
                    child: SizedBox(width: 54, height: 54, child: Center(child: Text(e, style: const TextStyle(fontSize: 26)))),
                  ),
                ),
            ]),
            const SizedBox(height: 18),
            Row(children: [
              Expanded(
                child: ToneButton(
                  label: 'Chụp một tấm',
                  icon: LucideIcons.camera,
                  tone: Tone.suggest,
                  onPressed: () async {
                    Navigator.pop(ctx);
                    if (await pickMomentPhoto(context, ref, o: o, day: day) && context.mounted) {
                      showFlowSnack(context, 'Đã thêm ảnh vào tường ảnh ngày ${dm(when)}');
                    }
                  },
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: OutlinedButton.icon(
                  icon: const Icon(LucideIcons.image, size: 18),
                  label: const Text('Chọn ảnh'),
                  onPressed: () async {
                    Navigator.pop(ctx);
                    if (await pickMomentPhoto(context, ref, o: o, day: day, camera: false) && context.mounted) {
                      showFlowSnack(context, 'Đã thêm ảnh vào tường ảnh ngày ${dm(when)}');
                    }
                  },
                ),
              ),
            ]),
            if (o != null)
              TextButton(
                onPressed: () {
                  Navigator.pop(ctx);
                  skipMoment(ref, o);
                },
                child: const Text('Bỏ qua buổi này'),
              ),
          ]),
        ),
      );
    },
  );
}

/// Hình nhỏ của một khoảnh khắc: ảnh (nếu còn) hoặc emoji.
class MomentThumb extends StatelessWidget {
  const MomentThumb(this.m, {super.key, this.size = 44, this.radius = 12});
  final Moment m;
  final double size;
  final double radius;

  @override
  Widget build(BuildContext context) {
    final path = m.photoPath;
    final file = path == null ? null : File(path);
    if (file != null && file.existsSync()) {
      return ClipRRect(
        borderRadius: BorderRadius.circular(radius),
        child: Image.file(file, width: size, height: size, fit: BoxFit.cover, cacheWidth: (size * 3).round()),
      );
    }
    return Container(
      width: size,
      height: size,
      alignment: Alignment.center,
      decoration: BoxDecoration(color: context.flow.soft(Tone.suggest), borderRadius: BorderRadius.circular(radius)),
      child: Text(m.emoji ?? '✨', style: TextStyle(fontSize: size * 0.5)),
    );
  }
}
