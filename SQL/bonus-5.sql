-- рахую середні щомісячні втрати та залишок коштів на кінець вересня

WITH metrics AS (
    SELECT company_id, COUNT(*) AS reports,
        AVG(operating_cost_usd - revenue_usd) AS burn,
        MAX(cash_balance_usd) FILTER (
            WHERE month_start = '2026-09-01'
        ) AS cash
    FROM venture_fund.company_metrics
    WHERE month_start BETWEEN '2026-07-01' AND '2026-09-01'
    GROUP BY company_id
),

-- рахую, скільки вклали в кожну компанію

invested AS (
    SELECT company_id, SUM(amount_usd) AS total
    FROM venture_fund.investments
    WHERE invested_on <= '2026-09-30'
    GROUP BY company_id
),

-- рахую, на скільки місяців вистачить грошей

report AS (
    SELECT company_id, company_name, sector_name,
        COALESCE(reports, 0) AS reports, burn,
        CASE WHEN burn > 0 THEN cash / NULLIF(burn, 0) END AS runway,
        COALESCE(total, 0) AS invested_usd_to_date
    FROM venture_fund.companies
    JOIN venture_fund.sectors USING (sector_id)
    LEFT JOIN metrics USING (company_id)
    LEFT JOIN invested USING (company_id)
),

-- визначаю фінансовий стан кожної компанії

result AS (
    SELECT *,
        CASE
            WHEN reports < 3 THEN 'insufficient data'
            WHEN burn <= 0 THEN 'not burning'
            WHEN runway < 6 THEN 'critical'
            WHEN runway < 12 THEN 'watch'
            ELSE 'healthy'
        END AS runway_status
    FROM report
)

-- округлюю значення та сортую компанії

SELECT company_id, company_name, sector_name, reports,
    ROUND(burn, 2) AS avg_monthly_burn,
    ROUND(runway, 1) AS runway_months,
    runway_status, invested_usd_to_date
FROM result
ORDER BY array_position(
    ARRAY['critical', 'watch', 'healthy', 'not burning', 'insufficient data'],
    runway_status
), runway_months NULLS LAST, company_id;

-- перевіряю загальну суму інвестицій

SELECT SUM(amount_usd)
FROM venture_fund.investments
WHERE invested_on <= '2026-09-30';


-- відповіді на питання

-- 1. у звіті Kite Security має 6.0 місяців та статус critical
-- 149999.90 / 25000 = 5.999996, тобто до округлення це менше 6 місяців

-- 2. у Juniper Maps середні втрати дорівнюють 0, тому runway дорівнює NULL
-- інакше виникла б помилка ділення на нуль

-- 3. у Fjord Analytics лише 2 звіти, за вересень звіту немає
-- це не означає, що у компанії закінчилися гроші

-- 4. у Aster Cloud умова BETWEEN виключає звіти за червень та жовтень
-- умова invested_on <= '2026-09-30' виключає інвестицію 750000 за 10 жовтня

-- 5. у звіті сума інвестицій в Aster Cloud становить 3500000
-- якби я одразу об'єднав таблиці, кожна інвестиція повторилася б тричі
-- отримав би 3500000 * 3 = 10500000