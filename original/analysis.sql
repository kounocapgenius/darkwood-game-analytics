/* Проект «Секреты Тёмнолесья»
 * Цель проекта: изучить влияние характеристик игроков и их игровых персонажей 
 * на покупку внутриигровой валюты «райские лепестки», а также оценить 
 * активность игроков при совершении внутриигровых покупок
 * 
 * Автор: Ветров Евгений
 * Дата: 27.05.2026
*/

-- Часть 1. Исследовательский анализ данных
-- Задача 1. Исследование доли платящих игроков

-- 1.1. Доля платящих пользователей по всем данным:
with countplayer as (select count (distinct id) as count_player , 
(select count(*) 
	from fantasy.users
	where payer=1) as count_pay_player
from fantasy.users)
select *, count_pay_player/count_player::real as pay_player
from countplayer;

-- 1.2. Доля платящих пользователей в разрезе расы персонажа:
with count_race_player as (select r.race , count (u.id) as count_player
from fantasy.users as u
left join FANTASY.race as r on u.race_id=r.race_id
group by r.race),
pay_race_player as(
select r.race , count (u.id) as pay_count_player
from fantasy.users as u
left join FANTASY.race as r on u.race_id=r.race_id
where u.payer=1
group by r.race
)
select crp.race ,prp.pay_count_player , crp.count_player , prp.pay_count_player/crp.count_player::real as dolya_pay_race
from count_race_player as crp
left join pay_race_player as prp on crp.race=prp.race 
order by prp.pay_count_player DESC;

-- Задача 2. Исследование внутриигровых покупок
-- 2.1. Статистические показатели по полю amount:
select count(transaction_id) , sum(amount) , min(amount) , max(amount) , avg(amount) ,PERCENTILE_DISC(0.5) WITHIN GROUP (ORDER BY amount) as mediana, STDDEV(amount)
from fantasy.events;

-- 2.2: Аномальные нулевые покупки:
select count(*), count(*)::real/ (
Select COUNT(*)
from fantasy.events) as dolya
from fantasy.events
where amount=0;

-- 2.3: Популярные эпические предметы:
SELECT
i.game_items, ROUND(COUNT(*)::numeric /(
SELECT COUNT(*)
FROM fantasy.events
WHERE amount > 0),4) AS sales_share,ROUND(COUNT(DISTINCT e.id)::numeric /
        (SELECT COUNT(DISTINCT id)
            FROM fantasy.events
            WHERE amount > 0),4) AS buyers_share
FROM fantasy.items i
JOIN fantasy.events e
    ON i.item_code = e.item_code
WHERE e.amount > 0
GROUP BY i.game_items
ORDER BY sales_share DESC;


-- Часть 2. Решение ad hoc-задачи
-- Задача: Зависимость активности игроков от расы персонажа:
-- Напишите ваш запрос здесь
WITH gamers_stat AS (
    SELECT
        race_id,
        COUNT(*) AS total_gamers
    FROM fantasy.users
    GROUP BY race_id
),
buyers_payers AS (
    SELECT
        race_id,
        COUNT(id) AS total_buyers,
        AVG(payer::numeric) AS payer_buyers_share
    FROM fantasy.users
    WHERE id IN (
        SELECT DISTINCT id
        FROM fantasy.events
        WHERE amount > 0
    )
    GROUP BY race_id
),
orders_stat AS (
    SELECT
        u.race_id,
        COUNT(e.transaction_id) AS total_orders,
        SUM(e.amount) AS total_amount
    FROM fantasy.events e
    JOIN fantasy.users u ON e.id = u.id
    WHERE e.amount > 0
    GROUP BY u.race_id)
SELECT
    r.race,
    gs.total_gamers,
    bp.total_buyers,
    ROUND(bp.total_buyers::numeric / gs.total_gamers,4) AS buyers_share,
    ROUND(bp.payer_buyers_share,4) AS payer_buyers_share,
    ROUND(os.total_orders::numeric / bp.total_buyers,2) AS orders_per_buyer,
    ROUND(os.total_amount::numeric / bp.total_buyers,2) AS total_amount_per_buyer,
    ROUND(os.total_amount::numeric / os.total_orders,2) AS avg_amount_per_order
FROM gamers_stat gs
left JOIN buyers_payers bp ON gs.race_id = bp.race_id
left JOIN orders_stat os ON gs.race_id = os.race_id
left JOIN fantasy.race r ON gs.race_id = r.race_id
ORDER BY orders_per_buyer DESC;
