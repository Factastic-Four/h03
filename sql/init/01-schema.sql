-- 01-schema.sql
-- Simplified Sakila-style payment table for the isolation-level experiments.
-- Runs automatically on the FIRST start of the container only.

USE h03;

-- InnoDB is required: it supports transactions, MVCC and row/gap locks.
-- (MyISAM would ignore isolation levels entirely.)
CREATE TABLE payment (
  payment_id   INT UNSIGNED  NOT NULL,
  customer_id  INT UNSIGNED  NOT NULL,
  staff_id     TINYINT UNSIGNED NOT NULL,
  amount       DECIMAL(5,2)  NOT NULL,
  payment_date DATETIME      NOT NULL,
  PRIMARY KEY (payment_id),
  -- Index on customer_id: phantom read cases use range queries such as
  --   WHERE customer_id BETWEEN 1 AND 3
  -- With an index, InnoDB takes next-key/gap locks on that range under
  -- REPEATABLE READ and SERIALIZABLE. Without it, InnoDB would scan (and lock)
  -- the whole table, which hides the behaviour we want to observe.
  KEY idx_customer_id (customer_id)
) ENGINE=InnoDB;
