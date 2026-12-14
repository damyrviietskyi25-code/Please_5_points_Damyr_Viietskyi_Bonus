-- створюю дві таблиці з різним порядком записів

CREATE SCHEMA bonus_brin;
SET search_path = bonus_brin, public;

CREATE TABLE enrolments_scrambled AS
SELECT enrolment_id, registered_at, status
FROM index_lab.enrolments
ORDER BY enrolment_id;

CREATE TABLE enrolments_by_time AS
SELECT * FROM enrolments_scrambled
ORDER BY registered_at, enrolment_id;

-- оновлюю статистику

VACUUM ANALYZE enrolments_scrambled;

VACUUM ANALYZE enrolments_by_time;

-- перевіряю кореляцію

SELECT tablename, correlation
FROM pg_stats
WHERE schemaname = 'bonus_brin'
AND attname = 'registered_at';

-- рахую реєстрації за перший тиждень березня

CREATE VIEW report_1 AS
SELECT status, COUNT(*) AS enrolments
FROM enrolments_scrambled
WHERE registered_at >= '2026-03-01 00:00+00'
AND registered_at < '2026-03-08 00:00+00'
GROUP BY status;

CREATE VIEW report_2 AS
SELECT status, COUNT(*) AS enrolments
FROM enrolments_by_time
WHERE registered_at >= '2026-03-01 00:00+00'
AND registered_at < '2026-03-08 00:00+00'
GROUP BY status;

-- перевіряю, чи збігаються результати

SELECT * FROM report_1 ORDER BY status;
SELECT * FROM report_2 ORDER BY status;

-- тест 1. BRIN на перемішаних даних

CREATE INDEX scrambled_brin
ON enrolments_scrambled USING BRIN (registered_at);

EXPLAIN (ANALYZE, BUFFERS)
SELECT * FROM report_1 ORDER BY status;

-- перевіряю, що буде, якщо змусити PostgreSQL використати BRIN

SET enable_seqscan = off;

EXPLAIN (ANALYZE, BUFFERS)
SELECT * FROM report_1 ORDER BY status;

RESET enable_seqscan;

-- тест 2. BRIN на відсортованих даних

CREATE INDEX time_brin
ON enrolments_by_time USING BRIN (registered_at);

EXPLAIN (ANALYZE, BUFFERS)
SELECT * FROM report_2 ORDER BY status;

-- перевіряю, скільки місця займають таблиці та індекси

SELECT relname, pg_size_pretty(pg_relation_size(oid))
FROM pg_class
WHERE relnamespace = 'bonus_brin'::regnamespace
AND relkind IN ('r', 'i');

-- тест 3. замінюю BRIN на B-tree

DROP INDEX time_brin;

CREATE INDEX time_btree
ON enrolments_by_time (registered_at);

EXPLAIN (ANALYZE, BUFFERS)
SELECT * FROM report_2 ORDER BY status;

-- перевіряю розмір B-tree

SELECT pg_size_pretty(pg_relation_size('time_btree'));

-- видаляю створену схему

RESET search_path;
DROP SCHEMA bonus_brin CASCADE;

-- відповіді на питання

-- 1. у E1 дати перемішані, тому діапазон від найменшої до найбільшої дати в кожній групі охоплює потрібний тиждень
-- BRIN перевірив усі 14559 сторінок
-- у цьому запуску BRIN спрацював за 192,4 мс, а послідовний пошук за 234,4 мс

-- 2. у E2 BRIN відібрав 5 груп по 128 сторінок, разом 640
-- крайні групи містили й інші дати, тому довелося відкинути 20716 записів

-- 3. у тесті E2 BRIN зайняв 24 КБ і перевірив 640 сторінок за 31.9 мс
-- у тесті E3 B-tree зайняв 43 МБ і використав 676 буферів за 34.3 мс
-- B-tree точніше знаходить записи, але для відсортованих дат я б обрав BRIN через його розмір

-- 4. наприклад, таблиця замовлень у піцерії
-- замовлення додаються за часом надходження, як у таблиці з тесту E2