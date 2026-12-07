"""Uji skema SQLite v1 dengan SQLite nyata. Jalankan: python3 -I test_sql/test_schema_v1.py"""
import os, re, sqlite3, unittest

SQL = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "assets", "migrations", "001_initial.sql")


def load():
    text = open(SQL, encoding="utf-8").read()
    stmts = [s.strip() for s in re.split(r"^--@@\s*$", text, flags=re.M) if s.strip()]
    db = sqlite3.connect(":memory:", isolation_level=None)
    db.execute("PRAGMA foreign_keys = ON")
    for s in stmts:
        db.execute(s)
    return db


class Base(unittest.TestCase):
    def setUp(self):
        self.db = load()
        d = self.db
        d.execute("INSERT INTO users(id,name,role_id,pin_hash,pin_salt) VALUES (1,'Owner',1,'h','s')")
        d.execute("INSERT INTO categories(id,name) VALUES (1,'Makanan')")
        d.execute("INSERT INTO products(id,category_id,name,price) VALUES (1,1,'Nasi Ayam',25000),(2,1,'Es Teh',5000)")
        d.execute("INSERT INTO dining_tables(id,number) VALUES (1,'1'),(2,'2')")
        d.execute("INSERT INTO cash_sessions(id,opened_by,opening_cash) VALUES (1,1,300000)")

    def ex(self, sql, *a):
        return self.db.execute(sql, a)

    def fails(self, sql, *a):
        with self.assertRaises(sqlite3.IntegrityError):
            self.db.execute(sql, a)

    def order(self, oid=1, table=1, items=((1, 2, 25000), (2, 3, 5000))):
        """Buat pesanan terbuka. Total = jumlah item (tanpa diskon/pajak)."""
        total = sum(q * p for _, q, p in items)
        self.ex("INSERT INTO orders(id,order_no,table_id,cash_session_id,created_by,total_amount) VALUES (?,?,?,1,1,?)",
                oid, f"O{oid}", table, total)
        ids = []
        for pid, q, p in items:
            c = self.ex("INSERT INTO order_items(order_id,product_id,name_snapshot,unit_price,qty) VALUES (?,?,?,?,?)",
                        oid, pid, f"P{pid}", p, q)
            ids.append(c.lastrowid)
        return ids

    def trx(self, tid, oid=1, sess=1):
        self.ex("INSERT INTO transactions(id,trx_no,order_id,cash_session_id,created_by) VALUES (?,?,?,?,1)",
                tid, f"T{tid}", oid, sess)

    def pay(self, tid, method, amount, received=None):
        self.ex("INSERT INTO payments(transaction_id,method,amount,cash_received) VALUES (?,?,?,?)",
                tid, method, amount, received)

    def alloc(self, item, tid, qty, amount):
        self.ex("INSERT INTO order_item_allocations(order_item_id,transaction_id,qty,amount) VALUES (?,?,?,?)",
                item, tid, qty, amount)

    def complete(self, tid):
        self.ex("UPDATE transactions SET status='completed' WHERE id=?", tid)


class TestSchema(Base):
    def test_integrity_and_version(self):
        self.assertEqual(self.ex("PRAGMA integrity_check").fetchone()[0], "ok")
        self.assertEqual(self.ex("PRAGMA foreign_key_check").fetchall(), [])
        self.assertEqual(self.ex("PRAGMA user_version").fetchone()[0], 1)

    def test_seed_defaults(self):
        self.assertEqual(self.ex("SELECT value FROM app_settings WHERE key='tax_enabled'").fetchone()[0], "0")
        self.assertEqual(self.ex("SELECT name FROM roles").fetchone()[0], "owner")

    def test_money_checks(self):
        self.fails("INSERT INTO products(category_id,name,price) VALUES (1,'X',-1)")
        self.fails("INSERT INTO cash_sessions(opened_by,opening_cash,status) VALUES (1,-5,'closed')")
        ids = self.order()
        self.fails("INSERT INTO order_items(order_id,product_id,name_snapshot,unit_price,qty) VALUES (1,1,'x',1,0)")
        self.trx(1)
        self.fails("INSERT INTO payments(transaction_id,method,amount) VALUES (1,'cash',0)")
        self.fails("INSERT INTO payments(transaction_id,method,amount) VALUES (1,'bitcoin',100)")


