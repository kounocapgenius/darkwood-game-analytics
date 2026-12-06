/* «Секреты Темнолесья»: анализ покупок и ad hoc задача.
 * Автор исходной работы: Евгений Ветров, май 2026.
 * Версия для портфолио: уточнены метрики и обработка пустых групп.
 * Диалект: PostgreSQL. Доли возвращаются в диапазоне от 0 до 1.
 * Платящий игрок (payer = 1) покупает валюту за реальные деньги.
 * Внутриигровой покупатель имеет хотя бы одну транзакцию amount > 0.
 */

-- 1.1. Количество зарегистрированных и платящих игроков, доля платящих.
SELECT
    COUNT(*) AS registered_players,
    COUNT(*) FILTER (WHERE payer = 1) AS paying_players,
    ROUND(COUNT(*) FILTER (WHERE payer = 1)::numeric
        / NULLIF(COUNT(*), 0), 4) AS paying_players_share
FROM fantasy.users;

-- 1.2. Те же показатели в разрезе расы персонажа.
SELECT
    u.race_id,
    r.race,
    COUNT(*) FILTER (WHERE u.payer = 1) AS paying_players,
    COUNT(*) AS registered_players,
    ROUND(COUNT(*) FILTER (WHERE u.payer = 1)::numeric
        / NULLIF(COUNT(*), 0), 4) AS paying_players_share
FROM fantasy.users AS u
LEFT JOIN fantasy.race AS r ON u.race_id = r.race_id
GROUP BY u.race_id, r.race
ORDER BY paying_players_share DESC, u.race_id;

-- 2.1. Описательная статистика всех транзакций, включая нулевые.
-- Медиана дискретная, стандартное отклонение выборочное — как в исходнике.
SELECT
    COUNT(*) AS purchases,
    SUM(amount) AS total_amount,
    MIN(amount) AS min_amount,
    MAX(amount) AS max_amount,
    AVG(amount) AS avg_amount,
    PERCENTILE_DISC(0.5) WITHIN GROUP (ORDER BY amount) AS median_amount,
    STDDEV_SAMP(amount) AS stddev_amount
FROM fantasy.events;

-- 2.2. Количество и доля транзакций с нулевой стоимостью.
SELECT
    COUNT(*) FILTER (WHERE amount = 0) AS zero_amount_purchases,
    ROUND(COUNT(*) FILTER (WHERE amount = 0)::numeric
        / NULLIF(COUNT(*), 0), 6) AS zero_amount_share
FROM fantasy.events;

-- 2.3. Популярность предметов: число продаж, доля продаж и охват покупателей.
-- Учитываются только amount > 0. Сортировка по охвату уникальных покупателей.
WITH valid_purchases AS (
    SELECT id, item_code
    FROM fantasy.events
    WHERE amount > 0
), totals AS (
    SELECT COUNT(*) AS purchases, COUNT(DISTINCT id) AS buyers
    FROM valid_purchases
)
SELECT
    i.item_code,
    i.game_items,
    COUNT(v.item_code) AS sales_count,
    ROUND(COUNT(v.item_code)::numeric / NULLIF(t.purchases, 0), 4) AS sales_share,
    COUNT(DISTINCT v.id) AS buyers_count,
    ROUND(COUNT(DISTINCT v.id)::numeric / NULLIF(t.buyers, 0), 4) AS buyers_share
FROM fantasy.items AS i
LEFT JOIN valid_purchases AS v ON i.item_code = v.item_code
CROSS JOIN totals AS t
GROUP BY i.item_code, i.game_items, t.purchases, t.buyers
ORDER BY buyers_share DESC NULLS LAST, sales_count DESC, i.item_code;

-- 3. Ad hoc: сравнение покупательской активности рас персонажей.
-- Сначала считаем метрики каждого покупателя, затем усредняем по расам.
-- avg_purchase_amount_per_buyer даёт каждому покупателю одинаковый вес.
-- weighted_avg_purchase_amount даёт каждой транзакции одинаковый вес.
WITH buyer_stats AS (
    SELECT
        id,
        COUNT(*) AS purchases,
        SUM(amount)::numeric AS total_amount,
        AVG(amount)::numeric AS avg_purchase_amount
    FROM fantasy.events
    WHERE amount > 0
    GROUP BY id
)
SELECT
    u.race_id,
    r.race,
    COUNT(*) AS registered_players,
    COUNT(b.id) AS buyers,
    ROUND(COUNT(b.id)::numeric / NULLIF(COUNT(*), 0), 4) AS buyers_share,
    ROUND(COUNT(*) FILTER (WHERE b.id IS NOT NULL AND u.payer = 1)::numeric
        / NULLIF(COUNT(b.id), 0), 4) AS paying_buyers_share,
    ROUND(AVG(b.purchases), 2) AS purchases_per_buyer,
    ROUND(AVG(b.avg_purchase_amount), 2) AS avg_purchase_amount_per_buyer,
    ROUND(AVG(b.total_amount), 2) AS total_amount_per_buyer,
    ROUND(SUM(b.total_amount) / NULLIF(SUM(b.purchases), 0), 2)
        AS weighted_avg_purchase_amount
FROM fantasy.users AS u
LEFT JOIN buyer_stats AS b ON u.id = b.id
LEFT JOIN fantasy.race AS r ON u.race_id = r.race_id
GROUP BY u.race_id, r.race
ORDER BY purchases_per_buyer DESC NULLS LAST, u.race_id;
