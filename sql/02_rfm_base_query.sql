-- File buat ngerangkum orders_cleaned jadi 1 baris per customer_unique_id

DROP TABLE IF EXISTS rfm_base;

CREATE TABLE rfm_base AS
WITH
   -- snapshot: nentuin tanggal patokan (tanggal beli terakhir + 1 hari)
   snapshot AS (
      SELECT
         (MAX(order_purchase_timestamp)::DATE + 1) AS snapshot_date
      FROM orders_cleaned
   ),
   -- first_order: ngambil baris pesanan pertama tiap customer_unique_id
   first_order AS (
      SELECT
         customer_unique_id,
         customer_state,
         primary_category AS first_order_category,
         is_late AS first_order_is_late,
         avg_review_score AS first_order_review_score,
         delivery_delay_days AS first_order_delay_days
      FROM (
         SELECT
            customer_unique_id,
            customer_state,
            primary_category,
            is_late,
            avg_review_score,
            delivery_delay_days,
            ROW_NUMBER() OVER (
               PARTITION BY customer_unique_id
               ORDER BY order_purchase_timestamp ASC, order_id ASC
            ) AS order_seq
         FROM orders_cleaned
      ) t
      WHERE order_seq = 1
   ),
   -- rfm_agg: ngitung R, F, M + cohort per customer_unique_id
   rfm_agg AS (
      SELECT
         oc.customer_unique_id,
         MIN(oc.order_purchase_timestamp)::DATE AS first_purchase_date,
         DATE_TRUNC('month', MIN(oc.order_purchase_timestamp))::DATE AS cohort_month,
         MAX(oc.order_purchase_timestamp)::DATE AS last_purchase_date,
         (MAX(s.snapshot_date) - MAX(oc.order_purchase_timestamp)::DATE) AS recency_days,
         COUNT(DISTINCT oc.order_id) AS frequency,
         ROUND(SUM(oc.total_payment_value)::NUMERIC, 2) AS monetary,
         CASE
            WHEN COUNT(DISTINCT oc.order_id) > 1 THEN  1
            ELSE 0
         END AS is_repeat_customer
         FROM orders_cleaned oc
         CROSS JOIN snapshot s
         GROUP BY oc.customer_unique_id
   )
SELECT
   r.customer_unique_id,
   f.customer_state,
   r.first_purchase_date,
   r.cohort_month,
   r.last_purchase_date,
   r.recency_days,
   r.frequency,
   r.monetary,
   r.is_repeat_customer,
   f.first_order_category,
   f.first_order_is_late,
   f.first_order_review_score,
   f.first_order_delay_days
FROM rfm_agg r
INNER JOIN first_order f
   ON r.customer_unique_id = f.customer_unique_id;

ALTER TABLE rfm_base ADD PRIMARY KEY (customer_unique_id);

SELECT
    (SELECT COUNT(*) FROM orders_cleaned) AS orders_rows,
    (SELECT COUNT(DISTINCT order_id) FROM orders_cleaned) AS orders_unique,
    (SELECT COUNT(*) FROM rfm_base) AS rfm_rows,
    (SELECT COUNT(DISTINCT customer_unique_id) FROM rfm_base) AS rfm_unique,
    (SELECT ROUND(SUM(total_payment_value)::NUMERIC, 2) FROM orders_cleaned) AS orders_revenue,
    (SELECT ROUND(SUM(monetary)::NUMERIC, 2) FROM rfm_base) AS rfm_revenue;