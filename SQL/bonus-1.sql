-- !результати тестів додав коментарями!
-- !бо T1 і T3 спеціально падають з помилкою і в CSV не вивантажуються!

-- забороняю видавати одну книгу двом людям одночасно

CREATE EXTENSION IF NOT EXISTS btree_gist;

ALTER TABLE library_lab.loans
ADD CONSTRAINT loans_no_overlap
EXCLUDE USING gist (
    copy_id WITH =,
    tstzrange(borrowed_at, returned_at, '[)') WITH &&
);

-- тест 1. книгу вже брали на цей період

BEGIN;
INSERT INTO library_lab.loans
VALUES (2001, 2, 101, '2026-09-03 12:00+03', '2026-09-10 12:00+03', NULL);
ROLLBACK;
-- ERROR:  conflicting key value violates exclusion constraint "loans_no_overlap"
-- SQL state: 23P01
-- Detail: Key (copy_id, tstzrange(borrowed_at, returned_at, '[)'::text))=(101, ["2026-09-03 09:00:00+00",)) conflicts with existing key (copy_id, tstzrange(borrowed_at, returned_at, '[)'::text))=(101, ["2026-09-01 06:00:00+00","2026-09-05 07:00:00+00")).

-- тест 2. беру книгу в момент її повернення

BEGIN;
INSERT INTO library_lab.loans
VALUES (2002, 2, 101, '2026-09-05 10:00+03', '2026-09-06 10:00+03', '2026-09-06 09:00+03');
ROLLBACK;
-- INSERT 0 1

-- тест 3. книгу ще не повернули

BEGIN;
INSERT INTO library_lab.loans
VALUES (2003, 2, 101, '2026-12-01 10:00+03', '2026-12-08 10:00+03', NULL);
ROLLBACK;
-- ERROR:  conflicting key value violates exclusion constraint "loans_no_overlap"
-- SQL state: 23P01
-- Detail: Key (copy_id, tstzrange(borrowed_at, returned_at, '[)'::text))=(101, ["2026-12-01 07:00:00+00",)) conflicts with existing key (copy_id, tstzrange(borrowed_at, returned_at, '[)'::text))=(101, ["2026-09-10 06:00:00+00",)).

-- тест 4. беру інший екземпляр тієї ж книги

BEGIN;
INSERT INTO library_lab.loans
VALUES (2004, 2, 102, '2026-12-01 10:00+03', '2026-12-08 10:00+03', NULL);
ROLLBACK;
-- INSERT 0 1

-- тест 5. повертаю книгу і одразу видаю її знову

BEGIN;
UPDATE library_lab.loans
SET returned_at = '2026-09-15 09:00+03'
WHERE loan_id = 1003;

INSERT INTO library_lab.loans
VALUES (2005, 2, 101, '2026-09-15 09:00+03', '2026-09-22 09:00+03', NULL);
ROLLBACK;
-- UPDATE 1
-- INSERT 0 1

-- відповіді на питання

-- 1. у тесті T1 видно, що потрібно порівнювати дві позики
-- CHECK перевіряє один запис, а зовнішній ключ перевіряє існування іншого запису

-- 2. у тесті T2 книгу вдалося видати в момент повернення завдяки [)
-- з [] обидві позики включали б цей момент

-- 3. у тесті T3 видно, що книгу 101 не вдалося видати повторно
-- через NULL у returned_at попередня позика не має кінцевої дати

-- 4. при одночасному SELECT обидва користувачі можуть побачити вільну книгу
-- якщо першу видачу ще не підтвердили, база може зачекати й перевірити конфлікт знову
-- обидві видачі з перетином зберегти не вийде