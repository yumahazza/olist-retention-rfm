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

-- 