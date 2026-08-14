# ERD V1 — Social Calendar

## Mục tiêu và các quyết định đã chốt

- Một user có thể sở hữu nhiều calendar.
- Event có thể lặp lại theo lịch, ví dụ mỗi thứ Hai.
- Lời mời `PENDING` được tính là **Tentative Busy** và bị coi là bận trong phép tìm giờ chung mặc định.
- Group event ở V1 hướng đến nhóm 5–20 người.
- Mọi timestamp lưu UTC (`TIMESTAMPTZ`); recurrence giữ thêm IANA timezone để lịch “mỗi thứ Hai 08:00” không lệch khi DST.

> Đây là ERD logic và physical design ban đầu. Chưa partition table; chỉ partition sau khi đo được workload/retention. Không lưu `free slots` vì đó là dữ liệu suy ra từ event.

## Sơ đồ quan hệ để vẽ trên draw.io

```text
users 1 ───< calendars 1 ───< events 0..1 ─── event_recurrences
  │                          │
  │                          └───< event_participants >─── 1 users
  │
  ├───< calendar_access >─── 1 calendars
  ├───< connections (requester_id)
  ├───< connections (addressee_id)
  └───< notifications
```

`events` N–N `users` thông qua `event_participants`.

`calendars` N–N `users` thông qua `calendar_access`.

## Bảng dữ liệu

### `users`

| Field | Type | Constraint | Ghi chú |
|---|---|---|---|
| `id` | UUID | PK | ID ổn định cho API và quan hệ |
| `email` | CITEXT | UNIQUE, NOT NULL | Không phân biệt hoa/thường |
| `username` | CITEXT | UNIQUE, NOT NULL | Dùng để tìm kiếm/kết nối |
| `password_hash` | TEXT | NOT NULL | Không lưu password gốc |
| `display_name` | VARCHAR(100) | NOT NULL | Tên hiển thị |
| `avatar_url` | TEXT | NULL | URL avatar |
| `timezone` | VARCHAR(64) | NOT NULL | IANA, ví dụ `Asia/Ho_Chi_Minh` |
| `created_at` | TIMESTAMPTZ | NOT NULL | Default `now()` |
| `updated_at` | TIMESTAMPTZ | NOT NULL | Default `now()` |

### `calendars`

| Field | Type | Constraint | Ghi chú |
|---|---|---|---|
| `id` | UUID | PK |  |
| `owner_id` | UUID | FK → `users.id`, NOT NULL | Chủ sở hữu |
| `name` | VARCHAR(100) | NOT NULL | Cá nhân, học tập, công việc… |
| `color` | VARCHAR(20) | NULL | Màu UI mặc định |
| `is_default` | BOOLEAN | NOT NULL, default false | Lịch mặc định của user |
| `created_at` | TIMESTAMPTZ | NOT NULL |  |
| `updated_at` | TIMESTAMPTZ | NOT NULL |  |

Constraint: `UNIQUE(owner_id) WHERE is_default = true`.

### `events`

`events` là đơn vị lịch cơ bản; event không lặp có một row. Event lặp có thêm row trong `event_recurrences`.

| Field | Type | Constraint | Ghi chú |
|---|---|---|---|
| `id` | UUID | PK |  |
| `calendar_id` | UUID | FK → `calendars.id`, NOT NULL | Lịch chứa event |
| `creator_id` | UUID | FK → `users.id`, NOT NULL | Người tạo event |
| `kind` | EVENT_KIND | NOT NULL | `PERSONAL` hoặc `GROUP` |
| `status` | EVENT_STATUS | NOT NULL | `SCHEDULED` hoặc `CANCELLED` |
| `title` | VARCHAR(255) | NOT NULL |  |
| `description` | TEXT | NULL |  |
| `location` | VARCHAR(255) | NULL |  |
| `start_at` | TIMESTAMPTZ | NOT NULL | Mốc bắt đầu/anchor event |
| `end_at` | TIMESTAMPTZ | NOT NULL | Mốc kết thúc/anchor event |
| `timezone` | VARCHAR(64) | NOT NULL | Timezone tại thời điểm tạo event |
| `is_all_day` | BOOLEAN | NOT NULL, default false |  |
| `is_private` | BOOLEAN | NOT NULL, default false | Người ngoài chỉ thấy `Bận` |
| `version` | INTEGER | NOT NULL, default 1 | Optimistic concurrency khi update |
| `created_at` | TIMESTAMPTZ | NOT NULL |  |
| `updated_at` | TIMESTAMPTZ | NOT NULL |  |

