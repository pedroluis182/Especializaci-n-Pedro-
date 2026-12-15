-- Nivel 1
-- Ejercicio 1

SELECT t.*, c.company_name, c.country
FROM sprint3-analytics-pedro.sprint3_bronze.transactions_raw_native AS t
JOIN sprint3-analytics-pedro.sprint3_bronze.companies_raw AS c
ON t.business_id = c.id
WHERE DATE(t.timestamp) = '2022-03-12' AND c.country = 'Germany';

-- Ejercicio 2

CREATE OR REPLACE TABLE sprint3-analytics-pedro.sprint3_silver.transactions_recent
AS
SELECT * EXCEPT(timestamp),
TIMESTAMP_SUB(CURRENT_TIMESTAMP(), INTERVAL CAST(RAND() * 50 AS INT64) DAY) AS timestamp
FROM sprint3-analytics-pedro.sprint3_silver.transactions_clean;

CREATE OR REPLACE TABLE sprint3-analytics-pedro.sprint3_gold.fact_transactions_optimized
PARTITION BY DATE(timestamp)
CLUSTER BY business_id
AS
SELECT *
FROM sprint3-analytics-pedro.sprint3_silver.transactions_recent;

-- Ejercicio 3

SELECT *
FROM sprint3-analytics-pedro.sprint3_silver.transactions_recent
WHERE timestamp >= TIMESTAMP_SUB(CURRENT_TIMESTAMP(), INTERVAL 30 DAY);

SELECT *
FROM sprint3-analytics-pedro.sprint3_gold.fact_transactions_optimized
WHERE timestamp >= TIMESTAMP_SUB(CURRENT_TIMESTAMP(), INTERVAL 30 DAY);

-- Ejercicio 4

CREATE OR REPLACE MATERIALIZED VIEW sprint3-analytics-pedro.sprint3_gold.mv_daily_sales
AS
SELECT DATE(timestamp) AS sale_date, SUM(amount) AS total_sales
FROM sprint3-analytics-pedro.sprint3_silver.transactions_clean
WHERE declined = 0
GROUP BY sale_date;

SELECT sale_date, ROUND(total_sales, 2) AS total_sales
FROM sprint3-analytics-pedro.sprint3_gold.mv_daily_sales
ORDER BY sale_date DESC;

-- Nivel 2 
-- Ejercicio 1

WITH VIP_Stats AS (
    SELECT user_id, COUNT(*) AS num_compres, AVG(amount) AS tiquet_mig,
    MAX(amount) AS max_compra, SUM(amount) AS total_gastat
    FROM sprint3-analytics-pedro.sprint3_silver.transactions_clean
    WHERE declined = 0
    GROUP BY user_id
    HAVING SUM(amount) > 500
)
SELECT u.user_id, CONCAT(u.name, ' ', u.surname) AS nom_complet, u.email,
v.num_compres, ROUND(v.tiquet_mig, 2) AS tiquet_mig,
v.max_compra, ROUND(v.total_gastat, 2) AS total_gastat
FROM VIP_Stats AS v
JOIN sprint3-analytics-pedro.sprint3_silver.users_combined AS u
ON v.user_id = u.user_id
ORDER BY total_gastat DESC;

-- Ejercicio 2

WITH Tendencias AS (
    SELECT sale_date, ROUND(total_sales, 2) AS Vendes_Avui,
    LAG(total_sales) OVER (ORDER BY sale_date) AS Vendes_Ahir
    FROM sprint3-analytics-pedro.sprint3_gold.mv_daily_sales
)
SELECT sale_date AS Data, Vendes_Avui, ROUND(Vendes_Ahir, 2) AS Vendes_Ahir,
ROUND(SAFE_DIVIDE(Vendes_Avui - Vendes_Ahir, Vendes_Ahir) * 100, 2) AS Diff_Percentual
FROM Tendencias
ORDER BY Data;

-- Ejercicio 3

SELECT sale_date AS Data, ROUND(total_sales, 2) AS Vendes_del_Dia,
ROUND(SUM(total_sales) OVER (PARTITION BY EXTRACT(YEAR FROM sale_date)
ORDER BY sale_date ROWS BETWEEN UNBOUNDED PRECEDING AND CURRENT ROW), 2) AS Vendes_Acumulades_YTD
FROM sprint3-analytics-pedro.sprint3_gold.mv_daily_sales
ORDER BY Data;

-- Ejercicio 4

WITH Primeras_3_Compras AS (
    SELECT user_id, timestamp, amount,
    ROW_NUMBER() OVER (PARTITION BY user_id ORDER BY timestamp) AS numero_compra
    FROM sprint3-analytics-pedro.sprint3_silver.transactions_clean
    QUALIFY numero_compra <= 3
),
Media_3_Compras AS (
    SELECT user_id, AVG(amount) AS media_tres_compras
    FROM Primeras_3_Compras
    GROUP BY user_id
    HAVING COUNT(*) = 3
)
SELECT u.user_id, CONCAT(u.name, ' ', u.surname) AS nom_complet, u.email,
MAX(IF(p.numero_compra = 3, p.timestamp, NULL)) AS fecha_tercera_compra,
MAX(IF(p.numero_compra = 3, p.amount, NULL)) AS importe_tercera_compra,
ROUND(m.media_tres_compras, 2) AS media_tres_compras
FROM Primeras_3_Compras AS p
JOIN Media_3_Compras AS m ON p.user_id = m.user_id
JOIN sprint3-analytics-pedro.sprint3_silver.users_combined AS u ON p.user_id = u.user_id
GROUP BY u.user_id, u.name, u.surname, u.email, m.media_tres_compras
ORDER BY fecha_tercera_compra;


-- Nivel 3
-- Ejercicio 1

CREATE OR REPLACE TABLE
sprint3-analytics-pedro.sprint3_gold.dim_transactions_flat
AS
SELECT t.transaction_id,t.timestamp,t.amount AS total_ticket,product_id,
p.name AS product_name,p.price AS product_price
FROM sprint3-analytics-pedro.sprint3_silver.transactions_clean AS t
CROSS JOIN UNNEST(t.product_ids) AS product_id
JOIN sprint3-analytics-pedro.sprint3_silver.products_clean AS p
ON product_id = p.product_id
WHERE t.declined = 0;

SELECT * FROM `sprint3-analytics-pedro.sprint3_gold.dim_transactions_flat`;

-- Ejercicio 2

SELECT product_id,product_name,
COUNT(*) AS unidades_vendidas
FROM sprint3-analytics-pedro.sprint3_gold.dim_transactions_flat
GROUP BY product_id, product_name
ORDER BY unidades_vendidas DESC
LIMIT 5;

-- Ejercicio 3

CREATE OR REPLACE FUNCTION
sprint3_gold.calculate_tax(amount FLOAT64)
RETURNS FLOAT64
AS (amount * 1.21);

CREATE OR REPLACE TABLE
sprint3_gold.dim_transactions_flat
AS
SELECT t.transaction_id,t.timestamp,t.amount AS total_ticket,
product_id,p.name AS product_name,p.price AS product_unit_price,
sprint3_gold.calculate_tax(p.price) AS product_price_tax_inc
FROM sprint3_silver.transactions_clean AS t
CROSS JOIN UNNEST(t.product_ids) AS product_id
JOIN sprint3_silver.products_clean AS p
ON product_id = p.product_id
WHERE t.declined = 0;