-- BUG-01: Перевірка на дублікати email (порушення унікальності акаунтів)
-- Очікуваний результат: 0 рядків
SELECT email, COUNT(*) AS cnt
FROM users
GROUP BY email
HAVING COUNT(*) > 1;

-- BUG-02: Пошук гаманців з від'ємним балансом (критичний фінансовий баг)
-- Очікуваний результат: 0 рядків
SELECT * FROM wallets
WHERE balance < 0;

-- BUG-03: Перевірка на подвійні транзакції за idempotency_key
-- Очікуваний результат: 0 рядків
SELECT idempotency_key, COUNT(*) AS duplicate_count
FROM transactions
GROUP BY idempotency_key
HAVING COUNT(*) > 1;

-- BUG-04: Звірка балансу (Reconciliation): фактичний баланс vs сума completed транзакцій
-- Очікуваний результат: 0 рядків
WITH calculated AS (
    SELECT 
        w.wallet_id,
        w.balance AS current_balance,
        COALESCE(SUM(CASE WHEN t.to_wallet_id = w.wallet_id AND t.status = 'completed' THEN t.amount ELSE 0 END), 0) -
        COALESCE(SUM(CASE WHEN t.from_wallet_id = w.wallet_id AND t.status = 'completed' THEN t.amount ELSE 0 END), 0) AS expected_balance
    FROM wallets w
    LEFT JOIN transactions t ON w.wallet_id IN (t.from_wallet_id, t.to_wallet_id)
    GROUP BY w.wallet_id, w.balance
)
SELECT * FROM calculated
WHERE current_balance <> expected_balance;

-- BUG-05: Транзакції заблокованих користувачів або без KYC (Compliance / бізнес-логіка)
-- Очікуваний результат: 0 рядків
SELECT t.tx_id, u.user_id, u.kyc_status, t.amount, t.status
FROM transactions t
JOIN wallets w ON t.from_wallet_id = w.wallet_id
JOIN users u ON w.user_id = u.user_id
WHERE u.kyc_status <> 'verified' AND t.status = 'completed';

-- BUG-06: Завислі транзакції ('pending' більше 24 годин)
-- Очікуваний результат: 0 рядків
SELECT * FROM transactions
WHERE status = 'pending'
  AND created_at < NOW() - INTERVAL '24 hours';


-- BUG-07: Відхилена транзакція ('failed'), але гроші списалися з балансу (порушення атомарності)
-- Очікуваний результат: 0 рядків
WITH expected AS (
    SELECT 
        w.wallet_id,
        w.balance AS current_balance,
        COALESCE(SUM(CASE WHEN t.to_wallet_id = w.wallet_id AND t.status = 'completed' THEN t.amount ELSE 0 END), 0) -
        COALESCE(SUM(CASE WHEN t.from_wallet_id = w.wallet_id AND t.status = 'completed' THEN t.amount ELSE 0 END), 0) AS expected_balance
    FROM wallets w
    LEFT JOIN transactions t ON w.wallet_id IN (t.from_wallet_id, t.to_wallet_id)
    GROUP BY w.wallet_id, w.balance
)
SELECT 
    t.tx_id,
    t.idempotency_key,
    t.from_wallet_id,
    t.amount AS failed_amount,
    e.current_balance,
    e.expected_balance,
    (e.expected_balance - e.current_balance) AS missing_money
FROM transactions t
JOIN expected e ON t.from_wallet_id = e.wallet_id
WHERE t.status = 'failed'
  AND e.current_balance < e.expected_balance;

