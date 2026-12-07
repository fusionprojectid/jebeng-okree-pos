"""Uji query dashboard/menu pada SQLite nyata. Jalankan: python3 -I test_sql/test_queries_fase4.py"""
import os, re, sys, unittest
HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, HERE)
from test_schema_v1 import Base  # noqa: E402


def queries(name):
    text = open(os.path.join(HERE, "..", "assets", "queries", name), encoding="utf-8").read()
    out, cur, buf = {}, None, []
    for line in text.split("\n"):
        m = re.match(r"^--@@\s*(\w+)\s*$", line)
        if m:
            if cur: out[cur] = "\n".join(buf).strip()
            cur, buf = m.group(1), []
        elif cur is not None:
            buf.append(line)
    if cur: out[cur] = "\n".join(buf).strip()
    return out


DASH, MENU = queries("dashboard.sql"), queries("menu.sql")
D0, D1 = "2026-12-05T17:00:00.000Z", "2026-12-06T17:00:00.000Z"  # 6 Des 2026 WIB


class TestDash(Base):
    def paid_order(self, oid, table, method_amounts, at):
        ids = self.order(oid, table, ((1, 2, 25000), (2, 2, 5000)))  # total 60000
        self.trx(oid * 10, oid)
        for m, a in method_amounts:
            self.pay(oid * 10, m, a, a if m == "cash" else None)
        self.alloc(ids[0], oid * 10, 2, 50000)
        self.alloc(ids[1], oid * 10, 2, 10000)
        self.ex("UPDATE transactions SET status='completed', completed_at=? WHERE id=?", at, oid * 10)
        self.ex("UPDATE orders SET status='paid', closed_at=? WHERE id=?", at, oid)

    def setUp(self):
        super().setUp()
        self.paid_order(1, 1, [("cash", 40000), ("qris", 20000)], "2026-12-06T03:00:00.000Z")
        self.paid_order(2, 2, [("transfer", 60000)], "2026-12-06T05:00:00.000Z")
        self.ex("UPDATE dining_tables SET status='empty'")
        # kemarin (di luar rentang)
        self.paid_order(3, 1, [("cash", 60000)], "2026-12-05T10:00:00.000Z")

    def q(self, name, *a):
        return self.ex(DASH[name], *a).fetchall()

    def test_sales_by_method_only_in_range(self):
        self.assertEqual(dict(self.q("sales_by_method", D0, D1)), {"cash": 40000, "qris": 20000, "transfer": 60000})

    def test_paid_order_count(self):
        self.assertEqual(self.q("paid_order_count", D0, D1)[0][0], 2)

    def test_boundary_is_half_open(self):
        self.ex("UPDATE dining_tables SET status='empty'")
        self.paid_order(4, 2, [("cash", 60000)], D1)  # tepat batas atas -> tidak dihitung
        self.paid_order(5, 1, [("qris", 60000)], D0)  # tepat batas bawah -> dihitung
        self.assertEqual(dict(self.q("sales_by_method", D0, D1)), {"cash": 40000, "qris": 80000, "transfer": 60000})
        self.assertEqual(self.q("paid_order_count", D0, D1)[0][0], 3)

    def test_open_orders_and_catering_counts(self):
        self.order(9, 2, ((1, 1, 25000),))
        self.assertEqual(self.q("open_order_count")[0][0], 1)
        self.ex("INSERT INTO customers(id,name) VALUES (1,'A')")
        for i, st in enumerate(["new", "preparing", "done", "cancelled"]):
            self.ex("INSERT INTO catering_orders(order_no,customer_id,event_date,status,created_by) VALUES (?,?,?,?,1)",
                    f"C{i}", 1, "2026-12-07", st)
        self.assertEqual(self.q("catering_active_count")[0][0], 2)

    def test_catering_received_in_range(self):
        self.ex("INSERT INTO customers(id,name) VALUES (1,'A')")
        self.ex("INSERT INTO catering_orders(id,order_no,customer_id,event_date,total_amount,created_by) VALUES (1,'C1',1,'2026-12-07',1000000,1)")
        self.ex("INSERT INTO catering_payments(catering_order_id,kind,method,amount,paid_at,created_by) VALUES (1,'dp','transfer',300000,'2026-12-06T02:00:00.000Z',1)")
        self.ex("INSERT INTO catering_payments(catering_order_id,kind,method,amount,paid_at,created_by) VALUES (1,'installment','transfer',100000,'2026-12-04T02:00:00.000Z',1)")
        self.assertEqual(self.q("catering_received", D0, D1)[0][0], 300000)

    def test_expenses_total_by_local_date(self):
        for d, a in [("2026-12-05", 1000), ("2026-12-06", 210000), ("2026-12-07", 5000)]:
            self.ex("INSERT INTO expenses(category_id,amount,expense_date,paid_from,created_by) VALUES (1,?,?,'other',1)", a, d)
        self.assertEqual(self.q("expenses_total", "2026-12-06", "2026-12-06")[0][0], 210000)

    def test_top_products(self):
        rows = self.q("top_products", D0, D1)
        self.assertEqual(sorted((r[0], r[1]) for r in rows), [("P1", 4), ("P2", 4)])
        self.assertEqual(sum(r[1] for r in rows), 8)  # 2 transaksi x (2+2); kemarin tidak ikut

    def test_empty_ranges_return_zero(self):
        far = ("2030-01-01T00:00:00.000Z", "2030-01-02T00:00:00.000Z")
        self.assertEqual(self.q("sales_by_method", *far), [])
        self.assertEqual(self.q("paid_order_count", *far)[0][0], 0)
        self.assertEqual(self.q("catering_received", *far)[0][0], 0)


