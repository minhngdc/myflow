const { Pool } = require('pg');
require('dotenv').config();

// 1. Kiểm tra các biến môi trường bắt buộc
const requiredEnvVars = ['DB_USER', 'DB_PASSWORD', 'DB_HOST', 'DB_PORT', 'DB_NAME', 'JWT_SECRET'];
const missingVars = requiredEnvVars.filter((key) => !process.env[key]);

if (missingVars.length > 0) {
  console.warn('\x1b[33m⚠️  [CẢNH BÁO MÔI TRƯỜNG] Thiếu các biến môi trường sau trong file .env:\x1b[0m');
  missingVars.forEach((key) => console.warn(`   \x1b[33m- ${key}\x1b[0m`));
}

// 2. Cấu hình pg.Pool
const dbConfig = {
  user: process.env.DB_USER || 'postgres',
  host: process.env.DB_HOST || 'localhost',
  database: process.env.DB_NAME || 'myflow_db',
  password: process.env.DB_PASSWORD,
  port: parseInt(process.env.DB_PORT, 10) || 5432,
};

const pool = new Pool(dbConfig);

// 3. Lắng nghe lỗi trên client ở trạng thái rỗi (idle client) để tránh crash tiến trình
pool.on('error', (err) => {
  console.error('Unexpected error on idle client', err);
});

// 4. Kiểm tra kết nối ban đầu an toàn (Non-fatal try-catch)
// Tuyệt đối không gọi process.exit() hay ném unhandled error để server Express tiếp tục sống
(async () => {
  try {
    const client = await pool.connect();
    try {
      await client.query('SELECT NOW()');
      console.log(
        `\x1b[32m✔ [PostgreSQL] Kết nối thành công đến database "${dbConfig.database}" tại ${dbConfig.host}:${dbConfig.port} (User: ${dbConfig.user})\x1b[0m`
      );
    } finally {
      client.release();
    }
  } catch (err) {
    const errorCode = err.code || (err.errors && err.errors[0]?.code) || 'UNKNOWN';
    const errorMessage =
      err.message ||
      (err.errors && err.errors.map((e) => e.message).join('; ')) ||
      'Không thể kết nối đến cơ sở dữ liệu PostgreSQL';

    console.error('\x1b[31m%s\x1b[0m', '==================================================');
    console.error('\x1b[31m❌ [LỖI KẾT NỐI POSTGRESQL]\x1b[0m');
    console.error(`\x1b[31m- Thông báo lỗi (Message) :\x1b[0m ${errorMessage}`);
    console.error(`\x1b[31m- Mã lỗi (Code)           :\x1b[0m ${errorCode}`);
    console.error(`\x1b[36m- Host                    :\x1b[0m ${dbConfig.host}`);
    console.error(`\x1b[36m- Port                    :\x1b[0m ${dbConfig.port}`);
    console.error(`\x1b[36m- User                    :\x1b[0m ${dbConfig.user}`);
    console.error(`\x1b[36m- Database mục tiêu       :\x1b[0m ${dbConfig.database}`);
    console.error(
      '\x1b[33m⚠️  [SERVER SURVIVAL] Express server vẫn tiếp tục chạy. Các API gọi DB sẽ trả về HTTP 500 thay vì sập toàn bộ ứng dụng.\x1b[0m'
    );
    console.error('\x1b[31m%s\x1b[0m', '==================================================');
  }
})();

module.exports = pool;