class TestCashSession(Base):
    def test_only_one_open_session(self):
        self.fails("INSERT INTO cash_sessions(opened_by,opening_cash) VALUES (1,0)")

    def close(self, actual=310000, expected=300000):
        self.ex("UPDATE cash_sessions SET status='closed',closed_by=1,closed_at='2026-12-06T10:00:00Z',"
                "expected_cash=?,actual_cash=?,difference=? WHERE id=1", expected, actual, actual - expected)

    def test_close_requires_correct_difference(self):
        self.fails("UPDATE cash_sessions SET status='closed',closed_at='x',expected_cash=100,actual_cash=90,difference=0 WHERE id=1")
        self.close()
        self.assertEqual(self.ex("SELECT difference FROM cash_sessions WHERE id=1").fetchone()[0], 10000)

    def test_closed_session_locked_until_owner_unlocks(self):
        self.close()
        self.fails("UPDATE cash_sessions SET note='edit' WHERE id=1")
        self.ex("INSERT INTO app_settings(key,value) VALUES ('unlock_cash_session_id','1')")
        self.ex("UPDATE cash_sessions SET note='koreksi owner' WHERE id=1")
        self.assertEqual(self.ex("SELECT note FROM cash_sessions WHERE id=1").fetchone()[0], "koreksi owner")

    def test_no_transactions_in_closed_session(self):
        self.order()
        self.close()
        self.ex("INSERT INTO cash_sessions(id,opened_by,opening_cash) VALUES (2,1,0)")
        self.fails("INSERT INTO transactions(trx_no,order_id,cash_session_id,created_by) VALUES ('Tx',1,1,1)")

    def test_expected_cash_view(self):
        self.order(items=((1, 2, 25000),))
        self.trx(1)
        self.pay(1, "cash", 30000, 50000)
        self.pay(1, "qris", 20000)
        ids = [r[0] for r in self.ex("SELECT id FROM order_items")]
        self.alloc(ids[0], 1, 2, 50000)
        self.complete(1)
        self.ex("INSERT INTO cash_movements(cash_session_id,direction,amount,reason,created_by) VALUES (1,'in',10000,'tambah kembalian',1)")
        self.ex("INSERT INTO cash_movements(cash_session_id,direction,amount,reason,created_by) VALUES (1,'out',5000,'beli es batu',1)")
        self.ex("INSERT INTO expenses(category_id,amount,expense_date,paid_from,cash_session_id,created_by) VALUES (1,20000,'2026-12-06','cash',1,1)")
        self.ex("INSERT INTO expenses(category_id,amount,expense_date,paid_from,created_by) VALUES (1,99999,'2026-12-06','other',1)")
        # 300000 + 30000(tunai saja, QRIS tidak) + 10000 - 5000 - 20000
        self.assertEqual(self.ex("SELECT expected_cash FROM v_cash_session_expected WHERE cash_session_id=1").fetchone()[0], 315000)

    def test_cash_expense_requires_session(self):
        self.fails("INSERT INTO expenses(category_id,amount,expense_date,paid_from,created_by) VALUES (1,1000,'2026-12-06','cash',1)")


