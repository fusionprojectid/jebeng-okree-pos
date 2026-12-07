-- Jebeng Okree POS - Migration 001 (schema v1)
-- Pernyataan dipisah baris "--@@" (trigger memuat ";" di dalam BEGIN..END).
-- Aturan: semua uang = INTEGER rupiah. Waktu = TEXT ISO-8601 UTC.
-- Aplikasi WAJIB menjalankan PRAGMA foreign_keys = ON di setiap koneksi.

CREATE TABLE app_settings (
  key TEXT PRIMARY KEY,
  value TEXT NOT NULL,
  updated_at TEXT NOT NULL DEFAULT (strftime('%Y-%m-%dT%H:%M:%fZ','now'))
);
--@@
CREATE TABLE roles (
  id INTEGER PRIMARY KEY,
  name TEXT NOT NULL UNIQUE,
  created_at TEXT NOT NULL DEFAULT (strftime('%Y-%m-%dT%H:%M:%fZ','now'))
);
--@@
CREATE TABLE users (
  id INTEGER PRIMARY KEY,
  name TEXT NOT NULL,
  role_id INTEGER NOT NULL REFERENCES roles(id) ON DELETE RESTRICT,
  pin_hash TEXT NOT NULL,
  pin_salt TEXT NOT NULL,
  pin_iterations INTEGER NOT NULL DEFAULT 50000 CHECK (pin_iterations > 0),
  failed_attempts INTEGER NOT NULL DEFAULT 0 CHECK (failed_attempts >= 0),
  locked_until TEXT,
  is_active INTEGER NOT NULL DEFAULT 1 CHECK (is_active IN (0,1)),
  created_at TEXT NOT NULL DEFAULT (strftime('%Y-%m-%dT%H:%M:%fZ','now')),
  updated_at TEXT NOT NULL DEFAULT (strftime('%Y-%m-%dT%H:%M:%fZ','now'))
);
--@@
CREATE TABLE categories (
  id INTEGER PRIMARY KEY,
  name TEXT NOT NULL UNIQUE,
  sort_order INTEGER NOT NULL DEFAULT 0,
  is_active INTEGER NOT NULL DEFAULT 1 CHECK (is_active IN (0,1))
);
--@@
CREATE TABLE products (
  id INTEGER PRIMARY KEY,
  category_id INTEGER NOT NULL REFERENCES categories(id) ON DELETE RESTRICT,
  name TEXT NOT NULL,
  price INTEGER NOT NULL CHECK (price >= 0),
  photo_path TEXT,
  is_available INTEGER NOT NULL DEFAULT 1 CHECK (is_available IN (0,1)),
  is_active INTEGER NOT NULL DEFAULT 1 CHECK (is_active IN (0,1)),
  is_catering_package INTEGER NOT NULL DEFAULT 0 CHECK (is_catering_package IN (0,1)),
  created_at TEXT NOT NULL DEFAULT (strftime('%Y-%m-%dT%H:%M:%fZ','now')),
  updated_at TEXT NOT NULL DEFAULT (strftime('%Y-%m-%dT%H:%M:%fZ','now')),
  UNIQUE (category_id, name)
);
--@@
CREATE TABLE product_variants (
  id INTEGER PRIMARY KEY,
  product_id INTEGER NOT NULL REFERENCES products(id) ON DELETE RESTRICT,
  name TEXT NOT NULL,
  price INTEGER NOT NULL CHECK (price >= 0),
  is_active INTEGER NOT NULL DEFAULT 1 CHECK (is_active IN (0,1)),
  UNIQUE (product_id, name)
);
--@@
CREATE TABLE dining_tables (
  id INTEGER PRIMARY KEY,
  number TEXT NOT NULL UNIQUE,
  status TEXT NOT NULL DEFAULT 'empty' CHECK (status IN ('empty','occupied')),
  is_active INTEGER NOT NULL DEFAULT 1 CHECK (is_active IN (0,1))
);
--@@
CREATE TABLE customers (
  id INTEGER PRIMARY KEY,
  name TEXT NOT NULL,
  phone TEXT,
  address TEXT,
  created_at TEXT NOT NULL DEFAULT (strftime('%Y-%m-%dT%H:%M:%fZ','now'))
);
--@@
CREATE TABLE cash_sessions (
  id INTEGER PRIMARY KEY,
  opened_by INTEGER NOT NULL REFERENCES users(id) ON DELETE RESTRICT,
  opened_at TEXT NOT NULL DEFAULT (strftime('%Y-%m-%dT%H:%M:%fZ','now')),
  opening_cash INTEGER NOT NULL CHECK (opening_cash >= 0),
  status TEXT NOT NULL DEFAULT 'open' CHECK (status IN ('open','closed')),
  closed_by INTEGER REFERENCES users(id) ON DELETE RESTRICT,
  closed_at TEXT,
  expected_cash INTEGER,
  actual_cash INTEGER CHECK (actual_cash IS NULL OR actual_cash >= 0),
  difference INTEGER,
  note TEXT,
  CHECK (
    (status = 'open' AND closed_at IS NULL)
    OR (status = 'closed' AND closed_at IS NOT NULL AND expected_cash IS NOT NULL
        AND actual_cash IS NOT NULL AND difference = actual_cash - expected_cash)
  )
);
--@@
-- Hanya satu sesi kas aktif.
CREATE UNIQUE INDEX ux_cash_sessions_one_open ON cash_sessions(status) WHERE status = 'open';
--@@
-- Sesi tertutup terkunci kecuali owner membuka kunci (app_settings.unlock_cash_session_id = id sesi).
-- Aplikasi wajib mencatat pembukaan kunci di activity_logs.
CREATE TRIGGER trg_cash_sessions_locked BEFORE UPDATE ON cash_sessions
WHEN OLD.status = 'closed'
 AND IFNULL((SELECT value FROM app_settings WHERE key = 'unlock_cash_session_id'), '') <> CAST(OLD.id AS TEXT)