Constraints:

```text
CHECK(end_at > start_at)
```

### `event_recurrences`

Chỉ tồn tại khi event lặp. V1 áp dụng thay đổi cho **toàn bộ series**; chưa hỗ trợ sửa/xoá một occurrence riêng lẻ.

| Field | Type | Constraint | Ghi chú |
|---|---|---|---|
| `event_id` | UUID | PK, FK → `events.id` | Quan hệ 1–0..1 |
| `frequency` | RECURRENCE_FREQUENCY | NOT NULL | `DAILY`, `WEEKLY`, `MONTHLY` |
| `interval` | SMALLINT | NOT NULL, default 1 | Mỗi 1 tuần, 2 tuần… |
| `by_weekdays` | SMALLINT[] | NULL | `1..7`, dùng cho weekly |
| `until_at` | TIMESTAMPTZ | NULL | Kết thúc recurrence |
| `occurrence_count` | INTEGER | NULL | Giới hạn số lần; chỉ dùng một trong hai điều kiện kết thúc |
| `created_at` | TIMESTAMPTZ | NOT NULL |  |
| `updated_at` | TIMESTAMPTZ | NOT NULL |  |

Constraint: `CHECK(interval > 0)`.

### `connections`

| Field | Type | Constraint | Ghi chú |
|---|---|---|---|
| `id` | UUID | PK |  |
| `requester_id` | UUID | FK → `users.id`, NOT NULL | Người gửi lời mời |
| `addressee_id` | UUID | FK → `users.id`, NOT NULL | Người nhận |
| `status` | CONNECTION_STATUS | NOT NULL | `PENDING`, `ACCEPTED`, `DECLINED`, `BLOCKED` |
| `responded_at` | TIMESTAMPTZ | NULL |  |
| `created_at` | TIMESTAMPTZ | NOT NULL |  |
| `updated_at` | TIMESTAMPTZ | NOT NULL |  |

Constraints:

```text
CHECK(requester_id <> addressee_id)
UNIQUE(LEAST(requester_id, addressee_id), GREATEST(requester_id, addressee_id))
```

### `calendar_access`

| Field | Type | Constraint | Ghi chú |
|---|---|---|---|
| `calendar_id` | UUID | PK, FK → `calendars.id` |  |
| `viewer_id` | UUID | PK, FK → `users.id` | Người được xem |
| `permission` | CALENDAR_PERMISSION | NOT NULL | `BUSY_ONLY`, `VIEW_DETAILS` |
| `created_at` | TIMESTAMPTZ | NOT NULL |  |
| `updated_at` | TIMESTAMPTZ | NOT NULL |  |

Khoá chính kép: `(calendar_id, viewer_id)`.

### `event_participants`

| Field | Type | Constraint | Ghi chú |
|---|---|---|---|
| `event_id` | UUID | PK, FK → `events.id` | Event chung |
| `user_id` | UUID | PK, FK → `users.id` | Participant |
| `role` | PARTICIPANT_ROLE | NOT NULL | `ORGANIZER`, `INVITEE` |
| `response` | PARTICIPANT_RESPONSE | NOT NULL | `PENDING`, `ACCEPTED`, `DECLINED`, `EXPIRED` |
| `responded_at` | TIMESTAMPTZ | NULL |  |
| `response_deadline_at` | TIMESTAMPTZ | NULL | Quá hạn → `EXPIRED` |
| `created_at` | TIMESTAMPTZ | NOT NULL |  |
| `updated_at` | TIMESTAMPTZ | NOT NULL |  |

