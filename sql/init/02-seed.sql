-- 02-seed.sql
-- Fixed starting data. Runs after 01-schema.sql on the FIRST start only.
-- sql/reset.sql re-inserts these exact rows, so keep the two files identical.

USE h03;

-- Design choices:
--  * payment_id is fixed (1-10) so every case refers to the same rows.
--  * customer_id repeats (customer 1 x3, customer 2 x2, customer 3 x2) so
--    queries like "WHERE customer_id = 1" return several rows. That makes a
--    phantom (a new row appearing in the range) easy to see.
--  * Every amount is distinct, so after an UPDATE you can tell which row changed.
--  * Gaps in customer_id (no 7+) leave room to INSERT new customers in range tests.
INSERT INTO payment (payment_id, customer_id, staff_id, amount, payment_date) VALUES
  ( 1, 1, 1, 100.00, '2026-01-05 10:15:00'),
  ( 2, 1, 2, 250.00, '2026-02-12 14:30:00'),
  ( 3, 1, 1, 400.00, '2026-03-20 09:45:00'),
  ( 4, 2, 2, 150.00, '2026-02-02 11:00:00'),
  ( 5, 2, 1, 300.00, '2026-04-18 16:20:00'),
  ( 6, 3, 1,  75.00, '2026-03-08 13:10:00'),
  ( 7, 3, 2, 500.00, '2026-05-25 17:05:00'),
  ( 8, 4, 2, 200.00, '2026-06-14 12:40:00'),
  ( 9, 5, 1, 350.00, '2026-07-03 15:55:00'),
  (10, 6, 2,  50.00, '2026-08-21 08:30:00');