BEGIN
  SELECT RAISE(ABORT, 'cash session is closed and locked');
END;
--@@
CREATE TABLE orders (
  id INTEGER PRIMARY KEY,
  order_no TEXT NOT NULL UNIQUE,
  table_id INTEGER REFERENCES dining_tables(id) ON DELETE RESTRICT,
  cash_session_id INTEGER NOT NULL REFERENCES cash_sessions(id) ON DELETE RESTRICT,
  customer_id INTEGER REFERENCES customers(id) ON DELETE RESTRICT,
  status TEXT NOT NULL DEFAULT 'open' CHECK (status IN ('open','paid','cancelled')),
  discount_amount INTEGER NOT NULL DEFAULT 0 CHECK (discount_amount >= 0),
  tax_amount INTEGER NOT NULL DEFAULT 0 CHECK (tax_amount >= 0),
  total_amount INTEGER NOT NULL DEFAULT 0 CHECK (total_amount >= 0),
  note TEXT,
  created_by INTEGER NOT NULL REFERENCES users(id) ON DELETE RESTRICT,
  created_at TEXT NOT NULL DEFAULT (strftime('%Y-%m-%dT%H:%M:%fZ','now')),
  updated_at TEXT NOT NULL DEFAULT (strftime('%Y-%m-%dT%H:%M:%fZ','now')),
  closed_at TEXT
);
--@@
-- Satu meja hanya boleh punya satu pesanan terbuka.
CREATE UNIQUE INDEX ux_orders_one_open_per_table ON orders(table_id)
  WHERE status = 'open' AND table_id IS NOT NULL;
--@@
CREATE INDEX ix_orders_status ON orders(status);
--@@
CREATE INDEX ix_orders_created_at ON orders(created_at);
--@@
CREATE TABLE order_items (
  id INTEGER PRIMARY KEY,
  order_id INTEGER NOT NULL REFERENCES orders(id) ON DELETE RESTRICT,
  product_id INTEGER NOT NULL REFERENCES products(id) ON DELETE RESTRICT,
  variant_id INTEGER REFERENCES product_variants(id) ON DELETE RESTRICT,
  name_snapshot TEXT NOT NULL,
  unit_price INTEGER NOT NULL CHECK (unit_price >= 0),
  qty INTEGER NOT NULL CHECK (qty > 0),
  note TEXT,
  status TEXT NOT NULL DEFAULT 'active' CHECK (status IN ('active','void')),
  created_at TEXT NOT NULL DEFAULT (strftime('%Y-%m-%dT%H:%M:%fZ','now'))
);
--@@
CREATE INDEX ix_order_items_order ON order_items(order_id);
--@@
CREATE TRIGGER trg_order_items_ins_open BEFORE INSERT ON order_items
WHEN (SELECT status FROM orders WHERE id = NEW.order_id) <> 'open'
BEGIN
  SELECT RAISE(ABORT, 'order is not open');
