-- File ini buat membersihkan, agregasi per order id, dan buat tabel analitik orders_cleaned

DROP TABLE IF EXISTS orders_cleaned;

-- items_agg (CTE orders_items + products + category_translation)
WITH items_agg AS (
   SELECT 
      oi.order_id,
      (ARRAY_AGG(
         COALESCE(ct.product_category_name_english,
         p.product_category_name, 'unknown')
         ORDER BY oi.price DESC, oi.order_item_id ASC
      ))[1] AS primary_category,
      COUNT(*) AS total_items,
      SUM(oi.price) AS total_price,
      SUM(oi.freight_value) AS total_freight
   FROM order_items oi
   LEFT JOIN products p ON oi.product_id = p.product_id
   LEFT JOIN category_translation ct ON p.product_category_name = ct.product_category_name
   GROUP BY oi.order_id
)
SELECT * FROM items_agg LIMIT 10;

-- payments_agg (CTE jumlahin semua cicilan jadi 1 baris per order_id)
WITH payments_agg AS (
   SELECT
      order_id,
      SUM(payment_value) AS total_payment_value,
      MAX(payment_installments) AS max_installments
   FROM order_payments
   GROUP BY order_id
)
SELECT * FROM payments_agg LIMIT 10;

-- reviews_dedup (CTE buat ngehapus duplikat pada review_id dan order_id)
WITH reviews_dedup AS (
   SELECT DISTINCT ON (review_id, order_id)
      review_id,
      order_id,
      review_score,
      review_creation_date,
      review_answer_timestamp
   FROM order_reviews
   ORDER BY
      review_id,
      order_id,
      review_answer_timestamp DESC NULLS LAST,
      review_creation_date DESC NULLS LAST
),
-- reviews_agg (CTE buat ngitung rerata review_score dan skor terbaru per order_id)
reviews_agg AS (
   SELECT 
      order_id,
      ROUND(AVG(review_score)::NUMERIC, 2) AS avg_review_score,
      (ARRAY_AGG(
         review_score
         ORDER BY review_creation_date DESC NULLS LAST,
         review_answer_timestamp DESC NULLS LAST
      ))[1] AS latest_review_score
   FROM reviews_dedup
   GROUP BY order_id
)
SELECT * FROM reviews_agg LIMIT 10;

CREATE TABLE orders_cleaned AS
WITH
   items_agg AS (
   SELECT 
      oi.order_id,
      (ARRAY_AGG(
         COALESCE(ct.product_category_name_english,
         p.product_category_name, 'unknown')
         ORDER BY oi.price DESC, oi.order_item_id ASC
      ))[1] AS primary_category,
      COUNT(*) AS total_items,
      SUM(oi.price) AS total_price,
      SUM(oi.freight_value) AS total_freight
   FROM order_items oi
   LEFT JOIN products p ON oi.product_id = p.product_id
   LEFT JOIN category_translation ct ON p.product_category_name = ct.product_category_name
   GROUP BY oi.order_id
   ),
   payments_agg AS (
   SELECT
      order_id,
      SUM(payment_value) AS total_payment_value,
      MAX(payment_installments) AS max_installments
   FROM order_payments
   GROUP BY order_id
   ),
   reviews_dedup AS (
   SELECT DISTINCT ON (review_id, order_id)
      review_id,
      order_id,
      review_score,
      review_creation_date,
      review_answer_timestamp
   FROM order_reviews
   ORDER BY
      review_id,
      order_id,
      review_answer_timestamp DESC NULLS LAST,
      review_creation_date DESC NULLS LAST
   ),
   reviews_agg AS (
   SELECT 
      order_id,
      ROUND(AVG(review_score)::NUMERIC, 2) AS avg_review_score,
      (ARRAY_AGG(
         review_score
         ORDER BY review_creation_date DESC NULLS LAST,
         review_answer_timestamp DESC NULLS LAST
      ))[1] AS latest_review_score
   FROM reviews_dedup
   GROUP BY order_id
   )
SELECT
   o.order_id,
   c.customer_unique_id,
   c.customer_city,
   c.customer_state,
   o.order_status,
   o.order_purchase_timestamp,
   o.order_delivered_customer_date,
   o.order_estimated_delivery_date,
   COALESCE(ia.primary_category, 'unknown') AS primary_category,
   ia.total_items,
   ia.total_price,
   ia.total_freight,
   pa.total_payment_value,
   pa.max_installments,
   ra.avg_review_score,
   ra.latest_review_score,
   (o.order_delivered_customer_date::DATE - o.order_purchase_timestamp::DATE) AS delivery_days,
   (o.order_delivered_customer_date::DATE - o.order_estimated_delivery_date::DATE) AS delivery_delay_days,
   CASE
      WHEN o.order_delivered_customer_date::DATE > o.order_estimated_delivery_date::DATE THEN 1
      ELSE 0
   END AS is_late
FROM orders o
INNER JOIN customers c ON o.customer_id = c.customer_id
INNER JOIN payments_agg pa ON o.order_id = pa.order_id
LEFT JOIN items_agg ia ON o.order_id = ia.order_id
LEFT JOIN reviews_agg ra ON o.order_id = ra.order_id
WHERE o.order_status = 'delivered'
   AND o.order_delivered_customer_date IS NOT NULL
   AND o.order_estimated_delivery_date IS NOT NULL
   AND pa.total_payment_value > 0;

ALTER TABLE orders_cleaned ADD PRIMARY KEY (order_id);

