import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../core/kit.dart' show Sticker;
import '../../core/theme.dart';
import '../../core/time_utils.dart';
import '../../services/api/api_client.dart';
import '../../services/api/groups_api.dart';
import '../../state/account.dart';
import '../auth/auth_screen.dart';
import '../widgets/code_share_sheet.dart';
import '../widgets/mascot.dart';
import '../widgets/ui.dart';
import 'qr_scan_screen.dart';
import 'group_online_v15_screen.dart';

/// Tiền tố mã QR mời vào nhóm online (QR chỉ mang mã mời, không mang lịch; V15 mục 6.3).
const onlineInvitePrefix = 'MFG.';

String onlineInviteQr(String code) => '$onlineInvitePrefix$code';

/// Mã mời nằm trong một chuỗi quét được (null nếu không phải mã nhóm online).
String? onlineInviteFrom(String scanned) {
  final i = scanned.indexOf(onlineInvitePrefix);
  if (i < 0) return null;
  final code = scanned
      .substring(i + onlineInvitePrefix.length)
      .trim()
      .split(RegExp(r'\s'))
      .first;
  return code.isEmpty ? null : code;
}

/// Danh sách nhóm trên tài khoản; tải lại khi gọi invalidate.
final onlineGroupsProvider =
    FutureProvider.autoDispose<List<RemoteGroup>>((ref) async {
  final auth = ref.watch(authProvider);
  if (!auth.canSync) return const [];
  return ref.read(groupsApiProvider).list();
});

/// Tham gia nhóm online bằng mã mời; tự mở đăng nhập nếu chưa có phiên.
Future<void> joinOnlineGroup(
    BuildContext context, WidgetRef ref, String code) async {
  final messenger = ScaffoldMessenger.of(context);
  if (!ref.read(authProvider).canSync) {
    final ok = await pushScreen<bool>(context, const AuthScreen(pushed: true));
    if (ok != true) return;
  }
  try {
    final g = await ref.read(groupsApiProvider).join(code);
    ref.invalidate(onlineGroupsProvider);
    HapticFeedback.mediumImpact();
    messenger.showSnackBar(SnackBar(
      content: StickerSnackContent(
        sticker: Sticker.groupConnected,
        message: g == null
            ? 'Đã gửi yêu cầu, hãy chờ chủ nhóm duyệt.'
            : 'Đã tham gia “${g.name}”.',
      ),
    ));
  } on ApiException catch (e) {
    if (e.unauthorized) await ref.read(authProvider.notifier).markExpired();
    messenger.showSnackBar(SnackBar(
        content: Text(e.status == 404
            ? 'Mã mời không đúng hoặc đã hết hạn.'
            : e.message)));
  }
}

/// Nhóm online (V15 mục 6): tạo nhóm có mã mời, tham gia bằng mã, xem thành viên. Máy chủ chỉ cho thành viên đang
/// hoạt động đọc nhóm (A10). Giờ rảnh vẫn trao đổi bằng mã MyFlow, không gửi nội dung lịch riêng (A13).
class OnlineGroupsScreen extends ConsumerStatefulWidget {
  const OnlineGroupsScreen({super.key});

  @override
  ConsumerState<OnlineGroupsScreen> createState() => _OnlineGroupsScreenState();
}

class _OnlineGroupsScreenState extends ConsumerState<OnlineGroupsScreen> {
  DateTime? _loadedAt;