END;
--@@
CREATE TRIGGER trg_order_items_upd_guard BEFORE UPDATE ON order_items
BEGIN
  SELECT RAISE(ABORT, 'order is not open')
    WHERE (SELECT status FROM orders WHERE id = OLD.order_id) <> 'open';
  SELECT RAISE(ABORT, 'item already allocated to a payment')
    WHERE NEW.status = 'void'
      AND (SELECT COALESCE(SUM(qty),0) FROM order_item_allocations WHERE order_item_id = OLD.id) > 0;
  SELECT RAISE(ABORT, 'quantity below allocated quantity')
    WHERE NEW.qty < (SELECT COALESCE(SUM(qty),0) FROM order_item_allocations WHERE order_item_id = OLD.id);
END;
--@@
-- transactions = satu kali tindakan bayar (bisa banyak metode lewat payments).
CREATE TABLE transactions (
  id INTEGER PRIMARY KEY,
  trx_no TEXT NOT NULL UNIQUE,
  order_id INTEGER NOT NULL REFERENCES orders(id) ON DELETE RESTRICT,
  cash_session_id INTEGER NOT NULL REFERENCES cash_sessions(id) ON DELETE RESTRICT,
  status TEXT NOT NULL DEFAULT 'pending' CHECK (status IN ('pending','completed')),
  created_by INTEGER NOT NULL REFERENCES users(id) ON DELETE RESTRICT,
  created_at TEXT NOT NULL DEFAULT (strftime('%Y-%m-%dT%H:%M:%fZ','now')),
  completed_at TEXT
);
--@@
CREATE INDEX ix_transactions_order ON transactions(order_id);
--@@
CREATE INDEX ix_transactions_session ON transactions(cash_session_id);
--@@
CREATE TRIGGER trg_transactions_ins BEFORE INSERT ON transactions
BEGIN
  SELECT RAISE(ABORT, 'cash session is not open')
    WHERE (SELECT status FROM cash_sessions WHERE id = NEW.cash_session_id) <> 'open';
  SELECT RAISE(ABORT, 'order is not open')
    WHERE (SELECT status FROM orders WHERE id = NEW.order_id) <> 'open';
  SELECT RAISE(ABORT, 'new transaction must be pending') WHERE NEW.status <> 'pending';
END;
--@@
CREATE TRIGGER trg_transactions_complete BEFORE UPDATE ON transactions
BEGIN
  SELECT RAISE(ABORT, 'completed transaction is immutable') WHERE OLD.status = 'completed';
  SELECT RAISE(ABORT, 'transaction has no payments')
    WHERE NEW.status = 'completed'
      AND (SELECT COUNT(*) FROM payments WHERE transaction_id = OLD.id) = 0;
  SELECT RAISE(ABORT, 'allocation total must equal payment total')
    WHERE NEW.status = 'completed'
      AND (SELECT COALESCE(SUM(amount),0) FROM order_item_allocations WHERE transaction_id = OLD.id)
       <> (SELECT COALESCE(SUM(amount),0) FROM payments WHERE transaction_id = OLD.id);
END;
--@@
CREATE TRIGGER trg_transactions_del BEFORE DELETE ON transactions
WHEN OLD.status = 'completed'
BEGIN
  SELECT RAISE(ABORT, 'completed transaction cannot be deleted');
