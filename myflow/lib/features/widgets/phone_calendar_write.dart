import 'package:device_calendar/device_calendar.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../core/theme.dart';
import '../../domain/models.dart';
import '../../services/device_calendar_service.dart';
import '../../state/providers.dart';
import 'ui.dart';

/// Hộp chọn lịch điện thoại để ghi (F2, T19). Nhớ lựa chọn trong Cài đặt nếu người dùng muốn.
Future<String?> pickWriteCalendar(BuildContext context, WidgetRef ref, {bool forceAsk = false}) async {
  final messenger = ScaffoldMessenger.of(context);
  final svc = DeviceCalendarService();
  if (!await svc.ensurePermission()) {
    messenger.showSnackBar(const SnackBar(content: Text('Cần quyền Lịch. Mở Cài đặt điện thoại để cho phép.')));
    return null;
  }
  final data = await ref.read(appDataProvider.future);
  final cals = await svc.writableCalendars();
  if (cals.isEmpty) {
    messenger.showSnackBar(const SnackBar(content: Text('Điện thoại chưa có lịch nào cho phép ghi.')));
    return null;
  }
  final saved = data.writeCalendarId;
  if (!forceAsk && saved != null && cals.any((c) => c.id == saved)) return saved;
  if (!context.mounted) return null;
  var remember = true;
  final picked = await showModalBottomSheet<String>(
    context: context,
    isScrollControlled: true,
    builder: (ctx) => StatefulBuilder(
      builder: (ctx, setState) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 0, 20, 20),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text('Ghi vào lịch nào?', style: ctx.text.titleMedium),
              const SizedBox(height: 4),
              const Muted('MyFlow chỉ ghi buổi bạn chọn. Không đọc tiêu đề các sự kiện khác.'),
              const SizedBox(height: 12),
              Flexible(
                child: SingleChildScrollView(
                  child: ListGroup(children: [
                    for (final Calendar c in cals)
                      ListRow(
                        lead: LeadIcon(LucideIcons.calendar, tone: c.id == saved ? Tone.klass : Tone.neutral),
                        title: c.name ?? 'Lịch',
                        subtitle: c.accountName,
                        chevron: true,
                        onTap: () => Navigator.pop(ctx, c.id),
                      ),
                  ]),
                ),
              ),
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                value: remember,
                onChanged: (v) => setState(() => remember = v),
                title: const Text('Nhớ lựa chọn này'),
                subtitle: const Text('Đổi lại trong Cài đặt → Lịch điện thoại'),
              ),
            ],
          ),
        ),
      ),
    ),
  );
  if (picked != null && remember) {
    final repo = await ref.read(repoProvider.future);
    await repo.setSetting('write_calendar', picked);
    ref.invalidate(appDataProvider);
  }
  return picked;
}

/// Ghi các sự kiện sang lịch điện thoại và báo kết quả.
Future<void> writeEventsToPhone(BuildContext context, WidgetRef ref, List<CalEvent> events) async {
  final messenger = ScaffoldMessenger.of(context);
  final id = await pickWriteCalendar(context, ref);
  if (id == null) return;
  final n = await DeviceCalendarService().exportEvents(id, events);
  messenger.showSnackBar(SnackBar(
    content: Text(n == 0 ? 'Chưa ghi được. Kiểm tra quyền Lịch.' : 'Đã ghi $n buổi vào lịch điện thoại'),
  ));
}

/// Ghi một buổi cụ thể (ví dụ buổi hẹn vừa chốt).
Future<bool> writeOneToPhone(BuildContext context, WidgetRef ref, String title, DateTime start, DateTime end,
    {String? location}) async {
  final id = await pickWriteCalendar(context, ref);
  if (id == null) return false;
  return DeviceCalendarService().addEvent(id, title, start, end, location: location);
}
