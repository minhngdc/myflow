import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../core/theme.dart';
import '../../data/app_data.dart';
import '../../state/providers.dart';
import '../widgets/ui.dart';
import 'pin_setup.dart';

/// Màn chào và tạo hồ sơ lần đầu. MyFlow không có máy chủ nên không có tài khoản hay mật khẩu:
/// "đăng nhập" là tạo hồ sơ trên máy (tên hiện với nhóm) và tuỳ chọn khoá app bằng mã PIN.
class AuthScreen extends ConsumerStatefulWidget {
  const AuthScreen({super.key, required this.data});
  final AppData data;

  @override
  ConsumerState<AuthScreen> createState() => _AuthScreenState();
}

class _AuthScreenState extends ConsumerState<AuthScreen> {
  late final TextEditingController _name = TextEditingController(text: _initialName());
  bool _usePin = false;
  bool _busy = false;

  String _initialName() {
    final n = widget.data.settings['my_name'] ?? '';
    // Tên mẫu của dữ liệu demo không phải tên thật của người dùng.
    return widget.data.settings['auth_done'] == '1' ? n : '';
  }

  @override
  void dispose() {
    _name.dispose();
    super.dispose();
  }

  Future<void> _start() async {
    final name = _name.text.trim();
    if (name.isEmpty) return;
    setState(() => _busy = true);
    if (_usePin) {
      final ok = await setupPin(context, ref);
      if (!ok) {
        if (mounted) setState(() => _busy = false);
        return;
      }
    }
    final repo = await ref.read(repoProvider.future);
    await repo.setSetting('my_name', name);
    await repo.setSetting('auth_done', '1');
    ref.invalidate(appDataProvider);
  }

  @override
  Widget build(BuildContext context) {
    final p = context.flow;
    final canStart = _name.text.trim().isNotEmpty && !_busy;
    Widget feature(IconData icon, Tone tone, String title, String sub) => Padding(
          padding: const EdgeInsets.only(bottom: 14),
          child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
            LeadIcon(icon, tone: tone, size: 42),
            const SizedBox(width: 14),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(title, style: TextStyle(fontSize: 15.5, fontWeight: FontWeight.w800, color: p.ink)),
                const SizedBox(height: 1),
                Muted(sub, size: 13.5),
              ]),
            ),
          ]),
        );
    return Scaffold(
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.fromLTRB(22, 18, 22, 28),
          children: [
            Row(children: [
              Image.asset('assets/images/logo_mark.png', height: 44, semanticLabel: 'MyFlow'),
              const SizedBox(width: 10),
              Image.asset('assets/images/logo_word.png', height: 26, excludeFromSemantics: true),
            ]),
            const SizedBox(height: 28),
            Text('Lịch của bạn,\ntự xếp gọn.', style: context.text.headlineMedium?.copyWith(height: 1.15)),
            const SizedBox(height: 10),
            Text(
              'Chụp thời khoá biểu, bảng ca hay tin nhắn đổi phòng. MyFlow đọc, xếp vào lịch và nhắc bạn đúng giờ.',
              style: TextStyle(fontFamily: flowBodyFont, fontSize: 15.5, color: p.ink2, height: 1.45),
            ),
            const SizedBox(height: 26),
            feature(LucideIcons.camera, Tone.klass, 'Chụp là vào lịch', 'Một ảnh thời khoá biểu thành cả học kỳ.'),
            feature(LucideIcons.refreshCw, Tone.suggest, 'Đổi lịch, tự sửa đúng buổi',
                'Tin "dời phòng", "nghỉ", "học bù" sửa đúng buổi đã có.'),
            feature(LucideIcons.usersRound, Tone.group, 'Hẹn nhóm không lộ lịch',
                'Máy mỗi người tự trả lời được hay không, không ai thấy lịch của ai.'),
            const SizedBox(height: 10),
            DecoratedBox(
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(22),
                boxShadow: [BoxShadow(color: p.shadow, blurRadius: 18, offset: const Offset(0, 6))],
              ),
              child: Material(
                color: p.surface,
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(22), side: BorderSide(color: p.line)),
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(16, 16, 16, 8),
                  child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                    Text('Bạn tên gì?', style: context.text.titleMedium),
                    const SizedBox(height: 10),
                    TextField(
                      controller: _name,
                      textCapitalization: TextCapitalization.words,
                      textInputAction: TextInputAction.done,
                      onChanged: (_) => setState(() {}),
                      onSubmitted: (_) => canStart ? _start() : null,
                      decoration: const InputDecoration(
                        hintText: 'Ví dụ: Minh',
                        prefixIcon: Icon(LucideIcons.user, size: 20),
                        helperText: 'Bạn bè thấy tên này khi bạn trả lời lời hẹn.',
                      ),
                    ),
                    const SizedBox(height: 6),
                    SwitchListTile(
                      contentPadding: EdgeInsets.zero,
                      value: _usePin,
                      onChanged: (v) => setState(() => _usePin = v),
                      title: const Text('Khoá app bằng mã PIN', style: TextStyle(fontWeight: FontWeight.w700)),
                      subtitle: const Text('Hỏi mã 4 số mỗi lần mở app'),
                    ),
                  ]),
                ),
              ),
            ),
            const SizedBox(height: 18),
            ToneButton(
              label: _busy ? 'Đang lưu…' : 'Bắt đầu',
              icon: LucideIcons.arrowRight,
              iconEnd: true,
              expand: true,
              onPressed: canStart ? _start : null,
            ),
            const SizedBox(height: 14),
            Row(mainAxisAlignment: MainAxisAlignment.center, children: [
              Icon(LucideIcons.shieldCheck, size: 16, color: p.ink3),
              const SizedBox(width: 6),
              Flexible(
                child: Text('Không cần tài khoản hay mạng. Dữ liệu chỉ nằm trên máy này.',
                    textAlign: TextAlign.center,
                    style: TextStyle(fontFamily: flowBodyFont, fontSize: 13, color: p.ink3)),
              ),
            ]),
          ],
        ),
      ),
    );
  }
}