END;
--@@
CREATE TABLE payments (
  id INTEGER PRIMARY KEY,
  transaction_id INTEGER NOT NULL REFERENCES transactions(id) ON DELETE CASCADE,
  method TEXT NOT NULL CHECK (method IN ('cash','transfer','qris')),
  amount INTEGER NOT NULL CHECK (amount > 0),          -- nominal yang dipakai melunasi tagihan
  cash_received INTEGER CHECK (cash_received IS NULL OR cash_received >= amount), -- uang diterima (kembalian = selisih)
  created_at TEXT NOT NULL DEFAULT (strftime('%Y-%m-%dT%H:%M:%fZ','now'))
);
--@@
CREATE INDEX ix_payments_transaction ON payments(transaction_id);
--@@
CREATE TRIGGER trg_payments_ins BEFORE INSERT ON payments
BEGIN
  SELECT RAISE(ABORT, 'transaction is not pending')
    WHERE (SELECT status FROM transactions WHERE id = NEW.transaction_id) <> 'pending';
  SELECT RAISE(ABORT, 'payment exceeds order total')
    WHERE (SELECT COALESCE(SUM(p.amount),0) FROM payments p
             JOIN transactions t ON t.id = p.transaction_id
            WHERE t.order_id = (SELECT order_id FROM transactions WHERE id = NEW.transaction_id))
          + NEW.amount
        > (SELECT total_amount FROM orders
            WHERE id = (SELECT order_id FROM transactions WHERE id = NEW.transaction_id));
END;
--@@
CREATE TRIGGER trg_payments_upd BEFORE UPDATE ON payments
BEGIN
  SELECT RAISE(ABORT, 'payments are immutable');
END;
--@@
CREATE TRIGGER trg_payments_del BEFORE DELETE ON payments
WHEN (SELECT status FROM transactions WHERE id = OLD.transaction_id) = 'completed'
BEGIN
  SELECT RAISE(ABORT, 'completed payments cannot be deleted');
END;
--@@
-- Memetakan bagian item yang dibayar oleh suatu transaksi (split bill).
CREATE TABLE order_item_allocations (
  id INTEGER PRIMARY KEY,
  order_item_id INTEGER NOT NULL REFERENCES order_items(id) ON DELETE RESTRICT,
  transaction_id INTEGER NOT NULL REFERENCES transactions(id) ON DELETE CASCADE,
  qty INTEGER NOT NULL CHECK (qty > 0),
  amount INTEGER NOT NULL CHECK (amount >= 0)           -- porsi nominal (termasuk diskon/pajak proporsional)
);
--@@
CREATE INDEX ix_alloc_item ON order_item_allocations(order_item_id);
--@@
CREATE INDEX ix_alloc_trx ON order_item_allocations(transaction_id);
--@@
CREATE TRIGGER trg_alloc_ins BEFORE INSERT ON order_item_allocations
BEGIN
  SELECT RAISE(ABORT, 'transaction is not pending')
    WHERE (SELECT status FROM transactions WHERE id = NEW.transaction_id) <> 'pending';
  SELECT RAISE(ABORT, 'item belongs to a different order')
    WHERE (SELECT order_id FROM order_items WHERE id = NEW.order_item_id)
       <> (SELECT order_id FROM transactions WHERE id = NEW.transaction_id);
  SELECT RAISE(ABORT, 'item is void')
    WHERE (SELECT status FROM order_items WHERE id = NEW.order_item_id) <> 'active';
  SELECT RAISE(ABORT, 'item quantity already allocated')
    WHERE (SELECT COALESCE(SUM(qty),0) FROM order_item_allocations WHERE order_item_id = NEW.order_item_id)
          + NEW.qty > (SELECT qty FROM order_items WHERE id = NEW.order_item_id);
END;
--@@
CREATE TRIGGER trg_alloc_upd BEFORE UPDATE ON order_item_allocations
BEGIN
  SELECT RAISE(ABORT, 'allocations are immutable');
END;
--@@
CREATE TRIGGER trg_alloc_del BEFORE DELETE ON order_item_allocations
WHEN (SELECT status FROM transactions WHERE id = OLD.transaction_id) = 'completed'
BEGIN
  SELECT RAISE(ABORT, 'completed allocations cannot be deleted');