class TestOrdersAndTables(Base):
    def test_one_open_order_per_table(self):
        self.order(1, table=1)
        self.fails("INSERT INTO orders(order_no,table_id,cash_session_id,created_by) VALUES ('O9',1,1,1)")
        self.ex("INSERT INTO orders(order_no,table_id,cash_session_id,created_by) VALUES ('O9',2,1,1)")  # meja lain boleh

    def test_cannot_pay_without_payment(self):
        self.order()
        self.fails("UPDATE orders SET status='paid' WHERE id=1")

    def test_table_cannot_be_emptied_with_open_order(self):
        self.ex("UPDATE dining_tables SET status='occupied' WHERE id=1")
        self.order()
        self.fails("UPDATE dining_tables SET status='empty' WHERE id=1")

    def test_full_payment_flow_then_table_empty(self):
        ids = self.order()
        self.ex("UPDATE dining_tables SET status='occupied' WHERE id=1")
        self.trx(1)
        self.pay(1, "cash", 65000, 100000)
        self.alloc(ids[0], 1, 2, 50000)
        self.alloc(ids[1], 1, 3, 15000)
        self.complete(1)
        self.ex("UPDATE orders SET status='paid', closed_at='2026-12-06T05:00:00Z' WHERE id=1")
        self.ex("UPDATE dining_tables SET status='empty' WHERE id=1")
        self.assertEqual(self.ex("SELECT remaining_amount FROM v_order_paid WHERE order_id=1").fetchone()[0], 0)
        # meja bisa dipakai pesanan baru
        self.order(2, table=1)

    def test_partial_payment_keeps_order_open(self):
        ids = self.order()
        self.trx(1)
        self.pay(1, "transfer", 50000)
        self.alloc(ids[0], 1, 2, 50000)
        self.complete(1)
        self.fails("UPDATE orders SET status='paid' WHERE id=1")  # item es teh belum dibayar
        self.assertEqual(self.ex("SELECT remaining_amount FROM v_order_paid WHERE order_id=1").fetchone()[0], 15000)

    def test_paid_order_and_items_immutable(self):
        ids = self.order(items=((1, 1, 25000),))
        self.trx(1); self.pay(1, "cash", 25000); self.alloc(ids[0], 1, 1, 25000); self.complete(1)
        self.ex("UPDATE orders SET status='paid' WHERE id=1")
        self.fails("UPDATE orders SET total_amount=1 WHERE id=1")
        self.fails("UPDATE orders SET status='open' WHERE id=1")
        self.fails("INSERT INTO order_items(order_id,product_id,name_snapshot,unit_price,qty) VALUES (1,2,'x',5000,1)")

    def test_cannot_cancel_order_with_completed_payment(self):
        ids = self.order(items=((1, 1, 25000),))
        self.trx(1); self.pay(1, "cash", 10000); self.alloc(ids[0], 1, 1, 10000); self.complete(1)
        self.fails("UPDATE orders SET status='cancelled' WHERE id=1")


class TestSplitBill(Base):
    def test_item_cannot_be_paid_twice(self):
        ids = self.order(items=((1, 2, 25000),))
        self.trx(1); self.trx(2)
        self.alloc(ids[0], 1, 1, 25000)
        self.alloc(ids[0], 2, 1, 25000)
        self.fails("INSERT INTO order_item_allocations(order_item_id,transaction_id,qty,amount) VALUES (?,2,1,25000)", ids[0])

    def test_split_between_two_customers_with_mixed_methods(self):
        ids = self.order(items=((1, 2, 25000), (2, 2, 5000)))
        self.trx(1); self.pay(1, "cash", 30000, 30000); self.alloc(ids[0], 1, 1, 25000); self.alloc(ids[1], 1, 1, 5000); self.complete(1)
        self.trx(2); self.pay(2, "qris", 15000); self.pay(2, "cash", 15000, 20000)
        self.alloc(ids[0], 2, 1, 25000); self.alloc(ids[1], 2, 1, 5000)
        self.complete(2)
        self.ex("UPDATE orders SET status='paid' WHERE id=1")
        self.assertEqual(self.ex("SELECT paid_amount FROM v_order_paid WHERE order_id=1").fetchone()[0], 60000)

    def test_allocation_must_match_payment_total(self):
        ids = self.order(items=((1, 1, 25000),))
        self.trx(1); self.pay(1, "cash", 20000); self.alloc(ids[0], 1, 1, 25000)
        self.fails("UPDATE transactions SET status='completed' WHERE id=1")

    def test_transaction_without_payment_cannot_complete(self):
        ids = self.order(items=((1, 1, 25000),))
        self.trx(1); self.alloc(ids[0], 1, 1, 0)
        self.fails("UPDATE transactions SET status='completed' WHERE id=1")

    def test_overpayment_blocked(self):
        ids = self.order(items=((1, 1, 25000),))
        self.trx(1); self.pay(1, "cash", 25000)
        self.fails("INSERT INTO payments(transaction_id,method,amount) VALUES (1,'cash',1)")

    def test_overpayment_across_transactions_blocked(self):
        self.order(items=((1, 1, 25000),))
        self.trx(1); self.pay(1, "cash", 20000)
        self.trx(2)
        self.fails("INSERT INTO payments(transaction_id,method,amount) VALUES (2,'qris',6000)")

    def test_cash_received_must_cover_amount(self):
        self.order(items=((1, 1, 25000),))
        self.trx(1)
        self.fails("INSERT INTO payments(transaction_id,method,amount,cash_received) VALUES (1,'cash',25000,20000)")

    def test_allocation_wrong_order_blocked(self):
        ids1 = self.order(1, 1, ((1, 1, 25000),))
        self.order(2, 2, ((2, 1, 5000),))
        self.trx(2, oid=2)
        self.fails("INSERT INTO order_item_allocations(order_item_id,transaction_id,qty,amount) VALUES (?,2,1,25000)", ids1[0])

    def test_completed_records_immutable(self):
        ids = self.order(items=((1, 1, 25000),))
        self.trx(1); self.pay(1, "cash", 25000); self.alloc(ids[0], 1, 1, 25000); self.complete(1)
        self.fails("UPDATE payments SET amount=1")
        self.fails("DELETE FROM payments")
        self.fails("DELETE FROM order_item_allocations")
        self.fails("DELETE FROM transactions")
        self.fails("UPDATE transactions SET status='pending' WHERE id=1")

    def test_abandoned_pending_transaction_can_be_deleted_and_frees_item(self):
        ids = self.order(items=((1, 1, 25000),))
        self.trx(1); self.pay(1, "cash", 25000); self.alloc(ids[0], 1, 1, 25000)
        self.ex("DELETE FROM transactions WHERE id=1")
        self.assertEqual(self.ex("SELECT COUNT(*) FROM payments").fetchone()[0], 0)
        self.trx(2); self.alloc(ids[0], 2, 1, 25000)

    def test_cannot_void_allocated_item(self):
        ids = self.order(items=((1, 2, 25000),))
        self.trx(1); self.alloc(ids[0], 1, 1, 25000)
        self.fails("UPDATE order_items SET status='void' WHERE id=?", ids[0])
        self.fails("UPDATE order_items SET qty=0 WHERE id=?", ids[0])