Khoá chính kép: `(event_id, user_id)`.

Rule availability mặc định:

```text
PERSONAL event SCHEDULED        → Busy
GROUP event, ACCEPTED           → Busy
GROUP event, PENDING            → Tentative Busy; strict availability coi là Busy
GROUP event, DECLINED/EXPIRED   → Không bận bởi event này
CANCELLED event                 → Không bận
```

### `notifications`

| Field | Type | Constraint | Ghi chú |
|---|---|---|---|
| `id` | UUID | PK |  |
| `recipient_id` | UUID | FK → `users.id`, NOT NULL | Người nhận |
| `type` | NOTIFICATION_TYPE | NOT NULL | Connection/event response… |
| `title` | VARCHAR(255) | NOT NULL | Text hiển thị |
| `body` | TEXT | NULL |  |
| `payload` | JSONB | NOT NULL, default `{}` | `eventId`, `connectionId` để điều hướng UI |
| `read_at` | TIMESTAMPTZ | NULL | NULL là chưa đọc |
| `created_at` | TIMESTAMPTZ | NOT NULL |  |

## Enum

```text
EVENT_KIND             = PERSONAL | GROUP
EVENT_STATUS           = SCHEDULED | CANCELLED
RECURRENCE_FREQUENCY   = DAILY | WEEKLY | MONTHLY
CONNECTION_STATUS      = PENDING | ACCEPTED | DECLINED | BLOCKED
CALENDAR_PERMISSION    = BUSY_ONLY | VIEW_DETAILS
PARTICIPANT_ROLE       = ORGANIZER | INVITEE
PARTICIPANT_RESPONSE   = PENDING | ACCEPTED | DECLINED | EXPIRED
NOTIFICATION_TYPE      = CONNECTION_REQUEST | CONNECTION_ACCEPTED |
                         EVENT_INVITATION | EVENT_RESPONSE |
                         EVENT_UPDATED | EVENT_CANCELLED
```

## Index plan theo workload

Không tạo index chỉ vì một column là FK. Tạo index phục vụ query có thật.

```text
users:               UNIQUE(email), UNIQUE(username)
calendars:           (owner_id)
events:              (calendar_id, start_at)
events:              (creator_id, start_at)
connections:         (addressee_id, status, created_at DESC)
calendar_access:     PK(calendar_id, viewer_id), (viewer_id)
event_participants:  PK(event_id, user_id), (user_id, response)
notifications:       (recipient_id, created_at DESC)
notifications:       partial (recipient_id, created_at DESC) WHERE read_at IS NULL
```

Khi có dữ liệu lớn và benchmark cho thấy query overlap là nút thắt, thêm:

```text
time_span = tstzrange(start_at, end_at, '[)')
GiST index trên (calendar_id, time_span) bằng extension btree_gist
```

Không thêm ngay trong migration đầu tiên nếu chưa đo; index tăng tốc đọc nhưng cũng làm write chậm hơn.

## Concurrency và đường mở rộng

- Tạo group event + participant + notification phải chạy trong một database transaction.
- Trước khi tạo event chung, service re-query busy intervals trong transaction; nếu slot không còn hợp lệ, trả `409 Conflict`.
- `events.version` dùng optimistic locking khi hai thao tác sửa cùng một event.
- Sau V1, nếu cần sửa/xoá một lần trong recurrence hoặc có quá nhiều recurring event, thêm `event_occurrences`/`event_exceptions` và materialize theo rolling horizon. Không tạo bảng này sớm vì V1 chỉ cần thao tác trên cả series.
- Nếu `events` hoặc `notifications` đạt quy mô rất lớn và retention theo thời gian rõ ràng, mới đánh giá partition theo tháng/quý sau benchmark.