END;
--@@
-- Pesanan hanya boleh lunas jika pembayaran selesai = total dan semua item teralokasi penuh.
CREATE TRIGGER trg_orders_guard BEFORE UPDATE ON orders
BEGIN
  SELECT RAISE(ABORT, 'paid order is immutable')
    WHERE OLD.status = 'paid'
      AND (NEW.status <> 'paid' OR NEW.total_amount <> OLD.total_amount
           OR NEW.discount_amount <> OLD.discount_amount OR NEW.tax_amount <> OLD.tax_amount);
  SELECT RAISE(ABORT, 'order has completed payments')
    WHERE NEW.status = 'cancelled'
      AND EXISTS (SELECT 1 FROM transactions WHERE order_id = OLD.id AND status = 'completed');
  SELECT RAISE(ABORT, 'order total cannot drop below amount already paid')
    WHERE OLD.status = 'open'
      AND NEW.total_amount < (SELECT COALESCE(SUM(p.amount),0) FROM payments p
                                JOIN transactions t ON t.id = p.transaction_id
                               WHERE t.order_id = OLD.id AND t.status = 'completed');
  SELECT RAISE(ABORT, 'order is not fully paid')
    WHERE NEW.status = 'paid'
      AND (NEW.total_amount <= 0
        OR (SELECT COALESCE(SUM(p.amount),0) FROM payments p
              JOIN transactions t ON t.id = p.transaction_id
             WHERE t.order_id = OLD.id AND t.status = 'completed') <> NEW.total_amount);
  SELECT RAISE(ABORT, 'items are not fully allocated')
    WHERE NEW.status = 'paid'
      AND EXISTS (SELECT 1 FROM order_items oi
                   WHERE oi.order_id = OLD.id AND oi.status = 'active'
                     AND oi.qty <> (SELECT COALESCE(SUM(a.qty),0) FROM order_item_allocations a
                                      JOIN transactions t ON t.id = a.transaction_id
                                     WHERE a.order_item_id = oi.id AND t.status = 'completed'));
END;
--@@
-- Meja tidak boleh dikosongkan selama masih ada pesanan terbuka.
CREATE TRIGGER trg_tables_empty_guard BEFORE UPDATE OF status ON dining_tables
WHEN NEW.status = 'empty'
 AND EXISTS (SELECT 1 FROM orders WHERE table_id = OLD.id AND status = 'open')
BEGIN
  SELECT RAISE(ABORT, 'table still has an open order');
END;
--@@
CREATE TABLE cash_movements (
  id INTEGER PRIMARY KEY,
  cash_session_id INTEGER NOT NULL REFERENCES cash_sessions(id) ON DELETE RESTRICT,
  direction TEXT NOT NULL CHECK (direction IN ('in','out')),
  amount INTEGER NOT NULL CHECK (amount > 0),
  reason TEXT NOT NULL,
  created_by INTEGER NOT NULL REFERENCES users(id) ON DELETE RESTRICT,
  created_at TEXT NOT NULL DEFAULT (strftime('%Y-%m-%dT%H:%M:%fZ','now'))
);
--@@
CREATE TRIGGER trg_cash_movements_open BEFORE INSERT ON cash_movements
WHEN (SELECT status FROM cash_sessions WHERE id = NEW.cash_session_id) <> 'open'
BEGIN
  SELECT RAISE(ABORT, 'cash session is not open');
