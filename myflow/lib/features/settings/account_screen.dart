import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../core/kit.dart';
import '../../core/theme.dart';
import '../../core/time_utils.dart';
import '../../services/api/api_client.dart';
import '../../state/account.dart';
import '../../state/providers.dart';
import '../auth/auth_screen.dart';
import '../groups/online_groups_screen.dart';
import '../widgets/mascot.dart';
import '../widgets/ui.dart';

/// Tài khoản và đồng bộ: thông tin tài khoản, tên hiển thị, bật/tắt đồng bộ lịch và việc (tắt mặc định, V15 mục
/// 4.3: không tự tải mọi lịch cá nhân lên), đồng bộ ngay, đăng nhập lại khi phiên hết hạn, đăng xuất.
class AccountScreen extends ConsumerStatefulWidget {
  const AccountScreen({super.key});

  @override
  ConsumerState<AccountScreen> createState() => _AccountScreenState();
}

class _AccountScreenState extends ConsumerState<AccountScreen> {
  final _name = TextEditingController();
  bool _savingName = false;

  @override
  void initState() {
    super.initState();
    _name.text = ref.read(authProvider).user?.fullName ?? '';
    Future.microtask(() async {
      try {
        await ref.read(authProvider.notifier).refreshMe();
        if (mounted) {
          _name.text = ref.read(authProvider).user?.fullName ?? _name.text;
        }
      } on ApiException {
        // Không có mạng hoặc phiên hết hạn: vẫn hiện thông tin đã lưu.
      }
    });
  }

  @override
  void dispose() {
    _name.dispose();
    super.dispose();
  }

  Future<void> _saveName() async {
    final v = _name.text.trim();
    if (v.isEmpty) return;
    setState(() => _savingName = true);
    try {
      await ref.read(authProvider.notifier).updateName(v);
      if (mounted) showFlowSnack(context, 'Đã lưu tên trên tài khoản');
    } on ApiException catch (e) {
      if (mounted) showFlowSnack(context, e.message);
    } finally {
      if (mounted) setState(() => _savingName = false);
    }
  }

  Future<void> _setSync(bool on) async {
    HapticFeedback.selectionClick();
    final repo = await ref.read(repoProvider.future);
    await repo.setSetting('sync_on', on ? '1' : '0');
    await repo.setSetting('sync_asked', '1');
    ref.invalidate(appDataProvider);
    if (on) await _syncNow();
  }

  Future<void> _syncNow() async {
    final r = await ref.read(syncProvider.notifier).run();
    if (!mounted) return;
    final err = ref.read(syncProvider).error;
    showFlowSnack(context, r?.summary ?? err ?? 'Chưa đồng bộ được.');
  }

  Future<void> _relogin() async {
    await pushScreen(context, const AuthScreen(pushed: true));
  }

