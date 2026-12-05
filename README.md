# fintech-wallet-sql-qa
SQL portfolio project for QA Engineer: database integrity checks, balance reconciliation, and bug detection in a Fintech Wallet (PostgreSQL).

# Fintech Wallet SQL QA Portfolio

Проєкт демонструє практичні навички тестування баз даних (**PostgreSQL**) у фінтех-домені: перевірку цілісності даних, валідацію фінансової бізнес-логіки, звірку балансів (reconciliation) та виявлення критичних дефектів бекенду за допомогою SQL.

## Стек технологій та QA-навички
* **СУБД:** PostgreSQL 17 (розгорнуто у хмарному середовищі Neon)
* **SQL-інструменти:** `JOIN` / `LEFT JOIN`, `GROUP BY` + `HAVING`, CTE (`WITH`), умовна агрегація (`CASE WHEN`, `COALESCE`), робота з часовими інтервалами (`INTERVAL`).
* **Напрямки тестування БД:**
  * Перевірка цілісності даних та обмежень (Data Integrity & Constraints).
  * Звірка балансів гаманців з історією транзакцій (Balance Reconciliation).
  * Перевірка ідемпотентності платіжних операцій.
  * Тестування бізнес-логіки безпеки (KYC / Compliance) та атомарності транзакцій.

---

## Структура репозиторію
* `01_schema.sql` — створення таблиць (`users`, `wallets`, `transactions`) та зв'язків між ними.
* `02_seed_data.sql` — наповнення БД тестовими даними (валідні контрольні кейси + навмисно закладені дефекти).
* `03_qa_checks.sql` — набір діагностичних SQL-запитів для виявлення багів.
* `screenshots/` — скріншоти результатів виконання запитів у SQL Editor.

---

## Архітектура бази даних (Database Schema)

База моделює роботу електронного гаманця та складається з 3 пов'язаних таблиць:

1. **`users`** — облікові записи клієнтів:
   * `user_id` (PK) — унікальний ID користувача.
   * `email` — електронна пошта клієнта.
   * `kyc_status` — статус верифікації (`unverified`, `verified`, `blocked`).
   * `created_at` — дата реєстрації.
2. **`wallets`** — мультивалютні гаманці клієнтів:
   * `wallet_id` (PK) — унікальний ID гаманця.
   * `user_id` (FK → `users.user_id`) — власник гаманця.
   * `currency` — код валюти (`UAH`, `USD`).
   * `balance` — поточний баланс (`NUMERIC(15, 2)`).
3. **`transactions`** — журнал фінансових операцій:
   * `tx_id` (PK) — унікальний ID транзакції.
   * `idempotency_key` — ключ захисту від повторної обробки запиту.
   * `from_wallet_id` (FK → `wallets.wallet_id`) — гаманець відправника (`NULL` для поповнення ззовні).
   * `to_wallet_id` (FK → `wallets.wallet_id`) — гаманець отримувача.
   * `amount` — сума операції.
   * `tx_type` — тип операції (`deposit`, `transfer`, `withdrawal`).
   * `status` — статус обробки (`pending`, `completed`, `failed`).
   * `created_at` — час створення транзакції.

---

## Як запустити проєкт
1. Створіть безкоштовну базу PostgreSQL у будь-якому хмарному сервісі (наприклад, **Neon**, **Supabase**) або онлайн-пісочниці (**DB Fiddle**).
2. Виконайте скрипт `01_schema.sql` для створення таблиць.
3. Виконайте скрипт `02_seed_data.sql` для завантаження тестових даних.
4. По черзі запускайте перевірочні запити з файлу `03_qa_checks.sql`.

---

## Знайдені дефекти та SQL-перевірки (Bug Reports)

### BUG-01: Дублікати email при реєстрації (Порушення унікальності)
* **Severity:** Major
* **Бізнес-правило:** Один email може належати лише одному акаунту.
* **SQL-запит:**
```sql
SELECT email, COUNT(*) AS cnt
FROM users
GROUP BY email
HAVING COUNT(*) > 1;
```
* **Очікуваний результат:** Запит повертає 0 рядків.
* **Фактичний результат:** Знайдено 2 акаунти з поштою `alice@example.com`.
* **Скріншот:** ![Duplicate Emails](screenshots/check_1_duplicates.png)

---