END;
--@@
CREATE TABLE expense_categories (
  id INTEGER PRIMARY KEY,
  name TEXT NOT NULL UNIQUE,
  is_active INTEGER NOT NULL DEFAULT 1 CHECK (is_active IN (0,1))
);
--@@
CREATE TABLE expenses (
  id INTEGER PRIMARY KEY,
  category_id INTEGER NOT NULL REFERENCES expense_categories(id) ON DELETE RESTRICT,
  amount INTEGER NOT NULL CHECK (amount > 0),
  expense_date TEXT NOT NULL,                          -- YYYY-MM-DD (waktu lokal)
  paid_from TEXT NOT NULL DEFAULT 'cash' CHECK (paid_from IN ('cash','other')),
  cash_session_id INTEGER REFERENCES cash_sessions(id) ON DELETE RESTRICT,
  note TEXT,
  created_by INTEGER NOT NULL REFERENCES users(id) ON DELETE RESTRICT,
  created_at TEXT NOT NULL DEFAULT (strftime('%Y-%m-%dT%H:%M:%fZ','now')),
  CHECK (paid_from <> 'cash' OR cash_session_id IS NOT NULL)
);
--@@
CREATE INDEX ix_expenses_date ON expenses(expense_date);
--@@
CREATE TABLE catering_orders (
  id INTEGER PRIMARY KEY,
  order_no TEXT NOT NULL UNIQUE,
  customer_id INTEGER NOT NULL REFERENCES customers(id) ON DELETE RESTRICT,
  event_date TEXT NOT NULL,                            -- YYYY-MM-DD
  delivery_time TEXT,                                  -- HH:MM
  order_type TEXT NOT NULL DEFAULT 'nasi_kotak',
  delivery_mode TEXT NOT NULL DEFAULT 'diantar' CHECK (delivery_mode IN ('diantar','diambil')),
  status TEXT NOT NULL DEFAULT 'new'
    CHECK (status IN ('new','awaiting_dp','dp_received','preparing','ready','done','cancelled')),
  total_amount INTEGER NOT NULL DEFAULT 0 CHECK (total_amount >= 0),
  note TEXT,
  created_by INTEGER NOT NULL REFERENCES users(id) ON DELETE RESTRICT,
  created_at TEXT NOT NULL DEFAULT (strftime('%Y-%m-%dT%H:%M:%fZ','now')),
  updated_at TEXT NOT NULL DEFAULT (strftime('%Y-%m-%dT%H:%M:%fZ','now'))
);
--@@
CREATE INDEX ix_catering_event ON catering_orders(event_date, status);
--@@
CREATE TABLE catering_items (
  id INTEGER PRIMARY KEY,
  catering_order_id INTEGER NOT NULL REFERENCES catering_orders(id) ON DELETE RESTRICT,
  product_id INTEGER REFERENCES products(id) ON DELETE RESTRICT,
  name_snapshot TEXT NOT NULL,
  qty INTEGER NOT NULL CHECK (qty > 0),
  unit_price INTEGER NOT NULL CHECK (unit_price >= 0)
);
--@@
CREATE TABLE catering_payments (
  id INTEGER PRIMARY KEY,
  catering_order_id INTEGER NOT NULL REFERENCES catering_orders(id) ON DELETE RESTRICT,
  kind TEXT NOT NULL CHECK (kind IN ('dp','installment','final')),
  method TEXT NOT NULL CHECK (method IN ('cash','transfer','qris')),
  amount INTEGER NOT NULL CHECK (amount > 0),
  cash_session_id INTEGER REFERENCES cash_sessions(id) ON DELETE RESTRICT, -- wajib untuk tunai
  paid_at TEXT NOT NULL DEFAULT (strftime('%Y-%m-%dT%H:%M:%fZ','now')),
  note TEXT,
  created_by INTEGER NOT NULL REFERENCES users(id) ON DELETE RESTRICT,
  CHECK (method <> 'cash' OR cash_session_id IS NOT NULL)
);
--@@
CREATE TRIGGER trg_catering_pay_ins BEFORE INSERT ON catering_payments
BEGIN
  SELECT RAISE(ABORT, 'catering order is cancelled')
    WHERE (SELECT status FROM catering_orders WHERE id = NEW.catering_order_id) = 'cancelled';
  SELECT RAISE(ABORT, 'catering payment exceeds total')
    WHERE (SELECT COALESCE(SUM(amount),0) FROM catering_payments WHERE catering_order_id = NEW.catering_order_id)
          + NEW.amount > (SELECT total_amount FROM catering_orders WHERE id = NEW.catering_order_id);
  SELECT RAISE(ABORT, 'cash session is not open')
    WHERE NEW.cash_session_id IS NOT NULL
      AND (SELECT status FROM cash_sessions WHERE id = NEW.cash_session_id) <> 'open';
