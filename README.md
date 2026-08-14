# Social Calendar

Một repository chứa frontend React và backend Express, được deploy độc lập.

Tài liệu nền tảng database: [ERD V1](docs/database/ERD_V1.md).

Khởi tạo PostgreSQL local bằng `psql`:

```powershell
psql -W -U postgres -d postgres -f server/src/database/bootstrap.sql
psql -W -U postgres -d social_calendar -f server/src/database/migrations/0001_initial_schema.sql
psql -W -U postgres -d social_calendar -f server/src/database/verify-schema.sql
```

```text
Social Calendar/
├─ client/                  # React app (sẽ khởi tạo bằng Vite)
│  ├─ public/
│  └─ src/
├─ server/                  # Express API + PostgreSQL
│  ├─ src/
│  │  ├─ config/            # Environment và cấu hình ứng dụng
│  │  ├─ controllers/       # HTTP request/response layer
│  │  ├─ database/          # Kết nối DB, migrations, seeds
│  │  ├─ middlewares/       # Auth, validation, error handling
│  │  ├─ models/            # Data model/repository layer
│  │  ├─ routes/            # API route definitions
│  │  ├─ services/          # Business logic
│  │  ├─ utils/             # Hàm thuần dùng chung
│  │  └─ server.js          # Server entry point
│  ├─ tests/
│  │  ├─ unit/
│  │  ├─ integration/
│  │  └─ e2e/
│  ├─ .env                  # Không commit
│  └─ .env.example          # Template biến môi trường
├─ docs/
│  ├─ adr/                  # Architecture Decision Records
│  └─ api/                  # OpenAPI/API contract
├─ .github/workflows/       # CI cho cùng repository
└─ .gitignore
```

## Quy ước backend

- Route → Controller → Service → Model/Database.
- Controller không chứa business logic; các use case như tạo event chung, tìm giờ rảnh và gửi lời mời thuộc `services`.
- `server.js` chỉ khởi tạo HTTP server; khi bắt đầu code sẽ thêm `app.js` để cấu hình Express độc lập, giúp test dễ hơn.
- `.env` không được commit. Sao chép `.env.example` thành `.env` để chạy local.

## Biến môi trường client

Client dùng biến `VITE_*`, vì đây là các giá trị được Vite đưa vào browser bundle khi build. Chỉ dùng chúng cho cấu hình công khai như URL API, không dùng cho secret.

- `client/.env.example` là mẫu được commit.
- Mỗi máy tự sao chép thành `client/.env.local`; file này bị `.gitignore` loại trừ.
- Khi deploy client/server riêng, đặt `VITE_API_BASE_URL` bằng URL API thật tại dashboard của nền tảng deploy.
