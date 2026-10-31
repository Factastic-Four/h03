-- reset.sql
-- Restores the database to the agreed starting state between runs.
--
-- Run with:
--   Mac/Fedora/Git Bash:  docker exec -i h03-mysql mysql -uroot -proot < sql/reset.sql
--   Windows PowerShell:   Get-Content sql/reset.sql | docker exec -i h03-mysql mysql -uroot -proot

USE h03;

-- TRUNCATE empties the table fast. No other table references payment,
-- so no foreign-key handling is needed.
-- Note: TRUNCATE is DDL and commits implicitly, so never run this mid-transaction.
TRUNCATE TABLE payment;

-- Same rows as sql/init/02-seed.sql, so every case starts from identical data.
-- If you change one file, change the other.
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
