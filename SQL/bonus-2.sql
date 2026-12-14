SET TIME ZONE 'UTC';

-- визначаю, коли починається та закінчується кожен статус

WITH periods AS (
    SELECT registration_id, status, occurred_at AS start_at,
        LEAD(occurred_at) OVER (
            PARTITION BY registration_id
            ORDER BY occurred_at, event_id
        ) AS end_at
    FROM activity_lab.registration_events
),

-- рахую активні реєстрації на кінець кожного дня

daily AS (
    SELECT day, COUNT(registration_id) AS active_registrations
    FROM (
        SELECT DATE '2026-09-01' + i AS day
        FROM generate_series(0, 29) i
    ) calendar
    LEFT JOIN periods
        ON status = 'registered'
        AND start_at < day + 1
        AND (end_at >= day + 1 OR end_at IS NULL)
    GROUP BY day
)

-- порівнюю з попереднім днем

SELECT day, active_registrations,
    active_registrations - LAG(active_registrations)
    OVER (ORDER BY day) AS change_vs_previous_day
FROM daily
ORDER BY day;

-- перевіряю історію окремих реєстрацій

SELECT *
FROM activity_lab.registration_events
WHERE registration_id IN (110, 101, 104, 108, 102, 106)
ORDER BY registration_id, occurred_at, event_id;


-- відповіді на питання

-- 1. у результатах видно, що 4 вересня було 4 активні реєстрації, хоча подій не було
-- у P7 ми рахували саме події

-- 2. в історії реєстрації 110 видно, що її створили 20 серпня і не скасували

-- 3. для реєстрації 108 обидві події відбулися одночасно
-- через ORDER BY occurred_at, event_id скасування 14 йде після реєстрації 13
-- реєстрація одразу закінчилася, тому умова end_at >= day + 1 не виконується

-- 4. 30 вересня о 23:59:59 скасували реєстрації 102 і 106, тому залишилося 5 активних
-- реєстрація 106 почалася знову рівно опівночі й не пройшла перевірку start_at < day + 1