  Future<void> _logout() async {
    if (!await confirmDialog(context, 'Đăng xuất khỏi tài khoản?',
        message:
            'Lịch và việc trên máy vẫn giữ nguyên. Đồng bộ sẽ tắt cho tới khi bạn đăng nhập lại.',
        ok: 'Đăng xuất')) {
      return;
    }
    try {
      await ref.read(authProvider.notifier).logout();
      if (mounted) Navigator.popUntil(context, (r) => r.isFirst);
    } on ApiException catch (e) {
      if (mounted) {
        showFlowSnack(
            context, 'Chưa thu hồi được phiên trên máy chủ. ${e.message}');
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final p = context.flow;
    final auth = ref.watch(authProvider);
    final sync = ref.watch(syncProvider);
    final data = ref.watch(appDataProvider).value;
    final user = auth.user;
    if (!auth.signedIn || user == null) {
      return Scaffold(
        appBar: AppBar(title: const Text('Tài khoản')),
        body: FlowList(children: [
          EmptyState(
            icon: LucideIcons.userRound,
            sticker: Sticker.ready,
            title: 'Chưa đăng nhập',
            message:
                'Đăng nhập để sao lưu lịch và việc, đồng bộ giữa các máy và tạo nhóm online.',
            actions: [
              ToneButton(
                label: 'Đăng nhập hoặc đăng ký',
                icon: LucideIcons.logIn,
                onPressed: () =>
                    pushScreen(context, const AuthScreen(pushed: true)),
              ),
            ],
          ),
        ]),
      );
    }
    final syncOn = data?.settings['sync_on'] == '1';
    final last = DateTime.tryParse(data?.settings['sync_last'] ?? '');
    return Scaffold(
      appBar: AppBar(title: const Text('Tài khoản và đồng bộ')),
      body: FlowList(bottom: 40, children: [
        FadeSlideIn(
          child: HeroCard(
            child: Row(children: [
              const ProfileAvatar(size: 58),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                          user.fullName.isEmpty
                              ? 'Tài khoản MyFlow'
                              : user.fullName,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                              fontSize: 19,
                              fontWeight: FontWeight.w800,
                              color: Colors.white)),
                      const SizedBox(height: 2),
                      Text(user.email,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                              fontFamily: flowBodyFont,
                              fontSize: 13.5,
                              color: Color(0xE6FFFFFF))),
                      const SizedBox(height: 8),
                      Container(
                        padding: const EdgeInsets.symmetric(
                            horizontal: 9, vertical: 3),
                        decoration: BoxDecoration(
                            color: Colors.white.withValues(alpha: 0.2),
                            borderRadius: BorderRadius.circular(999)),
                        child: Text(
                            auth.canSync
                                ? 'Đang đăng nhập'
                                : 'Phiên đã hết hạn',
                            style: const TextStyle(
                                fontSize: 11.5,
                                fontWeight: FontWeight.w800,
                                color: Colors.white)),
                      ),
                    ]),
              ),
            ]),
          ),
        ),
        if (!auth.canSync)
          FlowCard(
            tone: Tone.deadline,
            child: Row(children: [
              const Expanded(
                child: Text(
                    'Phiên đăng nhập 60 phút đã hết. Đăng nhập lại để đồng bộ; dữ liệu trên máy vẫn dùng '
                    'bình thường.'),
              ),
              TextButton(
                  onPressed: _relogin, child: const Text('Đăng nhập lại')),
            ]),
          ),
        const SectionHeader('Tên hiển thị', first: true),
        TextField(
          controller: _name,
          textCapitalization: TextCapitalization.words,
          decoration: InputDecoration(
            labelText: 'Họ và tên trên tài khoản',
            prefixIcon: const Icon(LucideIcons.userRound, size: 19),
            suffixIcon: _savingName
                ? const Padding(
                    padding: EdgeInsets.all(14),
                    child: SizedBox(
                        width: 18,
                        height: 18,
                        child: CircularProgressIndicator(strokeWidth: 2)))
                : IconButton(
                    tooltip: 'Lưu tên',
                    icon: const Icon(LucideIcons.check),
                    onPressed: _saveName),
          ),
          onSubmitted: (_) => _saveName(),
        ),
        const SectionHeader('Đồng bộ lịch và việc'),
        ListGroup(children: [
          SwitchListTile(
            value: syncOn,
            secondary: const KitIcon('calendar', size: 36),
            title: const Text('Đồng bộ với tài khoản',
                style: TextStyle(fontWeight: FontWeight.w700)),
            subtitle:
                const Text('Sao lưu và dùng chung giữa các máy bạn đăng nhập'),
            onChanged: auth.canSync ? _setSync : null,
          ),
          ListRow(
            lead: AnimatedRotation(
              turns: sync.running ? 1 : 0,
              duration: const Duration(milliseconds: 900),
              child:
                  LeadIcon(LucideIcons.refreshCw, tone: Tone.klass, size: 36),
            ),
            title: sync.running ? 'Đang đồng bộ…' : 'Đồng bộ ngay',
            subtitle: last == null
                ? 'Chưa đồng bộ lần nào'
                : 'Lần cuối: ${dayLabel(last, DateTime.now())} ${hm(last)}${sync.report == null ? '' : ' · ${sync.report!.summary}'}',
            dense: true,
            trailing: sync.running
                ? const SizedBox(
                    width: 20,
                    height: 20,
                    child: CircularProgressIndicator(strokeWidth: 2))
                : null,
            chevron: !sync.running,
            onTap: sync.running || !auth.canSync ? null : _syncNow,
          ),
        ]),
        if (sync.error != null) ...[
          const SizedBox(height: 10),
          NoteBox(
              icon: LucideIcons.circleAlert,
              tone: Tone.alert,
              child: Text(sync.error!)),
        ],
        const SizedBox(height: 10),
        const NoteBox(
          icon: LucideIcons.shieldCheck,
          child: Text(
              'Gửi: tên, giờ, địa điểm, ghi chú, lặp của lịch và việc. Không gửi: lịch riêng tư, ảnh nguồn, '
              'chữ OCR, giọng nói, lịch âm. Việc chưa có hạn ở lại trên máy. Cả hai phía cùng sửa thì bản trên máy '
              'được giữ.'),
        ),
        const SectionHeader('Nhóm online'),
        FlowCard(
          onTap: () => pushScreen(context, const OnlineGroupsScreen()),
          child: Row(children: [
            const KitIcon('groups', size: 40),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('Nhóm trên tài khoản',
                        style: context.text.titleSmall
                            ?.copyWith(fontWeight: FontWeight.w800)),
                    const Muted(
                        'Tạo nhóm có mã mời, tham gia bằng mã, xem thành viên',
                        size: 12.5),
                  ]),
            ),
            Icon(LucideIcons.chevronRight, size: 18, color: p.ink3),
          ]),
        ),
        const SizedBox(height: 18),
        ToneButton(
          label: 'Đăng xuất',
          icon: LucideIcons.logOut,
          tone: Tone.alert,
          soft: true,
          expand: true,
          onPressed: _logout,
        ),
        const SizedBox(height: 10),
        Center(
            child: Muted('Máy chủ: ${Uri.parse(apiBaseUrl).host}', size: 11.5)),
      ]),
    );
  }
}
