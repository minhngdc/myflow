import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../data/seed.dart';
import '../../services/device_calendar_service.dart';
import '../../state/providers.dart';
import '../onboarding/onboarding_screen.dart';

/// Cài đặt & quyền riêng tư (F3, F4): hồ sơ, giờ tiết, cơ sở, lịch điện thoại, xoá dữ liệu.
class SettingsScreen extends ConsumerStatefulWidget {
  const SettingsScreen({super.key});

  @override
  ConsumerState<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends ConsumerState<SettingsScreen> {
  final _name = TextEditingController();
  final _periods = TextEditingController();
  final _campuses = TextEditingController();
  final _travel = TextEditingController();
  bool _loaded = false;

  Future<void> _save(String key, String value) async {
    final repo = await ref.read(repoProvider.future);
    await repo.setSetting(key, value);
    ref.invalidate(appDataProvider);
    if (mounted) {
      ScaffoldMessenger.of(context)
          .showSnackBar(const SnackBar(content: Text('Đã lưu')));
    }
  }

  Future<void> _chooseCalendars(List<String> current) async {
    final svc = DeviceCalendarService();
    if (!await svc.ensurePermission()) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
            content:
                Text('Cần quyền Lịch. Mở Cài đặt điện thoại để cho phép.')));
      }
      return;
    }
    final cals = await svc.calendars();
    if (!mounted) return;
    final selected = current.toSet();
    final result = await showDialog<Set<String>>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setState) => AlertDialog(
          title: const Text('Đọc giờ bận từ lịch nào?'),
          content: SizedBox(
            width: double.maxFinite,
            child: ListView(
              shrinkWrap: true,
              children: [
                const Text(
                    'Chỉ đọc giờ bắt đầu và kết thúc, không đọc tiêu đề hay nội dung, không gửi đi.'),
                for (final c in cals)
                  if (c.id != null)
                    CheckboxListTile(
                      value: selected.contains(c.id),
                      title: Text(c.name ?? c.id!),
                      onChanged: (v) => setState(() {
                        if (v == true) {
                          selected.add(c.id!);
                        } else {
                          selected.remove(c.id!);
                        }
                      }),
                    ),
              ],
            ),
          ),
          actions: [
            TextButton(
                onPressed: () => Navigator.pop(ctx), child: const Text('Huỷ')),
            FilledButton(
                onPressed: () => Navigator.pop(ctx, selected),
                child: const Text('Lưu')),
          ],
        ),
      ),
    );
    if (result != null) await _save('device_calendars', result.join(','));
  }

  Future<void> _confirm(String title, Future<void> Function() action) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(title),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: const Text('Huỷ')),
          FilledButton(
              onPressed: () => Navigator.pop(ctx, true),
              child: const Text('Đồng ý')),
        ],
      ),
    );
    if (ok == true) await action();
  }

  @override
  Widget build(BuildContext context) {
    final async = ref.watch(appDataProvider);
    return Scaffold(
      appBar: AppBar(title: const Text('Cài đặt')),
      body: async.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (e, _) => Center(child: Text('$e')),
        data: (data) {
          if (!_loaded) {
            _name.text = data.settings['my_name'] ?? '';
            _periods.text = data.periods.encode();
            _campuses.text = data.settings['campuses'] ?? '';
            _travel.text = data.settings['travel'] ?? '';
            _loaded = true;
          }
          final theme = Theme.of(context);
          return ListView(
            padding: const EdgeInsets.all(16),
            children: [
              Text('Hồ sơ', style: theme.textTheme.titleMedium),
              DropdownButton<String>(
                value: profileLabels.containsKey(data.profile)
                    ? data.profile
                    : 'student',
                isExpanded: true,
                items: profileLabels.entries
                    .map((e) =>
                        DropdownMenuItem(value: e.key, child: Text(e.value)))
                    .toList(),
                onChanged: (v) {
                  if (v != null) _save('profile', v);
                },
              ),
              TextField(
                controller: _name,
                decoration: InputDecoration(
                  labelText: 'Tên hiện khi trả lời nhóm',
                  suffixIcon: IconButton(
                      icon: const Icon(LucideIcons.save),
                      onPressed: () => _save('my_name', _name.text.trim())),
                ),
              ),
              const SizedBox(height: 24),
              Text('Nơi học hoặc làm', style: theme.textTheme.titleMedium),
              const Text(
                  'Giờ tiết khác nhau giữa các trường. Mỗi tiết ghi "phút bắt đầu-phút kết thúc" tính từ 0h, '
                  'ví dụ 420-470 là 7:00–7:50.'),
              TextField(
                controller: _periods,
                maxLines: 3,
                decoration: InputDecoration(
                  labelText: 'Bảng giờ tiết',
                  suffixIcon: IconButton(
                      icon: const Icon(LucideIcons.save),
                      onPressed: () => _save('periods', _periods.text.trim())),
                ),
              ),
              const SizedBox(height: 12),
              Text('Báo không kịp di chuyển',
                  style: theme.textTheme.titleSmall),
              const Text(
                  'Nếu hai buổi liền nhau ở hai cơ sở khác nhau, MyFlow báo khi khoảng cách giữa chúng ngắn hơn '
                  'thời gian di chuyển bạn nhập (cộng 10 phút đệm). MyFlow không dùng bản đồ, bạn tự nhập.\n'
                  '1) Ô "Cơ sở": mỗi cặp "tiền tố mã phòng:tên cơ sở", cách nhau dấu phẩy. '
                  'Ví dụ B1:B,B2:B,N:N nghĩa là phòng B1xx và B2xx thuộc cơ sở B, phòng Nxx thuộc cơ sở N.\n'
                  '2) Ô "Phút di chuyển": mỗi cặp "cơ sở|cơ sở:số phút". Ví dụ B|N:45 là đi giữa B và N mất 45 phút '
                  '(hai chiều như nhau).'),
              TextField(
                controller: _campuses,
                decoration: InputDecoration(
                  labelText: 'Cơ sở theo tiền tố mã phòng, ví dụ B1:B,N:N',
                  suffixIcon: IconButton(
                      icon: const Icon(LucideIcons.save),
                      onPressed: () =>
                          _save('campuses', _campuses.text.trim())),
                ),
              ),
              TextField(
                controller: _travel,
                decoration: InputDecoration(
                  labelText: 'Phút di chuyển giữa cơ sở, ví dụ B|N:45',
                  suffixIcon: IconButton(
                      icon: const Icon(LucideIcons.save),
                      onPressed: () => _save('travel', _travel.text.trim())),
                ),
              ),
              const SizedBox(height: 24),
              Text('Lịch điện thoại', style: theme.textTheme.titleMedium),
              ListTile(
                contentPadding: EdgeInsets.zero,
                title: const Text('Đọc giờ bận từ lịch điện thoại'),
                subtitle: Text(data.deviceCalendarIds.isEmpty
                    ? 'Chưa bật. Dùng khi bạn đã có lịch trong Google Calendar hoặc Outlook.'
                    : 'Đang đọc ${data.deviceCalendarIds.length} lịch'),
                trailing: const Icon(LucideIcons.chevronRight),
                onTap: () => _chooseCalendars(data.deviceCalendarIds),
              ),
              const SizedBox(height: 24),
              Text('Dữ liệu', style: theme.textTheme.titleMedium),
              const Text(
                  'Mọi dữ liệu nằm trên máy. Chỉ mã bạn chủ động gửi mới rời máy.'),
              const SizedBox(height: 8),
              ExpansionTile(
                title: const Text('Gỡ lỗi'),
                children: [
                  ListTile(
                    title: const Text('Chép dữ liệu JSON'),
                    subtitle: const Text('Chỉ dùng khi gửi dữ liệu chẩn đoán; dữ liệu vẫn nằm trên máy.'),
                    onTap: () async {
                      final repo = await ref.read(repoProvider.future);
                      await Clipboard.setData(ClipboardData(text: await repo.exportJson()));
                      if (context.mounted) {
                        ScaffoldMessenger.of(context).showSnackBar(
                          const SnackBar(content: Text('Đã chép JSON dữ liệu.')),
                        );
                      }
                    },
                  ),
                ],
              ),
              const SizedBox(height: 8),
              OutlinedButton(
                onPressed: () =>
                    _confirm('Nạp lại dữ liệu mẫu? Dữ liệu hiện có sẽ bị xoá.',
                        () async {
                  final repo = await ref.read(repoProvider.future);
                  await repo.clearAll();
                  await seedIfNeeded(repo, force: true);
                  ref.invalidate(appDataProvider);
                }),
                child: const Text('Nạp lại dữ liệu mẫu'),
              ),
              const SizedBox(height: 8),
              OutlinedButton(
                onPressed: () =>
                    _confirm('Xoá toàn bộ dữ liệu trên máy?', () async {
                  final repo = await ref.read(repoProvider.future);
                  await repo.clearAll();
                  await repo.setSetting('seeded', '1');
                  ref.invalidate(appDataProvider);
                }),
                child: const Text('Xoá toàn bộ dữ liệu'),
              ),
            ],
          );
        },
      ),
    );
  }
}
