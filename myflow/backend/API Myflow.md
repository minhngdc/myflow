# MyFlow API

Tài liệu API cho ứng dụng Flutter. Backend dùng FastAPI và PostgreSQL. Các route trong tài liệu này được triển khai trong project hiện tại; route nghiệp vụ cần JWT.

## Kết nối

- Base URL production: `https://myflow-backend-kpei.onrender.com` (đọc từ `API_BASE_URL` trong `.env`). `DATABASE_URL` là địa chỉ PostgreSQL và không dùng làm Base URL Flutter.
- Chạy local bằng `uvicorn main:app --reload --host 0.0.0.0 --port 8000`. Android Emulator thường dùng `http://10.0.2.2:8000`; thiết bị thật cần IP/host có thể truy cập từ thiết bị.
- JSON request: gửi header `Content-Type: application/json`.
- Authenticated request: gửi `Authorization: Bearer <access_token>`.
- Swagger UI: `<base-url>/docs`; OpenAPI JSON: `<base-url>/openapi.json`.
- Danh sách: query `limit` (mặc định 50, tối đa 100) và `offset` (mặc định 0).

Ví dụ header:

```http
Content-Type: application/json
Authorization: Bearer eyJ...
```

## Xác thực

### Đăng ký — `POST /auth/register`

Request:

```json
{
  "email": "linh@example.com",
  "password": "example-password",
  "full_name": "Nguyen Van Linh"
}
```

- `email`: email hợp lệ, chuẩn hóa thành chữ thường.
- `password`: tối thiểu 8 ký tự.
- `full_name`: không được rỗng sau khi trim.
- Tạo user, profile và settings mặc định trong cùng transaction.

Response `201`:

```json
{
  "message": "Registration successful",
  "user": {
    "id": 7,
    "email": "linh@example.com",
    "full_name": "Nguyen Van Linh",
    "created_at": "2026-10-23T10:00:00"
  }
}
```

### Đăng nhập — `POST /auth/login`

Request:

```json
{"email": "linh@example.com", "password": "example-password"}
```

Response `200`:

```json
{
  "message": "Login successful",
  "access_token": "<jwt-token>",
  "token_type": "bearer",
  "expires_in": 3600,
  "user": {"id": 7, "email": "linh@example.com", "full_name": "Nguyen Van Linh"}
}
```

Token HS256 hết hạn sau 60 phút. Backend chưa có refresh token hoặc logout endpoint. Lưu token bằng secure storage của Flutter; không ghi token vào log.

### Trạng thái service

| Method | Path | Auth | Mô tả |
|---|---|---:|---|
| GET | `/` | Không | Kiểm tra API có phản hồi. |
| GET | `/health` | Không | Kiểm tra kết nối PostgreSQL. Trả `503` khi không kết nối được. |

## Tài khoản, hồ sơ và cài đặt

| Method | Path | Mô tả |
|---|---|---|
| GET | `/users/me` | Lấy tài khoản hiện tại. |
| PATCH | `/users/me` | Cập nhật `full_name`. |
| GET | `/users/me/profile` | Lấy profile. |
| PATCH | `/users/me/profile` | Cập nhật một hoặc nhiều trường profile. |
| GET | `/users/me/settings` | Lấy cài đặt; có thể trả 404 với tài khoản cũ chưa có row settings. |
| PUT | `/users/me/settings` | Upsert cài đặt; chỉ các trường gửi lên được cập nhật. |

Profile PATCH nhận các trường tùy chọn: `role_type`, `school_or_workplace`, `campus_code`, `avatar_url`, `student_id`, `school_name`, `major`, `timezone`.

Settings PUT nhận các trường tùy chọn: `theme_mode`, `font_scale`, `notifications_enabled`, `default_reminder_minutes`, `week_start_day`.

```json
{"theme_mode": "dark", "notifications_enabled": true}
```

## Tasks

| Method | Path | Mô tả |
|---|---|---|
| POST | `/tasks` | Tạo task cho tài khoản hiện tại. |
| GET | `/tasks` | Danh sách task; hỗ trợ `status`, `limit`, `offset`. |
| GET | `/tasks/{task_id}` | Chi tiết task. |
| PATCH | `/tasks/{task_id}` | Cập nhật trường task được gửi. |
| PATCH | `/tasks/{task_id}/status` | Cập nhật riêng trạng thái. |
| DELETE | `/tasks/{task_id}` | Xóa task của người hiện tại. |

