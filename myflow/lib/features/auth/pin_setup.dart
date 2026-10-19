import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/app_lock.dart';
import '../../core/theme.dart';
import '../../state/providers.dart';
import 'pin_pad.dart';

/// Đặt (hoặc đổi) mã PIN: nhập hai lần cho khớp rồi lưu bản băm. Trả về true khi đã lưu.
Future<bool> setupPin(BuildContext context, WidgetRef ref) async {
  final pin = await showModalBottomSheet<String>(
    context: context,
    isScrollControlled: true,
    builder: (ctx) => const _PinSetupSheet(),
  );
  if (pin == null) return false;
  final repo = await ref.read(repoProvider.future);
  final salt = AppLock.newSalt();
  await repo.setSetting('pin_salt', salt);
  await repo.setSetting('pin_hash', AppLock.hash(pin, salt));
  ref.read(appUnlockedProvider.notifier).set(true);
  ref.invalidate(appDataProvider);
  return true;
}

/// Tắt khoá PIN.
Future<void> removePin(WidgetRef ref) async {
  final repo = await ref.read(repoProvider.future);
  await repo.setSetting('pin_hash', '');
  await repo.setSetting('pin_salt', '');
  ref.invalidate(appDataProvider);
}

class _PinSetupSheet extends StatefulWidget {
  const _PinSetupSheet();

  @override
  State<_PinSetupSheet> createState() => _PinSetupSheetState();
}

class _PinSetupSheetState extends State<_PinSetupSheet> {
  String? _first;
  String? _error;
  int _tick = 0;
  final _pad = GlobalKey<PinPadState>();

  void _done(String v) {
    if (_first == null) {
      setState(() {
        _first = v;
        _error = null;
      });
      _pad.currentState?.clear();
      return;
    }
    if (v == _first) {
      Navigator.pop(context, v);
      return;
    }
    setState(() {
      _first = null;
      _error = 'Hai lần nhập không khớp, nhập lại';
      _tick++;
    });
  }

  @override
  Widget build(BuildContext context) {
    final p = context.flow;
    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(20, 0, 20, 20),
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          Text(_first == null ? 'Đặt mã PIN 4 số' : 'Nhập lại mã PIN', style: context.text.titleLarge),
          const SizedBox(height: 6),
          Text(
            _first == null
                ? 'App sẽ hỏi mã này mỗi lần mở. Mã chỉ lưu trên máy, không ai lấy lại giúp được.'
                : 'Nhập lại để chắc bạn nhớ đúng.',
            textAlign: TextAlign.center,
            style: TextStyle(fontFamily: flowBodyFont, fontSize: 14, color: p.ink2),
          ),
          const SizedBox(height: 22),
          PinPad(key: _pad, onCompleted: _done, error: _error, errorTick: _tick),
        ]),
      ),
    );
  }
}
