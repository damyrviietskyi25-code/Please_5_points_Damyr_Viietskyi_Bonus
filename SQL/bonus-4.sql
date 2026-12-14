-- перевіряю, чи різні підключення

SELECT pg_backend_pid();

-- перевіряю, чи вільні номери для тестових бронювань

SELECT COUNT(*) FROM advanced_lab.bookings
WHERE booking_id >= 900000;

-- шукаю вільні кімнати на 30 людей або більше

CREATE VIEW advanced_lab.free_rooms_bonus AS
SELECT r.room_id
FROM advanced_lab.rooms r
WHERE r.capacity >= 30
AND NOT EXISTS (
    SELECT 67
    FROM advanced_lab.bookings b
    WHERE b.room_id = r.room_id
    AND b.starts_at < '2026-10-20 11:00+00'
    AND b.ends_at > '2026-10-20 10:00+00'
);

-- тест 1. FOR UPDATE

-- вкладка A. бронюю першу вільну кімнату

BEGIN;
SELECT * FROM advanced_lab.free_rooms_bonus
ORDER BY room_id LIMIT 1 FOR UPDATE;

INSERT INTO advanced_lab.bookings
VALUES (900001, 2, '2026-10-20 10:00+00', '2026-10-20 11:00+00');

-- вкладка B. шукаю кімнату на той самий час

BEGIN;
SELECT * FROM advanced_lab.free_rooms_bonus
ORDER BY room_id LIMIT 1 FOR UPDATE;

-- вкладка A. підтверджую бронювання

COMMIT;

-- вкладка B. бронюю отриману кімнату

INSERT INTO advanced_lab.bookings
VALUES (900002, 2, '2026-10-20 10:00+00', '2026-10-20 11:00+00');
COMMIT;

-- перевіряю результат та видаляю бронювання

SELECT * FROM advanced_lab.bookings
WHERE booking_id >= 900000;

DELETE FROM advanced_lab.bookings
WHERE booking_id IN (900001, 900002);


-- тест 2. FOR UPDATE SKIP LOCKED

-- вкладка A. бронюю першу вільну кімнату

BEGIN;
SELECT * FROM advanced_lab.free_rooms_bonus
ORDER BY room_id LIMIT 1 FOR UPDATE SKIP LOCKED;

INSERT INTO advanced_lab.bookings
VALUES (900001, 2, '2026-10-20 10:00+00', '2026-10-20 11:00+00');

-- вкладка B. пропускаю заблоковані кімнати

BEGIN;
SELECT * FROM advanced_lab.free_rooms_bonus
ORDER BY room_id LIMIT 1 FOR UPDATE SKIP LOCKED;

-- вкладка A. підтверджую бронювання

COMMIT;

-- вкладка B. бронюю отриману кімнату

INSERT INTO advanced_lab.bookings
VALUES (900002, 4, '2026-10-20 10:00+00', '2026-10-20 11:00+00');
COMMIT;

-- перевіряю результат та видаляю бронювання

SELECT * FROM advanced_lab.bookings
WHERE booking_id >= 900000;

DELETE FROM advanced_lab.bookings
WHERE booking_id IN (900001, 900002);

-- перевіряю, чи залишилося 200000 записів

SELECT COUNT(*) AS total_bookings,
       COUNT(*) FILTER (WHERE booking_id >= 900000) AS test_bookings
FROM advanced_lab.bookings;

DROP VIEW advanced_lab.free_rooms_bonus;


-- відповіді на питання

-- 1. як ми й обговорювали на захисті асайменту 3, за замовчуванням стоїть Read Committed, тому коли B запустив запит, A ще не підтвердив бронювання і новий запис у bookings не показувався
-- а вже після коміту транзакції A база перевірила рядок у rooms, але не виконувала заново NOT EXISTS по bookings, тому B усе одно порахував, що кімната 2 вільна

-- 2. можна повісити на bookings обмеження EXCLUDE USING gist (як у Bonus 1), щоб сама база не давала записати перетин часу для однієї кімнати

-- 3. ні, не робить: якщо A після SELECT одразу зробить COMMIT і відпустить кімнату ще до вставки в bookings, то B забере ту саму кімнату 2
-- або якщо B працює в REPEATABLE READ зі старим знімком даних після коміту A — кімната вже вільна, а нової броні B ще не бачить

-- 4. коли клієнту потрібна не будь-яка вільна кімната, а якась конкретна (наприклад, саме кімната 2)
-- зі SKIP LOCKED запит мовчки пропустить її замість того, щоб почекати або сказати, що вона зайнята