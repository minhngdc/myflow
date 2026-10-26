import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../core/ids.dart';
import '../../core/kit.dart';
import '../../core/theme.dart';
import '../../core/time_utils.dart';
import '../../domain/models.dart';
import '../../domain/tasks.dart';
import '../../state/providers.dart';
import '../widgets/mascot.dart';

/// Phạm vi khi sửa hoặc xoá một sự kiện lặp (V14 mục 4.1): không bao giờ âm thầm sửa cả chuỗi.
enum EditScope { one, future, all }

/// Hỏi phạm vi cho sự kiện lặp. Trả null khi huỷ.
Future<EditScope?> askScope(BuildContext context, {required String verb, required DateTime occStart}) {
  final p = context.flow;
  Widget option(EditScope s, IconData icon, String title, String sub) => ListTile(
        leading: Icon(icon, color: p.strong(Tone.klass)),
        title: Text(title, style: const TextStyle(fontWeight: FontWeight.w700)),
        subtitle: Text(sub),
        onTap: () => Navigator.pop(context, s),
      );
  return showModalBottomSheet<EditScope>(
    context: context,
    builder: (ctx) => SafeArea(
      child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(24, 0, 24, 8),
          child: Text('$verb sự kiện lặp', style: ctx.text.titleLarge),
        ),
        option(EditScope.one, LucideIcons.calendarDays, 'Chỉ lần này', '${weekdayName(occStart)}, ${dmy(occStart)}'),
        option(EditScope.future, LucideIcons.calendarArrowDown, 'Lần này và về sau', 'Các lần trước giữ nguyên'),
        option(EditScope.all, LucideIcons.calendarRange, 'Cả chuỗi', 'Mọi lần, kể cả đã qua'),
        const SizedBox(height: 12),
      ]),
    ),
  );
}

/// Snackbar có nút Hoàn tác (4–6 giây theo mục 9.2). Dùng ScaffoldMessenger đã lấy trước khi đóng màn.
/// [sticker]: hình nhân vật nhỏ bên trái (nhận lịch mới, xong việc), luôn kèm câu chữ.
void undoSnack(ScaffoldMessengerState messenger, String message, Future<void> Function() undo, {Sticker? sticker}) {
  messenger.hideCurrentSnackBar();
  messenger.showSnackBar(SnackBar(
    content: sticker == null ? Text(message) : StickerSnackContent(sticker: sticker, message: message),
    duration: const Duration(seconds: 5),
    // Có nút thì Flutter mặc định giữ snackbar mãi; Hoàn tác chỉ cần 4–6 giây (mục 9.2).
    persist: false,
    action: SnackBarAction(label: 'Hoàn tác', onPressed: () => undo()),
  ));
}

/// Đầu ngày của lần diễn ra, dùng làm mốc kết thúc chuỗi cũ khi tách "từ lần này về sau".
DateTime _cutBefore(DateTime occStart) => dateOnly(occStart).subtract(const Duration(seconds: 1));

/// Ghi thêm sự kiện mới, có Hoàn tác.
Future<void> createEvent(WidgetRef ref, ScaffoldMessengerState messenger, CalEvent e, {String? message}) async {
  final repo = await ref.read(repoProvider.future);
  await repo.insertEvent(e);
  ref.invalidate(appDataProvider);
  undoSnack(messenger, message ?? 'Đã thêm “${e.title}” vào lịch', () async {
    await repo.deleteEvent(e.id);
    ref.invalidate(appDataProvider);
  }, sticker: Sticker.newEvent);
}

/// Lưu sửa đổi một sự kiện. [updated] mang giờ của lần đang sửa ([occStart]); với sự kiện không lặp thì thay luôn.
/// Phạm vi [EditScope.one]: bỏ đúng lần đó và tạo một sự kiện riêng; [EditScope.future]: kết thúc chuỗi cũ trước
/// ngày đó và mở chuỗi mới; [EditScope.all]: sửa chuỗi gốc, giữ ngày bắt đầu chuỗi, áp giờ và thông tin mới.
Future<void> saveEventEdit(
  WidgetRef ref,
  ScaffoldMessengerState messenger, {
  required CalEvent original,
  required DateTime occStart,
  required CalEvent updated,
  EditScope scope = EditScope.all,
}) async {
  final repo = await ref.read(repoProvider.future);
  final before = await repo.snapshotEvent(original.id);
  final created = <String>[];
  await repo.transaction((tx) async {
    if (!original.recurring) {
      await tx.insertEvent(updated.copyWith(id: original.id));
      return;
    }
    switch (scope) {
      case EditScope.one:
        await tx.insertException(
            EventException(id: newId(), eventId: original.id, originalDate: dateOnly(occStart), action: 'cancel'));
        final id = newId();
        created.add(id);
        await tx.insertEvent(updated.copyWith(id: id, repeat: Repeat.none, lunar: false, clearUntil: true));
      case EditScope.future:
        await tx.insertEvent(original.copyWith(until: _cutBefore(occStart)));
        final id = newId();
        created.add(id);
        await tx.insertEvent(updated.copyWith(id: id));
      case EditScope.all:
        final dur = updated.end.difference(updated.start);
        final s = original.start;
        final ns = DateTime(s.year, s.month, s.day, updated.start.hour, updated.start.minute);
        await tx.insertEvent(updated.copyWith(id: original.id, start: ns, end: ns.add(dur)));
    }
  });
  ref.invalidate(appDataProvider);
  undoSnack(messenger, 'Đã lưu thay đổi', () async {
    for (final id in created) {
      await repo.deleteEvent(id);
    }
    if (before != null) await repo.restoreEvent(before);
    ref.invalidate(appDataProvider);
  });
}

