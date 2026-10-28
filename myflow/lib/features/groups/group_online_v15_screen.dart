import 'dart:async';
import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../services/api/api_client.dart';
import '../../services/api/availability_api.dart';
import '../../services/api/groups_api.dart';
import '../../state/account.dart';
import '../../state/availability_sync.dart';
import '../../state/providers.dart';
import '../widgets/ui.dart';
import '../widgets/code_share_sheet.dart';
import 'online_groups_screen.dart' show onlineGroupsProvider;

/// Dữ liệu thật từ REST; refresh khi mở/resume, polling khi màn này hiện.
class GroupOnlineV15Screen extends ConsumerStatefulWidget {
  const GroupOnlineV15Screen(
      {super.key, required this.group, required this.me});
  final RemoteGroup group;
  final int me;
  @override
  ConsumerState<GroupOnlineV15Screen> createState() => _GroupOnlineV15State();
}

class _GroupOnlineV15State extends ConsumerState<GroupOnlineV15Screen>
    with WidgetsBindingObserver {
  Timer? _poll;
  bool _revokePending = false;
  bool _loading = false, _busy = false, _consent = false;
  bool _foreground = true;
  String? _error;
  DateTime? _loadedAt;
  int _failures = 0;
  Map<String, dynamic> _common = const {};
  List<RemoteMember> _members = const [];
  List<Map<String, dynamic>> _meetings = const [],
      _requests = const [],
      _invites = const [];
  AvailabilityApi get _api =>
      AvailabilityApi(ref.read(apiClientProvider), widget.group.id);
  ApiClient get _client => ref.read(apiClientProvider);
  String get _base => '/groups/${widget.group.id}';
  String get _scopeKey => 'availability_scope_${widget.me}_${widget.group.id}';
  String get _enabledKey =>
      'availability_enabled_${widget.me}_${widget.group.id}';
  bool get _sameAccount => ref.read(authProvider).user?.id == widget.me;
  bool get _admin => widget.group.isAdminFor(widget.me);
  DateTime get _start {
    final now = DateTime.now().toUtc();
    return DateTime.fromMillisecondsSinceEpoch(
        (now.millisecondsSinceEpoch ~/ 1800000 + 1) * 1800000,
        isUtc: true);
  }

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    Future.microtask(_refresh);
  }

  @override
  void dispose() {
    _poll?.cancel();
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    _foreground = state == AppLifecycleState.resumed;
    _poll?.cancel();
    if (_foreground) _refresh();
  }

  void _nextPoll() {
    _poll?.cancel();
    if (!mounted || !_foreground || !_sameAccount) return;
    _poll = Timer(
        Duration(
            seconds: _failures == 0 ? 45 : (45 * (1 << _failures.clamp(0, 3)))),
        _refresh);
  }

  Future<void> _refresh() async {
    if (!mounted || _loading || !_sameAccount) return;
    _loading = true;
    try {
      final repo = await ref.read(repoProvider.future);
      await syncAuthorizedAvailability(
          await repo.loadAll(), repo, _client, widget.me,
          stillAuthorized: () => mounted && _sameAccount);
      final start = _start;
      final mine = await _api.mine();
      final members =
          await ref.read(groupsApiProvider).members(widget.group.id);
      final common =
          await _api.suggestions(start, start.add(const Duration(days: 7)));
      final meetings = await _api.meetings();
      final requests = _admin
          ? await _client.getAll('$_base/join-requests')
          : <Map<String, dynamic>>[];
      final invites = _admin
          ? await _client.getAll('$_base/invites')
          : <Map<String, dynamic>>[];
      if (!mounted || !_sameAccount) return;
      setState(() {
        _consent = mine['consent'] == true;
        _members = members;
        _common = common;
        _meetings = meetings;
        _requests = requests;
        _invites = invites;
        _loadedAt = DateTime.now();
        _error = null;
        _failures = 0;
      });
    } on ApiException catch (e) {
      if (mounted) {
        setState(() {
          _error = e.status == 404
              ? 'Máy chủ chưa có bản nâng cấp nhóm, hoặc bạn không còn quyền truy cập.'
              : e.message;
          _failures++;
        });
      }
      // Authorization loss invalidates all private cached group data immediately.
      if (e.status == 401 || e.status == 403 || e.status == 404) {
        if (mounted) {
          setState(() {
            _common = {};
            _meetings = [];
            _members = [];
            _requests = [];
            _invites = [];
            _consent = false;
          });
        }
      }
    } finally {
      _loading = false;
      _nextPoll();
    }
  }

  Future<void> _action(Future<void> Function() work) async {
    if (_busy || !_sameAccount) return;
    setState(() => _busy = true);
    try {
      await work();
      if (mounted) await _refresh();
    } on ApiException catch (e) {
      if (mounted) showFlowSnack(context, e.message);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _sharing(bool on) async {
    final repo = await ref.read(repoProvider.future);
    if (!on) {
      // Disable local uploads immediately, including while a network revoke is pending.
      await repo.setSetting(_enabledKey, '0');
      ref.invalidate(appDataProvider);
      if (mounted) setState(() => _revokePending = true);
      await _action(() async {
        final mine = await _api.mine();
        await _api.revoke((mine['version'] as num?)?.toInt() ?? 0);
        if (mounted) setState(() => _revokePending = false);
      });
      return;
    }
    final data = await ref.read(appDataProvider.future);
    if (!mounted) return;
    final selected = <String>{};
    final ok = await showDialog<bool>(
        context: context,
        builder: (ctx) => StatefulBuilder(
            builder: (ctx, change) => AlertDialog(
                  title: const Text('Nhóm nhìn thấy gì?'),
                  content: SizedBox(
                      width: double.maxFinite,
                      child: SingleChildScrollView(
                          child:
                              Column(mainAxisSize: MainAxisSize.min, children: [
                        const Text(
                            'Chỉ bận/rảnh trong 7 ngày tới từ các sự kiện bạn chọn bên dưới. Không gửi tên, ghi chú, ảnh, giọng nói hay địa điểm. Không tự đọc lịch điện thoại. Giờ rảnh chỉ phản ánh phạm vi được chọn. Dữ liệu hết hạn sau 24 giờ nếu chưa cập nhật.'),
                        for (final e in data.events.where((e) => e.blocksTime))
                          CheckboxListTile(
                              value: selected.contains(e.id),
                              title: Text(e.title),
                              subtitle: e.isPrivate
                                  ? const Text(
                                      'Lịch riêng — chỉ chọn nếu bạn muốn góp giờ bận')
                                  : null,
                              onChanged: (v) => change(() {
                                    if (v == true) {
                                      selected.add(e.id);
                                    } else {
                                      selected.remove(e.id);
                                    }
                                  })),
                      ]))),
                  actions: [
                    TextButton(
                        onPressed: () => Navigator.pop(ctx, false),
                        child: const Text('Hủy')),
                    FilledButton(
                        onPressed: selected.isEmpty
                            ? null
                            : () => Navigator.pop(ctx, true),
                        child: const Text('Đồng ý chia sẻ'))
                  ],
                )));
    if (ok != true || !_sameAccount) return;
    await _action(() async {
      final latest = await ref.read(appDataProvider.future);
      final start = _start;
      final snapshot = AvailabilitySnapshot.fromLocal(
          latest, start, start.add(const Duration(days: 7)),
          consent: true, eventIds: selected);
      final mine = await _api.mine();
      await _api.publish(snapshot, (mine['version'] as num?)?.toInt() ?? 0);
      await repo.setSetting(_scopeKey, jsonEncode(selected.toList()));
      await repo.setSetting(_enabledKey, '1');
      ref.invalidate(appDataProvider);
    });
  }

  Future<void> _invite() => _action(() async {
        final body = Map<String, dynamic>.from(await _client.post(
            '$_base/invites', {'expires_hours': 24, 'max_uses': 10}) as Map);
        if (!mounted) return;
        await showCodeShareSheet(context,
            title: 'Lời mời có hạn 24 giờ',
            code: 'MFG.${body['invite_code']}',
            note:
                'Mã chỉ mang lời mời. Thành viên phải được quản trị viên duyệt trước khi truy cập nhóm.');
      });
  Future<void> _confirm(Map<String, dynamic> slot) async {
    final title = TextEditingController(text: 'Hẹn nhóm');
    final ok = await showDialog<bool>(
        context: context,
        builder: (ctx) => AlertDialog(
                title: const Text('Chốt hẹn nhóm'),
                content: TextField(controller: title, maxLength: 200),
                actions: [
                  TextButton(
                      onPressed: () => Navigator.pop(ctx, false),
                      child: const Text('Hủy')),
                  FilledButton(
                      onPressed: () => Navigator.pop(ctx, true),
                      child: const Text('Chốt'))
                ]));
    final text = title.text.trim();
    title.dispose();
    if (ok == true && text.isNotEmpty) {
      await _action(() =>
          _api.confirm(slot, '${_common['availability_revision']}', text));
    }
  }

  Future<void> _addCalendar(Map<String, dynamic> meeting) async {
    if (!await confirmDialog(context, 'Thêm hẹn vào lịch cá nhân?',
        message: 'Thao tác này chỉ thêm lịch trên máy của bạn.')) {
      return;
    }
    final repo = await ref.read(repoProvider.future);
    final event = AvailabilityApi.personalMeeting(meeting,
        userId: widget.me, groupId: widget.group.id);
    final data = await ref.read(appDataProvider.future);
    if (data.events.any((e) => e.id == event.id)) return;
    await repo.insertEvent(event);
    ref.invalidate(appDataProvider);
  }

  Future<void> _leave() async {
    final owner = widget.group.createdBy == widget.me;
    if (!await confirmDialog(context, owner ? 'Xóa nhóm?' : 'Rời nhóm?',
        danger: true)) {
      return;
    }
    await _action(() async {
      final api = ref.read(groupsApiProvider);
      if (owner) {
        await api.delete(widget.group.id);
      } else {
        await api.leave(widget.group.id, widget.me);
      }
      final repo = await ref.read(repoProvider.future);
      await repo.setSetting(_enabledKey, '0');
      ref.invalidate(appDataProvider);
      ref.invalidate(onlineGroupsProvider);
      if (mounted) Navigator.pop(context);
    });
  }

  String _time(Object? value) =>
      DateTime.tryParse('$value')?.toLocal().toString().substring(0, 16) ??
      'Chưa rõ';
  @override
  Widget build(BuildContext context) {
    if (ref.watch(authProvider).user?.id != widget.me) {
      return const Scaffold(
          body: Center(child: Text('Tài khoản đã thay đổi. Hãy mở lại nhóm.')));
    }
    final stale = _error != null ||
        _loadedAt == null ||
        DateTime.now().difference(_loadedAt!).inMinutes >= 2;
    final slots = ApiClient.listOf(_common['suggestions']);
    return Scaffold(
        appBar: AppBar(title: Text(widget.group.name), actions: [
          IconButton(
              onPressed: _busy ? null : _refresh,
              icon: const Icon(Icons.refresh))
        ]),
        body: RefreshIndicator(
            onRefresh: _refresh,
            child: ListView(padding: const EdgeInsets.all(16), children: [
              Text(_loadedAt == null
                  ? 'Chưa tải dữ liệu nhóm'
                  : 'Cập nhật lần cuối: ${_time(_loadedAt!.toIso8601String())}${stale ? ' · Có thể đã cũ' : ''}'),
              if (_error != null)
                Padding(
                    padding: const EdgeInsets.symmetric(vertical: 8),
                    child: Text(_error!)),
              if (_revokePending)
                TextButton(
                    onPressed: _busy ? null : () => _sharing(false),
                    child: const Text(
                        'Đã dừng gửi trên máy; thu hồi trên server chưa xong. Bấm thử lại.')),
              SwitchListTile(
                  title: const Text('Chia sẻ giờ bận/rảnh'),
                  subtitle: Text(_consent
                      ? 'Nhóm chỉ thấy busy/free từ phạm vi bạn đã chọn'
                      : 'Mặc định không chia sẻ'),
                  value: _consent,
                  onChanged: _busy ? null : _sharing),
              const Text(
                  'Người chưa chia sẻ hoặc snapshot hết hạn được tính là chưa rõ. Cần mọi người có dữ liệu để chốt giờ chung.'),
              const SizedBox(height: 16),
              Text('Giờ chung · ${_common['member_count'] ?? '?'} thành viên',
                  style: Theme.of(context).textTheme.titleMedium),
              if (slots.isEmpty)
                const Text(
                    'Chưa có khung 60 phút mà mọi người đều được xác nhận rảnh.'),
              for (final s in slots.take(10))
                ListTile(
                    title:
                        Text('${_time(s['start_at'])} – ${_time(s['end_at'])}'),
                    trailing: _admin
                        ? TextButton(
                            onPressed:
                                stale || _busy ? null : () => _confirm(s),
                            child: const Text('Chốt hẹn'))
                        : null),
              const SizedBox(height: 16),
              Text('Hẹn nhóm', style: Theme.of(context).textTheme.titleMedium),
              for (final m in _meetings)
                Card(
                    child: Padding(
                        padding: const EdgeInsets.all(12),
                        child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text('${m['title']} · ${_time(m['start_at'])}'),
                              for (final r in ApiClient.listOf(m['responses']))
                                Text(
                                    'Thành viên #${r['user_id']}: ${r['response'] ?? 'chưa trả lời'}'),
                              Wrap(spacing: 8, children: [
                                TextButton(
                                    onPressed: _busy || stale
                                        ? null
                                        : () => _action(() =>
                                            _api.respond('${m['id']}', true)),
                                    child: const Text('Nhận lời')),
                                TextButton(
                                    onPressed: _busy || stale
                                        ? null
                                        : () => _action(() =>
                                            _api.respond('${m['id']}', false)),
                                    child: const Text('Từ chối')),
                                TextButton(
                                    onPressed:
                                        stale ? null : () => _addCalendar(m),
                                    child: const Text('Thêm vào lịch cá nhân'))
                              ]),
                            ]))),
              const SizedBox(height: 16),
              Text('Thành viên',
                  style: Theme.of(context).textTheme.titleMedium),
              for (final m in _members)
                ListTile(
                    title: Text(m.label),
                    subtitle: Text('${m.role ?? ''} · ${m.status ?? ''}'),
                    trailing: _admin &&
                            m.userId != widget.me &&
                            m.userId != widget.group.createdBy
                        ? IconButton(
                            icon: const Icon(Icons.person_remove),
                            onPressed: _busy
                                ? null
                                : () async {
                                    if (await confirmDialog(
                                        context, 'Xóa thành viên khỏi nhóm?',
                                        danger: true)) {
                                      await _action(() => ref
                                          .read(groupsApiProvider)
                                          .removeMember(
                                              widget.group.id, m.userId));
                                    }
                                  })
                        : null),
              if (_admin) ...[
                FilledButton(
                    onPressed: _busy ? null : _invite,
                    child: const Text('Tạo lời mời có hạn')),
                for (final r in _requests)
                  ListTile(
                      title: Text('${r['full_name']} muốn tham gia'),
                      trailing: Wrap(children: [
                        IconButton(
                            icon: const Icon(Icons.check),
                            onPressed: _busy
                                ? null
                                : () => _action(() => _client.post(
                                    '$_base/join-requests/${r['user_id']}/resolve',
                                    {'approve': true}))),
                        IconButton(
                            icon: const Icon(Icons.close),
                            onPressed: _busy
                                ? null
                                : () => _action(() => _client.post(
                                    '$_base/join-requests/${r['user_id']}/resolve',
                                    {'approve': false})))
                      ])),
                for (final i in _invites.where((i) => i['revoked_at'] == null))
                  ListTile(
                      title: Text('Lời mời hết hạn ${_time(i['expires_at'])}'),
                      trailing: TextButton(
                          onPressed: _busy
                              ? null
                              : () => _action(() =>
                                  _client.delete('$_base/invites/${i['id']}')),
                          child: const Text('Thu hồi'))),
              ],
              TextButton(
                  onPressed: _busy ? null : _leave,
                  child: Text(widget.group.createdBy == widget.me
                      ? 'Xóa nhóm'
                      : 'Rời nhóm')),
            ])));
  }
}