class TestMenu(Base):
    def setUp(self):
        super().setUp()
        self.ex("INSERT INTO categories(id,name,sort_order) VALUES (2,'Minuman',2)")
        self.ex("UPDATE categories SET sort_order=1 WHERE id=1")
        self.ex("INSERT INTO products(id,category_id,name,price) VALUES (3,2,'Kopi Hitam',6000),(4,1,'Soto Ayam',22000)")
        self.ex("INSERT INTO product_variants(product_id,name,price) VALUES (1,'Besar',30000)")
        self.ex("INSERT INTO product_variants(product_id,name,price,is_active) VALUES (1,'Lama',1,0)")

    def lst(self, cat=None, s=None):
        return [r[3] for r in self.ex(MENU["list_products"], cat, s).fetchall()]

    def test_list_all_ordered_by_category_then_name(self):
        self.assertEqual(self.lst(), ["Es Teh", "Nasi Ayam", "Soto Ayam", "Kopi Hitam"])

    def test_filter_category_and_search_case_insensitive(self):
        self.assertEqual(self.lst(2), ["Kopi Hitam"])
        self.assertEqual(self.lst(None, "AYAM"), ["Nasi Ayam", "Soto Ayam"])
        self.assertEqual(self.lst(1, "soto"), ["Soto Ayam"])

    def test_search_percent_is_literal(self):
        self.assertEqual(self.lst(None, "%"), [])

    def test_inactive_hidden_and_variant_count_only_active(self):
        self.ex("UPDATE products SET is_active=0 WHERE id=4")
        self.assertNotIn("Soto Ayam", self.lst())
        row = [r for r in self.ex(MENU["list_products"], None, "nasi").fetchall()][0]
        self.assertEqual(row[-1], 1)

    def test_product_has_history(self):
        self.assertEqual(self.ex(MENU["product_has_history"], 1).fetchone()[0], 0)
        self.order(1, 1, ((1, 1, 25000),))
        self.assertEqual(self.ex(MENU["product_has_history"], 1).fetchone()[0], 1)
        self.assertEqual(self.ex(MENU["product_has_history"], 2).fetchone()[0], 0)

    def test_unused_product_deletable_after_variants_removed(self):
        self.ex("DELETE FROM product_variants WHERE product_id=1")
        self.ex("DELETE FROM products WHERE id=1")


if __name__ == "__main__":
    unittest.main(verbosity=2)