### BUG-02: Від'ємний баланс на дебетовому гаманці
* **Severity:** Critical
* **Бізнес-правило:** Баланс гаманця не може бути меншим за `0.00`.
* **SQL-запит:**
```sql
SELECT * FROM wallets
WHERE balance < 0;
```
* **Очікуваний результат:** Запит повертає 0 рядків.
* **Фактичний результат:** Гаманець `wallet_id = 4` має баланс `-150.00 UAH`.
* **Скріншот:** ![Negative Balance](screenshots/check_2_negative_balance.png)

---

### BUG-03: Повторна обробка транзакції за одним `idempotency_key`
* **Severity:** Critical
* **Бізнес-правило:** Ключ ідемпотентності має бути унікальним для запобігання подвійному списанню/нарахуванню коштів.
* **SQL-запит:**
```sql
SELECT idempotency_key, COUNT(*) AS duplicate_count
FROM transactions
GROUP BY idempotency_key
HAVING COUNT(*) > 1;
```
* **Очікуваний результат:** Запит повертає 0 рядків.
* **Фактичний результат:** Транзакція з ключем `key-002` виконана двічі (`duplicate_count = 2`).
* **Скріншот:** ![Idempotency Bug](screenshots/check_3_idempotency.png)

---

### BUG-04: Розбіжність між поточним балансом та історією транзакцій
* **Severity:** Critical
* **Бізнес-правило:** Поточний баланс має точно дорівнювати сумі всіх завершених (`completed`) поповнень мінус списання.
* **SQL-запит:**
```sql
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
```
* **Очікуваний результат:** Запит повертає 0 рядків.
* **Фактичний результат:** Виявлено розбіжності між `current_balance` та `expected_balance` (валідний контрольний гаманець `wallet_id = 5` коректно відсіяно).
* **Скріншот:** ![Balance Reconciliation](screenshots/check_4_reconciliation.png)

---

### BUG-05: Успішна вихідна транзакція заблокованого користувача (Compliance)
* **Severity:** Critical
* **Бізнес-правило:** Користувачі зі статусом `blocked` або `unverified` не можуть здійснювати вихідні платежі.
* **SQL-запит:**
```sql
SELECT t.tx_id, u.user_id, u.kyc_status, t.amount, t.status
FROM transactions t
JOIN wallets w ON t.from_wallet_id = w.wallet_id
JOIN users u ON w.user_id = u.user_id
WHERE u.kyc_status <> 'verified' AND t.status = 'completed';
```
* **Очікуваний результат:** Запит повертає 0 рядків.
* **Фактичний результат:** Заблокований користувач (`user_id = 4`) провів транзакцію на `300.00 UAH`.
* **Скріншот:** ![Blocked User Transaction](screenshots/check_5_kyc_blocked.png)

---

### BUG-06: «Зависла» транзакція у статусі `pending` понад 24 години
* **Severity:** Major
* **Бізнес-правило:** Перекази не повинні перебувати в обробці довше 24 годин без переходу в `completed` або `failed`.
* **SQL-запит:**
```sql
SELECT * FROM transactions
WHERE status = 'pending'
  AND created_at < NOW() - INTERVAL '24 hours';
```
* **Очікуваний результат:** Запит повертає 0 рядків.
* **Фактичний результат:** Транзакція `key-003` перебуває у статусі `pending` понад 30 годин.
* **Скріншот:** ![Stuck Pending](screenshots/check_6_pending_stuck.png)

---

### BUG-07: Списання коштів при відхиленій транзакції (`failed`)
* **Severity:** Critical
* **Бізнес-правило:** Якщо транзакція завершилася зі статусом `failed`, баланс відправника не повинен змінюватися (порушення атомарності).
* **SQL-запит:**
```sql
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
```
* **Очікуваний результат:** Запит повертає 0 рядків.
* **Фактичний результат:** Транзакція `key-007` має статус `failed`, але з гаманця `wallet_id = 6` списано `400.00 UAH`.
* **Скріншот:** ![Failed Transaction Deduction](screenshots/check_7_failed_deducted.png)

---

## Рекомендації щодо запобігання дефектам (Prevention)
* Додати обмеження **`UNIQUE`** на поля `users.email` та `transactions.idempotency_key`.
* Додати обмеження **`CHECK (balance >= 0)`** у таблицю `wallets` та **`CHECK (amount > 0)`** у таблицю `transactions`.
* Обгорнути списання коштів та зміну статусу транзакції в єдину ACID-транзакцію БД (`BEGIN ... COMMIT / ROLLBACK`).