POST/PATCH fields: `title`, `due_at`, `estimate_min`, `status`, `description`, `priority`, `estimated_minutes`, `actual_minutes`, `start_at`, `deadline`, `completed_at`. POST yêu cầu `title` và `due_at`; owner luôn lấy từ JWT.

```json
{
  "title": "Ôn tập chương 2",
  "due_at": "2026-10-24T19:00:00",
  "priority": 2,
  "estimated_minutes": 90,
  "status": "pending"
}
```

## Events

| Method | Path | Mô tả |
|---|---|---|
| POST | `/events` | Tạo event cho user hiện tại. |
| GET | `/events` | Danh sách event của user; lọc tùy chọn bằng `status`, `start_from`, `start_to`, `limit`, `offset`. |
| GET | `/events/{event_id}` | Chi tiết event nếu user sở hữu hoặc có quyền qua group calendar. |
| PATCH | `/events/{event_id}` | Cập nhật event do user sở hữu. |
| DELETE | `/events/{event_id}` | Xóa event do user sở hữu. |

POST/PATCH fields: `title`, `kind`, `start_at`, `end_at`, `location`, `rrule`, `description`, `event_date`, `status`, `timezone`. POST cần `title`. API kiểm tra `end_at > start_at` khi cả hai có giá trị.

## Ngày giờ

Backend giữ nguyên kiểu cột hiện tại trong database:

- `tasks.due_at` và `events.start_at`, `end_at`, `event_date` là timestamp không có timezone. Gửi local datetime không có offset, ví dụ `2026-10-24T19:00:00`.
- Các trường `start_at/deadline/completed_at` của task, time logs, reminders, đề xuất lịch và planning horizon/items dùng timestamp có timezone. Gửi ISO-8601 có offset, ví dụ `2026-10-24T19:00:00+07:00` hoặc UTC `2026-10-24T12:00:00Z`.
- Thời gian do PostgreSQL tạo (`created_at`, `updated_at`) được trả về theo dạng ISO-8601.

## Theo dõi thời gian

| Method | Path | Mô tả |
|---|---|---|
| POST | `/tasks/{task_id}/time-logs` | Tạo time log; body cần `task_id`, `started_at`; có thể gửi `ended_at`, `duration_seconds`, `note`. task_id body phải trùng URL. |
| GET | `/tasks/{task_id}/time-logs` | Danh sách log của task, có phân trang. |
| PATCH | `/time-logs/{log_id}` | Sửa `started_at`, `ended_at`, `duration_seconds`, `note`. |
| DELETE | `/time-logs/{log_id}` | Xóa log của user hiện tại. |

Thời gian kết thúc không được trước thời gian bắt đầu; duration không âm.

## Reminders

| Method | Path | Mô tả |
|---|---|---|
| POST | `/reminders` | Tạo nhắc nhở. |
| GET | `/reminders` | Danh sách; lọc tùy chọn `status`, có phân trang. |
| GET | `/reminders/{reminder_id}` | Chi tiết reminder. |
| PATCH | `/reminders/{reminder_id}` | Sửa thời gian, offset, channel hoặc status. |
| DELETE | `/reminders/{reminder_id}` | Xóa reminder. |

Body tạo gồm `remind_at` (có offset), cùng đúng một trong `event_id` hoặc `task_id`; tùy chọn `offset_minutes`, `channel` (mặc định `push`), `status` (mặc định `pending`). Event/task phải thuộc user hiện tại.

## Groups và thành viên

| Method | Path | Mô tả |
|---|---|---|
| POST | `/groups` | Tạo group; người tạo được thêm làm admin và response chứa invite code. |
| GET | `/groups` | Danh sách group người dùng tạo hoặc là thành viên. |
| GET | `/groups/{group_id}` | Chi tiết group cho active member. |
| PATCH | `/groups/{group_id}` | Admin/người tạo sửa `name`, `description`. |
| DELETE | `/groups/{group_id}` | Chỉ người tạo xóa group. |
| POST | `/groups/join` | Tham gia bằng `{"invite_code":"..."}`. |
| GET | `/groups/{group_id}/members` | Danh sách thành viên (phân trang). |
| PATCH | `/groups/{group_id}/members/{member_user_id}` | Admin sửa `role` hoặc `status`. |
| DELETE | `/groups/{group_id}/members/{member_user_id}` | Admin xóa thành viên; thành viên có thể tự rời group, người tạo không thể rời. |

