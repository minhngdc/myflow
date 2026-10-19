import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../core/app_lock.dart';
import '../../core/theme.dart';
import '../../data/app_data.dart';
import '../../state/providers.dart';
import '../widgets/ui.dart';
import 'pin_pad.dart';

/// Màn khoá: nhập mã PIN để mở app. Quên mã thì chỉ có thể xoá dữ liệu trên máy và bắt đầu lại.
class LockScreen extends ConsumerStatefulWidget {
  const LockScreen({super.key, required this.data, required this.onUnlocked});
  final AppData data;
  final VoidCallback onUnlocked;

  @override
  ConsumerState<LockScreen> createState() => _LockScreenState();
}

class _LockScreenState extends ConsumerState<LockScreen> {
  String? _error;
  int _tick = 0;
  int _wrong = 0;

  void _check(String pin) {
    if (AppLock.verify(widget.data.settings, pin)) {
      widget.onUnlocked();
      return;
    }
    setState(() {
      _wrong++;
      _tick++;
      _error = _wrong >= 3 ? 'Sai mã PIN. Bạn quên mã?' : 'Sai mã PIN, thử lại';
    });
  }

  Future<void> _forgot() async {
    final ok = await confirmDialog(
      context,
      'Quên mã PIN?',
      message: 'Mã PIN chỉ lưu trên máy này nên không lấy lại được. Muốn mở app, bạn phải xoá toàn bộ dữ liệu '
          'MyFlow trên máy (lịch, việc, nhóm, ảnh nguồn) rồi bắt đầu lại.',
      ok: 'Xoá và bắt đầu lại',
      danger: true,
    );
    if (!ok) return;
    final repo = await ref.read(repoProvider.future);
    await repo.clearAll(keepSettings: false);
    await repo.setSetting('seeded', '1');
    ref.invalidate(appDataProvider);
  }

  @override
  Widget build(BuildContext context) {
    final p = context.flow;
    final name = widget.data.settings['my_name'];
    return Scaffold(
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 24),
            child: Column(mainAxisSize: MainAxisSize.min, children: [
              Image.asset('assets/images/logo_mark.png', height: 64, semanticLabel: 'MyFlow'),
              const SizedBox(height: 16),
              Text(name == null || name.isEmpty ? 'Mở khoá MyFlow' : 'Chào $name', style: context.text.headlineSmall),
              const SizedBox(height: 4),
              Text('Nhập mã PIN để mở app', style: TextStyle(fontFamily: flowBodyFont, fontSize: 15, color: p.ink2)),
              const SizedBox(height: 28),
              PinPad(onCompleted: _check, error: _error, errorTick: _tick),
              const SizedBox(height: 8),
              TextButton.icon(
                onPressed: _forgot,
                icon: const Icon(LucideIcons.circleHelp, size: 18),
                label: const Text('Quên mã PIN?'),
              ),
            ]),
          ),
        ),
      ),
    );
  }
}
