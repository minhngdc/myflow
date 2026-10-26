import 'api_client.dart';

/// Nhóm trên máy chủ: người tạo là quản trị và có mã mời; người khác tham gia bằng mã đó (V15 mục 6.1).
class RemoteGroup {
  const RemoteGroup({
    required this.id,
    required this.name,
    this.description,
    this.inviteCode,
    this.role,
    this.createdBy,
  });
  final int id;
  final String name;
  final String? description;
  final String? inviteCode;
  final String? role;
  final int? createdBy;

  bool isAdminFor(int userId) => createdBy == userId || role == 'admin' || role == 'owner';

  factory RemoteGroup.fromJson(Map<String, dynamic> j) => RemoteGroup(
        id: (j['id'] as num?)?.toInt() ?? 0,
        name: '${j['name'] ?? 'Nhóm'}',
        description: j['description'] as String?,
        inviteCode: (j['invite_code'] ?? j['code']) as String?,
        role: (j['role'] ?? j['my_role']) as String?,
        createdBy: ((j['created_by'] ?? j['owner_id'] ?? j['creator_id']) as num?)?.toInt(),
      );
}

/// Thành viên nhóm trên máy chủ. API chỉ chắc chắn có user_id, role, status; tên và email có thì hiện.
class RemoteMember {
  const RemoteMember({required this.userId, this.name, this.email, this.role, this.status});
  final int userId;
  final String? name;
  final String? email;
  final String? role;
  final String? status;

  String get label => (name?.trim().isNotEmpty ?? false)
      ? name!.trim()
      : ((email?.isNotEmpty ?? false) ? email! : 'Thành viên #$userId');

  factory RemoteMember.fromJson(Map<String, dynamic> j) {
    final user = j['user'] is Map ? Map<String, dynamic>.from(j['user'] as Map) : const <String, dynamic>{};
    return RemoteMember(
      userId: ((j['user_id'] ?? user['id'] ?? j['id']) as num?)?.toInt() ?? 0,
      name: (j['full_name'] ?? user['full_name'] ?? j['name']) as String?,
      email: (j['email'] ?? user['email']) as String?,
      role: j['role'] as String?,
      status: j['status'] as String?,
    );
  }
}

class GroupsApi {
  GroupsApi(this.client);
  final ApiClient client;

  Future<List<RemoteGroup>> list() async => [for (final g in await client.getAll('/groups')) RemoteGroup.fromJson(g)];

  Future<RemoteGroup> create(String name, {String? description}) async {
    final body =
        await client.post('/groups', {'name': name.trim(), if (description != null) 'description': description});
    final g = ApiClient.objectOf(body, 'group');
    // Mã mời có thể nằm ngay trong nhóm hoặc ở gốc phản hồi.
    if (g['invite_code'] == null && body is Map && body['invite_code'] != null) g['invite_code'] = body['invite_code'];
    return RemoteGroup.fromJson(g);
  }

  /// Tham gia bằng mã mời (vai trò member, trạng thái active theo API).
  Future<RemoteGroup?> join(String code) async {
    final body = await client.post('/groups/join', {'invite_code': code.trim()});
    final g = ApiClient.objectOf(body, 'group');
    return g.containsKey('id') && g.containsKey('name') ? RemoteGroup.fromJson(g) : null;
  }

  Future<RemoteGroup> get(int id) async =>
      RemoteGroup.fromJson(ApiClient.objectOf(await client.get('/groups/$id'), 'group'));

  Future<List<RemoteMember>> members(int groupId) async =>
      [for (final m in await client.getAll('/groups/$groupId/members')) RemoteMember.fromJson(m)];

  /// Rời nhóm (thành viên tự xoá mình). Người tạo không rời được, chỉ xoá nhóm.
  Future<void> leave(int groupId, int userId) => client.delete('/groups/$groupId/members/$userId');

  Future<void> delete(int groupId) => client.delete('/groups/$groupId');

  Future<void> removeMember(int groupId, int userId) => client.delete('/groups/$groupId/members/$userId');
}
