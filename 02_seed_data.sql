-- 1. Наповнення таблиці користувачів
-- BUG-01: Навмисно додано дублікат email ('alice@example.com')
INSERT INTO users (email, kyc_status) VALUES
('alice@example.com', 'verified'),
('bob@example.com', 'unverified'),
('alice@example.com', 'verified'),
('charlie@example.com', 'blocked');

-- 2. Наповнення таблиці гаманців
-- BUG-02: Навмисно додано гаманець із від'ємним балансом (wallet_id = 4, -150.00 UAH)
INSERT INTO wallets (user_id, currency, balance) VALUES
(1, 'UAH', 5000.00),
(2, 'UAH', 1000.00),
(3, 'USD', 200.00),
(4, 'UAH', -150.00);

-- 3. Наповнення таблиці транзакцій
INSERT INTO transactions (idempotency_key, from_wallet_id, to_wallet_id, amount, tx_type, status, created_at) VALUES
-- Валідне поповнення для Alice (баланс був 0 -> став 5000)
('key-001', NULL, 1, 5000.00, 'deposit', 'completed', NOW() - INTERVAL '2 days'),

-- Валідне поповнення для Bob (баланс став 1000)
('key-002', NULL, 2, 1000.00, 'deposit', 'completed', NOW() - INTERVAL '1 day'),

-- BUG-03 & BUG-04: Дублікат транзакції з тим самим idempotency_key ('key-002'), що також створює розбіжність балансу
('key-002', NULL, 2, 1000.00, 'deposit', 'completed', NOW() - INTERVAL '1 day'),

-- BUG-06: Зависла транзакція у статусі 'pending' понад 24 години (30 годин)
('key-003', 1, 2, 500.00, 'transfer', 'pending', NOW() - INTERVAL '30 hours'),

-- BUG-05: Успішна вихідна транзакція заблокованого користувача (Charlie, user_id = 4, wallet_id = 4)
('key-004', 4, 1, 300.00, 'withdrawal', 'completed', NOW() - INTERVAL '2 hours');
