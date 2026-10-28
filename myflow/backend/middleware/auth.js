const jwt = require('jsonwebtoken');

module.exports = function authenticateToken(req, res, next) {
  const authHeader = req.header('Authorization');
  if (!authHeader || !authHeader.startsWith('Bearer ')) {
    return res.status(401).json({ message: 'Thiếu Token xác thực' });
  }

  const token = authHeader.slice(7).trim();
  if (!token) {
    return res.status(401).json({ message: 'Thiếu Token xác thực' });
  }

  try {
    if (!process.env.JWT_SECRET) {
      return res.status(500).json({ message: 'Backend chưa cấu hình JWT_SECRET' });
    }
    const verified = jwt.verify(token, process.env.JWT_SECRET);
    if (!verified.id) return res.status(403).json({ message: 'Token không chứa user id hợp lệ' });
    req.user = verified;
    next();
  } catch (err) {
    return res.status(403).json({ message: 'Token không hợp lệ hoặc đã hết hạn' });
  }
};