Người tạo được xem là admin kể cả khi membership row cũ thiếu. Khi tham gia qua invite code, role mặc định là `member`, status là `active`. Không có danh sách enum role/status trong schema; API lưu chuỗi được gửi và PostgreSQL constraints là nguồn kiểm tra cuối.

## Shared calendars

| Method | Path | Mô tả |
|---|---|---|
| POST | `/groups/{group_id}/calendars` | Admin tạo calendar; body `name`, tùy chọn `visibility` (mặc định `members`). |
| GET | `/groups/{group_id}/calendars` | Active member liệt kê calendars. |
| PATCH | `/calendars/{calendar_id}` | Admin sửa `name` hoặc `visibility`. |
| DELETE | `/calendars/{calendar_id}` | Admin xóa calendar và liên kết calendar-event theo FK cascade. |
| GET | `/calendars/{calendar_id}/events` | Liệt kê event trong calendar (phân trang). |
| POST | `/calendars/{calendar_id}/events` | Admin liên kết event thuộc sở hữu của mình; body `{"event_id": 12}`. |
| DELETE | `/calendars/{calendar_id}/events/{event_id}` | Admin gỡ liên kết, không xóa event. |

Visibility `members` cho phép active members xem event. Các giá trị visibility khác chỉ cho owner calendar, group creator hoặc admin/owner xem. API không cho sửa event của người khác qua calendar.

## Đề xuất thay đổi lịch và history

| Method | Path | Mô tả |
|---|---|---|
| POST | `/event-change-proposals` | Tạo đề xuất cho event gốc; cần `original_event_id`; group proposal cần `group_id` và event phải được share vào calendar của group. |
| GET | `/event-change-proposals` | Danh sách đề xuất do user tạo hoặc thuộc group user tham gia; lọc `status`, phân trang. |
| POST | `/event-change-proposals/{proposal_id}/resolve` | Group admin duyệt/từ chối với `{"status":"approved"}` hoặc `{"status":"rejected"}`. |
| GET | `/events/{event_id}/change-history` | Lịch sử event, phân trang. |

Proposal fields tùy chọn: `group_id`, `original_event_id`, `proposed_start_at`, `proposed_end_at`, `proposed_location`, `proposed_data_json`, `reason`. Khi approve, API áp dụng các trường event đã biết trong JSON (`title`, `kind`, `start_at`, `end_at`, `location`, `rrule`, `description`, `event_date`, `status`, `timezone`) cùng các trường proposed riêng, rồi ghi before/after vào `event_change_history`. Status đã resolve không thể resolve lại.

## Đổi ca

| Method | Path | Mô tả |
|---|---|---|
| POST | `/shift-swap-requests` | Tạo yêu cầu. Cần ít nhất `target_user_id` hoặc `group_id`; có thể gửi `original_event_id`, `target_event_id`, `message`. |
| GET | `/shift-swap-requests` | Danh sách yêu cầu của requester, target user hoặc active group member; lọc `status`, phân trang. |
| POST | `/shift-swap-requests/{request_id}/resolve` | Target user hoặc group admin gửi `{"status":"approved"}` hoặc `{"status":"rejected"}`. |

Theo quy tắc đã thống nhất, resolve chỉ cập nhật status và `resolved_at`; không tự thay đổi event hoặc người sở hữu event. Status chỉ được xử lý một lần.

## Workplaces

| Method | Path | Mô tả |
|---|---|---|
| POST | `/workplaces` | Tạo nơi làm việc của user hiện tại: `name`, tùy chọn `address`. |
| GET | `/workplaces` | Danh sách nơi làm việc do user tạo, phân trang. |
| GET | `/workplaces/{workplace_id}` | Chi tiết nơi làm việc của user. |
| PATCH | `/workplaces/{workplace_id}` | Sửa `name` hoặc `address`. |
| DELETE | `/workplaces/{workplace_id}` | Xóa workplace của user. |

## Planning

API lưu planning run/items thủ công; không tự chạy thuật toán lập kế hoạch vì schema/source không định nghĩa thuật toán.

