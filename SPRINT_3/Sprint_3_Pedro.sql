-- Nivel 1
-- Ejercicio 1

CREATE SCHEMA IF NOT EXISTS
`sprint3-analytics-pedro.sprint3_silver`
OPTIONS(location="EU");

-- Ejercicio 2 

CREATE EXTERNAL TABLE sprint3-analytics-pedro.sprint3_bronze.transactions_raw
OPTIONS (
  format = 'CSV',
  uris = ['gs://bootcamp-data-analytics-public/ERP/transactions.csv'],
  field_delimiter = ';'
);

CREATE EXTERNAL TABLE sprint3-analytics-pedro.sprint3_bronze.companies_raw
(
  id STRING,
  company_name STRING,
  phone STRING,
  email STRING,
  country STRING,
  website STRING
)
OPTIONS (
  format = 'CSV',
  uris = ['gs://bootcamp-data-analytics-public/ERP/companies.csv'],
  skip_leading_rows = 1
);

CREATE EXTERNAL TABLE sprint3-analytics-pedro.sprint3_bronze.american_users_raw
OPTIONS (
  format = 'CSV',
  uris = ['gs://bootcamp-data-analytics-public/CRM/american_users.csv']
);

CREATE EXTERNAL TABLE sprint3-analytics-pedro.sprint3_bronze.european_users_raw
OPTIONS (
  format = 'CSV',
  uris = ['gs://bootcamp-data-analytics-public/CRM/european_users.csv']
);

-- Ejercicio 4

CREATE OR REPLACE TABLE `sprint3-analytics-pedro`.sprint3_bronze.transactions_raw_native
AS
SELECT id FROM `sprint3-analytics-pedro`.sprint3_bronze.transactions_raw;

-- para comparar entre una tabla nativa y una externa
SELECT * FROM `sprint3-analytics-pedro`.sprint3_bronze.transactions_raw;

SELECT * FROM `sprint3-analytics-pedro`.sprint3_bronze.transactions_raw_native;

-- Ejercicio 5

SELECT
    DATE(timestamp) AS fecha,
    ROUND(SUM(amount), 2) AS ingresos_totales
FROM
    sprint3-analytics-pedro.sprint3_bronze.transactions_raw_native
WHERE EXTRACT(YEAR FROM timestamp) = 2021
AND declined = 0
GROUP BY fecha 
ORDER BY ingresos_totales DESC
LIMIT 5;

-- Ejercicio 6

SELECT c.company_name, c.country,DATE(t.timestamp) AS fecha
FROM sprint3-analytics-pedro.sprint3_bronze.transactions_raw_native AS t
JOIN sprint3-analytics-pedro.sprint3_bronze.companies_raw AS c
ON t.business_id = c.id
WHERE t.amount BETWEEN 100 AND 200
AND DATE(t.timestamp) IN ('2015-04-29','2018-07-20','2024-03-13')
AND declined = 0
ORDER BY fecha ASC;

-- NIvel 2 
-- Ejercicio 1

CREATE OR REPLACE TABLE
sprint3-analytics-pedro.sprint3_silver.products_clean
AS
SELECT
    id AS product_id,
    product_name AS name,
    CAST(REPLACE(warehouse_id, 'WH-', '') AS INT64) AS warehouse_id,
    CAST(price AS FLOAT64) AS price,
    * EXCEPT (id, product_name, warehouse_id, price)
FROM
    sprint3-analytics-pedro.sprint3_bronze.products_raw;

-- Ejercicio 2
    
CREATE OR REPLACE TABLE
sprint3-analytics-pedro.sprint3_silver.transactions_clean
AS
SELECT id AS transaction_id,
IFNULL(SAFE_CAST(amount AS FLOAT64), 0) AS amount,
SAFE_CAST(lat AS FLOAT64) AS lat,
SAFE_CAST(longitude AS FLOAT64) AS longitude,
IF(product_ids IS NULL OR TRIM(product_ids) = '',
  ARRAY<INT64>[],
  ARRAY(SELECT SAFE_CAST(TRIM(item) AS INT64)
        FROM UNNEST(SPLIT(product_ids, ',')) AS item)) AS product_ids,
* EXCEPT (id,amount,lat,longitude,product_ids);

-- Ejercicio 3 

CREATE OR REPLACE TABLE
sprint3-analytics-pedro.sprint3_silver.users_combined
AS

SELECT
    id AS user_id,
    * EXCEPT (id),
    'America' AS origin
FROM
sprint3-analytics-pedro.sprint3_bronze.american_users_raw

UNION ALL

SELECT
    id AS user_id,
    * EXCEPT (id),
    'Europe' AS origin
FROM
sprint3-analytics-pedro.sprint3_bronze.european_users_raw;

-- Ejercicio 4

CREATE OR REPLACE TABLE
sprint3-analytics-pedro.sprint3_silver.companies_clean
AS
SELECT
    id AS company_id,
    * EXCEPT (id)
FROM
sprint3-analytics-pedro.sprint3_bronze.companies_raw;

CREATE OR REPLACE TABLE
sprint3-analytics-pedro.sprint3_silver.credit_cards_clean
AS
SELECT
    id AS card_id,
    * EXCEPT (id)
FROM
sprint3-analytics-pedro.sprint3_bronze.credit_cards_raw;

-- Nivel 3
-- Ejercicio 1

CREATE OR REPLACE VIEW
sprint3-analytics-pedro.sprint3_gold.v_marketing_kpis
AS
SELECT c.company_name,c.phone,c.country,ROUND(AVG(t.amount), 2) AS media_compras,
    CASE
        WHEN AVG(t.amount) > 260 THEN 'Premium'
        ELSE 'Standard'
    END AS client_tier
FROM
    sprint3-analytics-pedro.sprint3_silver.companies_clean AS c
JOIN
    sprint3-analytics-pedro.sprint3_silver.transactions_clean AS t
ON
    c.company_id = t.business_id
GROUP BY c.company_id,c.company_name,c.phone,c.country;

SELECT *
FROM sprint3-analytics-pedro.sprint3_gold.v_marketing_kpis
ORDER BY
    CASE WHEN client_tier = 'Premium' THEN 1 ELSE 2 END;
    
-- Ejercicio 2
CREATE OR REPLACE TABLE
sprint3-analytics-pedro.sprint3_gold.product_sales_ranking
AS

SELECT p.product_id, p.name,p.price,p.colour,COUNT(s.product_id) AS total_sold
FROM sprint3-analytics-pedro.sprint3_silver.products_clean p
LEFT JOIN (
    SELECT product_id
    FROM sprint3-analytics-pedro.sprint3_silver.transactions_clean t,
    UNNEST(t.product_ids) AS product_id
    WHERE t.declined = 0
) s

ON p.product_id = s.product_id

GROUP BY 1, 2, 3, 4;

SELECT *
FROM sprint3-analytics-pedro.sprint3_gold.product_sales_ranking
ORDER BY total_sold DESC;