  Future<void> _create() async {
    final name = TextEditingController();
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Tạo nhóm online'),
        content: TextField(
          controller: name,
          autofocus: true,
          textCapitalization: TextCapitalization.sentences,
          decoration: const InputDecoration(
              labelText: 'Tên nhóm', hintText: 'Hội bạn thân, nhóm dự án…'),
          onSubmitted: (_) => Navigator.pop(ctx, true),
        ),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: const Text('Huỷ')),
          FilledButton(
              onPressed: () => Navigator.pop(ctx, true),
              child: const Text('Tạo')),
        ],
      ),
    );
    if (ok != true || name.text.trim().isEmpty || !mounted) return;
    try {
      final g = await ref.read(groupsApiProvider).create(name.text.trim());
      ref.invalidate(onlineGroupsProvider);
      if (!mounted) return;
      HapticFeedback.mediumImpact();
      if (g.inviteCode != null) await _showInvite(g);
    } on ApiException catch (e) {
      if (e.unauthorized) await ref.read(authProvider.notifier).markExpired();
      if (mounted) showFlowSnack(context, e.message);
    }
  }

  Future<void> _showInvite(RemoteGroup g) => showCodeShareSheet(
        context,
        title: 'Mời vào “${g.name}”',
        subtitle: 'Mã mời: ${g.inviteCode}',
        code: onlineInviteQr(g.inviteCode!),
        message:
            'Tham gia nhóm “${g.name}” trên MyFlow: mở app → Nhóm → Quét mã, hoặc nhập mã ${g.inviteCode}',
        note:
            'QR chỉ chứa mã mời, không chứa lịch của ai. Người tham gia phải có tài khoản MyFlow.',
      );

  Future<void> _join() async {
    final code = TextEditingController();
    final r = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Tham gia bằng mã mời'),
        content: TextField(
          controller: code,
          autofocus: true,
          decoration: const InputDecoration(
              labelText: 'Mã mời',
              prefixIcon: Icon(LucideIcons.keyRound, size: 18)),
          onSubmitted: (v) => Navigator.pop(ctx, v),
        ),
        actions: [
          TextButton(
            onPressed: () async {
              final s = await Navigator.push<String>(
                  ctx, MaterialPageRoute(builder: (_) => const QrScanScreen()));
              if (s != null && ctx.mounted) {
                Navigator.pop(ctx, onlineInviteFrom(s) ?? s);
              }
            },
            child: const Text('Quét QR'),
          ),
          FilledButton(
              onPressed: () => Navigator.pop(ctx, code.text),
              child: const Text('Tham gia')),
        ],
      ),
    );
    final v = (r ?? '').trim();
    if (v.isEmpty || !mounted) return;
    await joinOnlineGroup(context, ref, onlineInviteFrom(v) ?? v);
  }

  @override
  Widget build(BuildContext context) {
    final auth = ref.watch(authProvider);
    final groups = ref.watch(onlineGroupsProvider);
    ref.listen(onlineGroupsProvider, (_, next) {
      if (next.hasValue) setState(() => _loadedAt = DateTime.now());
    });
    return Scaffold(
      appBar: AppBar(title: const Text('Nhóm online')),
      body: !auth.canSync
          ? FlowList(children: [
              EmptyState(
                icon: LucideIcons.cloudOff,
                sticker: Sticker.offline,
                title: auth.signedIn
                    ? 'Phiên đăng nhập đã hết hạn'
                    : 'Cần đăng nhập',
                message:
                    'Nhóm online lưu thành viên trên máy chủ MyFlow nên cần tài khoản. Nhóm trên máy và Hỏi giờ '
                    'bằng mã vẫn dùng được không cần đăng nhập.',
                actions: [
                  ToneButton(
                    label: 'Đăng nhập',
                    icon: LucideIcons.logIn,
                    onPressed: () async {
                      await pushScreen<bool>(
                          context, const AuthScreen(pushed: true));
                      ref.invalidate(onlineGroupsProvider);
                    },
                  ),
                ],
              ),
            ])
          : RefreshIndicator(
              onRefresh: () async => ref.refresh(onlineGroupsProvider.future),
              child: FlowList(bottom: 40, children: [
                Row(children: [
                  Expanded(
                    child: ToneButton(
                        label: 'Tạo nhóm',
                        icon: LucideIcons.plus,
                        onPressed: _create,
                        expand: true),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: ToneButton(
                        label: 'Tham gia',
                        icon: LucideIcons.keyRound,
                        soft: true,
                        onPressed: _join,
                        expand: true),
                  ),
                ]),
                const SizedBox(height: 6),
                groups.when(
                  loading: () => const Padding(
                    padding: EdgeInsets.only(top: 40),
                    child: Column(children: [
                      KitSticker(Sticker.processing, size: 110),
                      SizedBox(height: 8),
                      Muted(
                          'Đang tải nhóm. Lần đầu máy chủ có thể cần tới một phút để thức dậy.'),
                    ]),
                  ),
                  error: (e, _) => EmptyState(
                    icon: LucideIcons.cloudOff,
                    sticker: e is ApiException && e.offline
                        ? Sticker.offline
                        : Sticker.retryError,
                    title: 'Chưa tải được nhóm',
                    message: e is ApiException ? e.message : '$e',
                    actions: [
                      OutlinedButton(
                          onPressed: () => ref.invalidate(onlineGroupsProvider),
                          child: const Text('Thử lại')),
                    ],
                  ),
                  data: (list) => list.isEmpty
                      ? const EmptyState(
                          icon: LucideIcons.usersRound,
                          sticker: Sticker.groupConnected,
                          title: 'Chưa có nhóm online',
                          message:
                              'Tạo nhóm rồi gửi mã mời qua Zalo, hoặc nhập mã bạn bè gửi.',
                        )
                      : Column(children: [
                          SectionHeader('Nhóm của bạn', count: list.length),
                          for (var i = 0; i < list.length; i++)
                            FadeSlideIn(
                              index: i,
                              child: _GroupCard(
                                group: list[i],
                                me: auth.user!.id,
                                onInvite: list[i].inviteCode == null
                                    ? null
                                    : () => _showInvite(list[i]),
                              ),
                            ),
                        ]),
                ),
                if (_loadedAt != null)
                  Padding(
                    padding: const EdgeInsets.only(top: 6),
                    child: Center(
                        child: Muted(
                            'Cập nhật lần cuối ${hm(_loadedAt!)} · kéo xuống để tải lại',
                            size: 12)),
                  ),
                const SizedBox(height: 10),
                const NoteBox(
                  icon: LucideIcons.eyeOff,
                  child: Text(
                      'Nhóm online chỉ lưu tên nhóm và thành viên. Lịch riêng, ghi chú và ảnh không gửi lên '
                      'nhóm; giờ rảnh vẫn chia sẻ bằng mã khi bạn đồng ý.'),
                ),
              ]),
            ),
    );
  }
}

class _GroupCard extends ConsumerWidget {
  const _GroupCard({required this.group, required this.me, this.onInvite});
  final RemoteGroup group;
  final int me;
  final VoidCallback? onInvite;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final p = context.flow;
    final admin = group.isAdminFor(me);
    return FlowCard(
      onTap: () => Navigator.of(context).push(MaterialPageRoute<void>(
          builder: (_) => GroupOnlineV15Screen(group: group, me: me))),
      child: Row(children: [
        const KitIcon('groups', size: 44),
        const SizedBox(width: 12),
        Expanded(
          child:
              Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(group.name,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: context.text.titleMedium),
            Muted(
                [
                  admin ? 'Bạn là quản trị' : 'Thành viên',
                  if ((group.description ?? '').isNotEmpty) group.description!,
                ].join(' · '),
                size: 13),
          ]),
        ),
        if (onInvite != null)
          IconButton(
              tooltip: 'Mã mời',
              onPressed: onInvite,
              icon: Icon(LucideIcons.qrCode, color: p.strong(Tone.group))),
      ]),
    );
  }
}