class TestCatalogProtection(Base):
    def test_product_with_history_cannot_be_deleted(self):
        self.order()
        self.fails("DELETE FROM products WHERE id=1")
        self.ex("UPDATE products SET is_active=0 WHERE id=1")  # nonaktifkan boleh

    def test_unused_product_can_be_deleted(self):
        self.ex("INSERT INTO products(id,category_id,name,price) VALUES (9,1,'Baru',1000)")
        self.ex("DELETE FROM products WHERE id=9")

    def test_user_and_role_protected(self):
        self.fails("DELETE FROM roles WHERE id=1")


class TestCatering(Base):
    def setUp(self):
        super().setUp()
        self.ex("INSERT INTO customers(id,name) VALUES (1,'Bu Ratna')")
        self.ex("INSERT INTO catering_orders(id,order_no,customer_id,event_date,total_amount,created_by) VALUES (1,'C1',1,'2026-12-07',1500000,1)")

    def cpay(self, kind, method, amount, sess=1):
        self.ex("INSERT INTO catering_payments(catering_order_id,kind,method,amount,cash_session_id,created_by) VALUES (1,?,?,?,?,1)",
                kind, method, amount, sess)

    def test_dp_then_final_and_balance(self):
        self.cpay("dp", "transfer", 500000, None)
        self.assertEqual(self.ex("SELECT remaining_amount FROM v_catering_balance").fetchone()[0], 1000000)
        self.cpay("final", "cash", 1000000)
        self.assertEqual(self.ex("SELECT remaining_amount FROM v_catering_balance").fetchone()[0], 0)

    def test_overpay_blocked(self):
        self.cpay("dp", "transfer", 1400000, None)
        with self.assertRaises(sqlite3.IntegrityError):
            self.cpay("final", "transfer", 200000, None)

    def test_cash_requires_session_and_is_counted_in_cash(self):
        with self.assertRaises(sqlite3.IntegrityError):
            self.cpay("dp", "cash", 100000, None)
        self.cpay("dp", "cash", 100000, 1)
        self.assertEqual(self.ex("SELECT expected_cash FROM v_cash_session_expected").fetchone()[0], 400000)

    def test_catering_payments_immutable_and_status_values(self):
        self.cpay("dp", "transfer", 100000, None)
        self.fails("UPDATE catering_payments SET amount=1")
        self.fails("DELETE FROM catering_payments")
        self.fails("UPDATE catering_orders SET status='lunas' WHERE id=1")

    def test_cancelled_order_rejects_payment(self):
        self.ex("UPDATE catering_orders SET status='cancelled' WHERE id=1")
        with self.assertRaises(sqlite3.IntegrityError):
            self.cpay("dp", "transfer", 1000, None)


if __name__ == "__main__":
    unittest.main(verbosity=2)