END;
--@@
CREATE TRIGGER trg_catering_pay_upd BEFORE UPDATE ON catering_payments
BEGIN SELECT RAISE(ABORT, 'catering payments are immutable'); END;
--@@
CREATE TRIGGER trg_catering_pay_del BEFORE DELETE ON catering_payments
BEGIN SELECT RAISE(ABORT, 'catering payments cannot be deleted'); END;
--@@
CREATE TABLE activity_logs (
  id INTEGER PRIMARY KEY,
  user_id INTEGER REFERENCES users(id) ON DELETE SET NULL,
  action TEXT NOT NULL,
  entity TEXT,
  entity_id INTEGER,
  detail TEXT,
  created_at TEXT NOT NULL DEFAULT (strftime('%Y-%m-%dT%H:%M:%fZ','now'))
);
--@@
CREATE INDEX ix_activity_created ON activity_logs(created_at);
--@@
CREATE TABLE backup_logs (
  id INTEGER PRIMARY KEY,
  trigger_type TEXT NOT NULL CHECK (trigger_type IN ('scheduled','delayed','manual')),
  status TEXT NOT NULL CHECK (status IN ('running','success','failed')),
  file_path TEXT,
  size_bytes INTEGER CHECK (size_bytes IS NULL OR size_bytes >= 0),
  sha256 TEXT,
  integrity_ok INTEGER CHECK (integrity_ok IS NULL OR integrity_ok IN (0,1)),
  error TEXT,
  started_at TEXT NOT NULL DEFAULT (strftime('%Y-%m-%dT%H:%M:%fZ','now')),
  finished_at TEXT
);
--@@
-- Sisa/ringkasan diturunkan lewat view agar data pembayaran tidak digandakan.
CREATE VIEW v_order_paid AS
SELECT o.id AS order_id, o.total_amount,
       COALESCE(SUM(p.amount),0) AS paid_amount,
       o.total_amount - COALESCE(SUM(p.amount),0) AS remaining_amount
FROM orders o
LEFT JOIN transactions t ON t.order_id = o.id AND t.status = 'completed'
LEFT JOIN payments p ON p.transaction_id = t.id
GROUP BY o.id;
--@@
CREATE VIEW v_catering_balance AS
SELECT c.id AS catering_order_id, c.total_amount,
       COALESCE((SELECT SUM(amount) FROM catering_payments WHERE catering_order_id = c.id),0) AS paid_amount,
       c.total_amount - COALESCE((SELECT SUM(amount) FROM catering_payments WHERE catering_order_id = c.id),0) AS remaining_amount
FROM catering_orders c;
--@@
-- Kas seharusnya = modal awal + kas masuk - kas keluar (tunai saja).
CREATE VIEW v_cash_session_expected AS
SELECT cs.id AS cash_session_id,
  cs.opening_cash
  + COALESCE((SELECT SUM(p.amount) FROM payments p JOIN transactions t ON t.id = p.transaction_id
               WHERE t.cash_session_id = cs.id AND t.status = 'completed' AND p.method = 'cash'),0)
  + COALESCE((SELECT SUM(amount) FROM catering_payments WHERE cash_session_id = cs.id AND method = 'cash'),0)
  + COALESCE((SELECT SUM(amount) FROM cash_movements WHERE cash_session_id = cs.id AND direction = 'in'),0)
  - COALESCE((SELECT SUM(amount) FROM cash_movements WHERE cash_session_id = cs.id AND direction = 'out'),0)
  - COALESCE((SELECT SUM(amount) FROM expenses WHERE cash_session_id = cs.id AND paid_from = 'cash'),0)
  AS expected_cash
FROM cash_sessions cs;
--@@
INSERT INTO roles (id, name) VALUES (1, 'owner');
--@@
INSERT INTO app_settings (key, value) VALUES
  ('business_name', 'Warung Jebeng Okree'),
  ('tax_enabled', '0'),
  ('tax_percent', '0'),
  ('backup_time', '23:59'),
  ('backup_retention', '30');
--@@
INSERT INTO expense_categories (name) VALUES
  ('Bahan baku'), ('Gas dan listrik'), ('Gaji'), ('Operasional'), ('Lain-lain');
--@@
PRAGMA user_version = 1;