/// Xoá theo phạm vi, có Hoàn tác.
Future<void> deleteEventScoped(
  WidgetRef ref,
  ScaffoldMessengerState messenger, {
  required CalEvent event,
  required DateTime occStart,
  EditScope scope = EditScope.all,
}) async {
  final repo = await ref.read(repoProvider.future);
  final before = await repo.snapshotEvent(event.id);
  if (!event.recurring || scope == EditScope.all) {
    await repo.deleteEvent(event.id);
    await repo.setSetting('cover_event_${event.id}', '');
  } else if (scope == EditScope.one) {
    await repo.insertException(
        EventException(id: newId(), eventId: event.id, originalDate: dateOnly(occStart), action: 'cancel'));
  } else {
    await repo.insertEvent(event.copyWith(until: _cutBefore(occStart)));
  }
  ref.invalidate(appDataProvider);
  final what = switch (scope) {
    EditScope.one when event.recurring => 'Đã xoá lần ${dm(occStart)}',
    EditScope.future when event.recurring => 'Đã xoá từ ${dm(occStart)} về sau',
    _ => 'Đã xoá “${event.title}”',
  };
  undoSnack(messenger, what, () async {
    if (before != null) await repo.restoreEvent(before);
    ref.invalidate(appDataProvider);
  });
}

/// Dời riêng lần này thêm [minutes] phút (mục 10: "Dời 30 phút"). Sự kiện lặp chỉ thêm một ngoại lệ dời.
Future<void> postponeOccurrence(WidgetRef ref, ScaffoldMessengerState messenger, Occurrence o,
    {int minutes = 30}) async {
  final repo = await ref.read(repoProvider.future);
  final before = await repo.snapshotEvent(o.event.id);
  final d = Duration(minutes: minutes);
  if (o.event.recurring) {
    await repo.insertException(EventException(
      id: newId(),
      eventId: o.event.id,
      originalDate: dateOnly(o.start),
      action: 'move',
      newStart: o.start.add(d),
      newEnd: o.end.add(d),
      newLocation: o.location,
    ));
  } else {
    await repo.insertEvent(o.event.copyWith(start: o.event.start.add(d), end: o.event.end.add(d)));
  }
  ref.invalidate(appDataProvider);
  undoSnack(messenger, 'Đã dời ${o.event.title} sang ${hm(o.start.add(d))}', () async {
    if (before != null) await repo.restoreEvent(before);
    ref.invalidate(appDataProvider);
  });
}

// ---- Việc cần làm ----

Future<void> saveTask(WidgetRef ref, ScaffoldMessengerState messenger, TaskItem t, {TaskItem? before}) async {
  final repo = await ref.read(repoProvider.future);
  await repo.upsertTask(t);
  ref.invalidate(appDataProvider);
  undoSnack(messenger, before == null ? 'Đã thêm việc “${t.title}”' : 'Đã lưu việc', () async {
    if (before == null) {
      await repo.deleteTask(t.id);
    } else {
      await repo.upsertTask(before);
    }
    ref.invalidate(appDataProvider);
  }, sticker: before == null ? Sticker.ready : null);
}

/// Đánh dấu xong / chưa xong một lần của việc. Việc lặp chỉ đánh dấu lần đó, các kỳ sau vẫn còn.
Future<void> toggleTaskDone(WidgetRef ref, ScaffoldMessengerState messenger, TaskOcc o) async {
  final repo = await ref.read(repoProvider.future);
  final t = o.task;
  final nowDone = !o.done;
  final next = t.repeat == Repeat.none
      ? t.copyWith(done: nowDone, completedAt: nowDone ? DateTime.now() : null)
      : t.copyWith(doneKeys: nowDone ? {...t.doneKeys, o.key} : ({...t.doneKeys}..remove(o.key)));
  await repo.upsertTask(next);
  ref.invalidate(appDataProvider);
  undoSnack(messenger, nowDone ? 'Đã xong “${t.title}”' : 'Đã đánh dấu chưa xong', () async {
    await repo.upsertTask(t);
    ref.invalidate(appDataProvider);
  }, sticker: nowDone ? Sticker.taskDone : null);
}

Future<void> deleteTask(WidgetRef ref, ScaffoldMessengerState messenger, TaskItem t) async {
  final repo = await ref.read(repoProvider.future);
  await repo.deleteTask(t.id);
  ref.invalidate(appDataProvider);
  undoSnack(messenger, 'Đã xoá việc “${t.title}”', () async {
    await repo.upsertTask(t);
    ref.invalidate(appDataProvider);
  });
}