| Method | Path | Mô tả |
|---|---|---|
| POST | `/planning-runs` | Tạo run của user; cần `planning_date`; tùy chọn horizon, `algorithm`, JSON snapshot/result, `status`. |
| GET | `/planning-runs` | Danh sách run của user, phân trang. |
| GET | `/planning-runs/{run_id}` | Chi tiết run. |
| PATCH | `/planning-runs/{run_id}` | Sửa horizon, algorithm, snapshot/result hoặc status. |
| DELETE | `/planning-runs/{run_id}` | Xóa run; items bị xóa theo FK cascade. |
| POST | `/planning-runs/{run_id}/items` | Thêm item; fields tùy chọn `task_id`, thời gian dự kiến, `priority_score`, `sequence_no`, `status`. |
| GET | `/planning-runs/{run_id}/items` | Danh sách item, phân trang. |
| PATCH | `/planning-items/{item_id}` | Sửa item thuộc run của user. |
| DELETE | `/planning-items/{item_id}` | Xóa item thuộc run của user. |

Task được liên kết phải thuộc user hiện tại; xóa task đặt `planning_items.task_id` thành null theo FK.

## Thiết bị nhận thông báo

| Method | Path | Mô tả |
|---|---|---|
| GET | `/user-devices` | Danh sách thiết bị của user hiện tại. |
| PUT | `/user-devices` | Upsert theo cặp `user_id + device_id`; body cần `device_id`, `platform`, tùy chọn `push_token`, `is_active`. Cập nhật `last_seen_at`. |
| DELETE | `/user-devices/{device_id}` | Xóa thiết bị theo row ID của user hiện tại. |

## Lỗi và quyền truy cập

Lỗi nghiệp vụ có dạng:

```json
{"detail": "Task not found"}
```

| Status | Dùng cho |
|---|---|
| 401 | Thiếu, sai hoặc hết hạn JWT; tài khoản không active. |
| 403 | Có đăng nhập nhưng không đủ quyền cho thao tác. |
| 404 | Không tìm thấy tài nguyên hoặc tài nguyên không thuộc phạm vi user (tránh tiết lộ dữ liệu người khác). |
| 409 | Email/trường unique trùng hoặc tài nguyên đã resolve. |
| 422 | JSON/Pydantic không hợp lệ hoặc vi phạm constraint của database. |
| 503 | Database không truy cập được. |
| 500 | Cấu hình server bắt buộc bị thiếu. |

Lỗi validation FastAPI có thể trả `detail` dạng danh sách. Client nên xử lý `detail` là string hoặc list.

## Ví dụ Dart dùng package http

```dart
import 'dart:convert';
import 'package:http/http.dart' as http;

class MyFlowApi {
  MyFlowApi(this.baseUrl);
  final String baseUrl;

  Future<Map<String, dynamic>> login(String email, String password) async {
    final response = await http.post(
      Uri.parse('$baseUrl/auth/login'),
      headers: {'Content-Type': 'application/json'},
      body: jsonEncode({'email': email, 'password': password}),
    );
    return _decode(response);
  }

  Future<Map<String, dynamic>> createTask(
    String token, Map<String, dynamic> task,
  ) async {
    final response = await http.post(
      Uri.parse('$baseUrl/tasks'),
      headers: {
        'Content-Type': 'application/json',
        'Authorization': 'Bearer $token',
      },
      body: jsonEncode(task),
    );
    return _decode(response);
  }

  Map<String, dynamic> _decode(http.Response response) {
    final body = jsonDecode(response.body);
    if (response.statusCode >= 200 && response.statusCode < 300) {
      return body as Map<String, dynamic>;
    }
    final detail = body is Map<String, dynamic> ? body['detail'] : body;
    throw Exception('HTTP ${response.statusCode}: $detail');
  }
}
```

## Giới hạn hiện tại

- Không có refresh token, logout, xóa tài khoản hoặc cập nhật email/mật khẩu.
- Shift swap chỉ ghi nhận quyết định; không sửa lịch sự kiện.
- Planning lưu dữ liệu run/items do client cung cấp, chưa tính lịch tự động.
- Database host Render không được ghi trong source; dùng URL môi trường đã cấu hình khi triển khai.
- CORS chưa cấu hình trong source; Flutter native không cần CORS, còn Flutter Web cần cấu hình origin phù hợp.

## Cấu hình môi trường backend

`.env` có `API_BASE_URL` để Flutter biết host API, `DATABASE_URL` để backend kết nối PostgreSQL và `JWT_SECRET` để ký/kiểm tra access token. Chỉ `API_BASE_URL` được ghi trong tài liệu; không đưa giá trị của `DATABASE_URL` hoặc `JWT_SECRET` vào Flutter, tài liệu chia sẻ hoặc log. Ứng dụng Flutter cần cấu hình Base URL riêng trong từng môi trường, không đọc `.env` của backend.

