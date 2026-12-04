-- 1. Таблиця користувачів (клієнти сервісу та їхній статус верифікації)
CREATE TABLE users (
    user_id SERIAL PRIMARY KEY,
    email VARCHAR(255) NOT NULL,
    kyc_status VARCHAR(20) NOT NULL, -- 'unverified', 'verified', 'blocked'
    created_at TIMESTAMP DEFAULT CURRENT_TIMESTAMP
);

-- 2. Таблиця гаманців (баланси користувачів у різних валютах)
CREATE TABLE wallets (
    wallet_id SERIAL PRIMARY KEY,
    user_id INT REFERENCES users(user_id),
    currency VARCHAR(3) NOT NULL,
    balance NUMERIC(15, 2) NOT NULL DEFAULT 0.00
);

-- 3. Таблиця транзакцій (журнал фінансових операцій)
CREATE TABLE transactions (
    tx_id SERIAL PRIMARY KEY,
    idempotency_key VARCHAR(64) NOT NULL,
    from_wallet_id INT REFERENCES wallets(wallet_id),
    to_wallet_id INT REFERENCES wallets(wallet_id),
    amount NUMERIC(15, 2) NOT NULL,
    tx_type VARCHAR(20) NOT NULL,   -- 'deposit', 'transfer', 'withdrawal'
    status VARCHAR(20) NOT NULL,    -- 'pending', 'completed', 'failed'
    created_at TIMESTAMP DEFAULT CURRENT_TIMESTAMP
);
