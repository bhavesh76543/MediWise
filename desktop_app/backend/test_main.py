import base64
import asyncio
import io
import json
import sqlite3
import tempfile
import unittest
from contextlib import closing, redirect_stdout
from decimal import Decimal
from pathlib import Path
from uuid import UUID, uuid4
from concurrent.futures import ThreadPoolExecutor

import main


class MedicineOfflineTests(unittest.TestCase):
    def test_sale_schemes_stock_discounts_holds_and_retries(self):
        with tempfile.TemporaryDirectory() as directory:
            original_path = main.DB_PATH
            main.DB_PATH = Path(directory) / 'schemes.sqlite3'
            try:
                main.initialize()
                medicine = main.add_medicine(main.MedicineInput(medicine_name='Dolo', quantity=30))
                item = main.SaleLine(medicine_id=medicine['id'], medicine_name='Dolo', quantity=20,
                    rate=Decimal('10'), scheme_buy=10, scheme_free=1,
                    discount_type='percent', discount_value=Decimal('10'))
                key = uuid4()
                main.hold_sale(key, main.HeldSaleInput(items=[item]))
                self.assertEqual(main.list_medicines()[0]['quantity'], 30)
                data = main.SaleInput(request_id=key, draft_id=key, draft_version=1,
                    items=[item], discount_value=Decimal('5'))
                sale = main.create_sale(data)
                self.assertEqual((sale['gross_amount'], sale['total_amount']), ('200.00', '175.00'))
                saved = main.sale_detail(UUID(sale['id']))['items'][0]
                self.assertEqual((saved['scheme_buy'], saved['scheme_free'], saved['free_quantity']), (10, 1, 2))
                self.assertEqual(main.list_stock_transactions()[0]['quantity_change'], -22)
                self.assertEqual(main.create_sale(data)['id'], sale['id'])
                self.assertEqual(main.list_medicines()[0]['quantity'], 8)
                self.assertEqual(main.SaleLine(medicine_name='X', quantity=25, scheme_buy=10, scheme_free=2).free_quantity, 4)
                self.assertEqual(main.SaleLine(medicine_name='X', quantity=9, scheme_buy=10, scheme_free=1).free_quantity, 0)
                for values in [{'scheme_buy': 0, 'scheme_free': 1}, {'scheme_buy': 10, 'scheme_free': 0},
                               {'scheme_buy': 1, 'scheme_free': 2147483647}]:
                    with self.assertRaises(ValueError):
                        main.SaleLine(medicine_name='X', quantity=10, **values)
                with self.assertRaises(main.HTTPException):
                    main.create_sale(main.SaleInput(items=[main.SaleLine(medicine_id=medicine['id'],
                        medicine_name='Dolo', quantity=8, scheme_buy=4, scheme_free=1)]))
                self.assertEqual(main.list_medicines()[0]['quantity'], 8)
                self.assertEqual(len(main.list_sales()), 1)
                self.assertEqual(main.create_sale(main.SaleInput(items=[main.SaleLine(medicine_name='X', quantity=1)]))['bill_no'], 'SAL-000002')
            finally:
                main.DB_PATH = original_path

    def test_scheme_migration_and_combined_batch_stock(self):
        with tempfile.TemporaryDirectory() as directory:
            original_path = main.DB_PATH
            main.DB_PATH = Path(directory) / 'old-schemes.sqlite3'
            try:
                schema = '\n'.join(line for line in (main.ROOT / 'schema.sql').read_text(encoding='utf-8').splitlines()
                    if not line.startswith(('    scheme_buy ', '    scheme_free ', '    free_quantity ')))
                with closing(main.connect()) as connection, connection:
                    connection.executescript(schema)
                    connection.execute("INSERT INTO sales (id, user_id, total_amount) VALUES ('old', 'owner', '20.00')")
                    connection.execute("INSERT INTO sale_items (id, sale_id, medicine_name, quantity, rate, total) VALUES ('old-line', 'old', 'X', 2, '10.00', '20.00')")
                main.initialize()
                main.initialize()
                with closing(main.connect()) as connection:
                    row = connection.execute("SELECT * FROM sale_items WHERE id='old-line'").fetchone()
                    self.assertEqual((row['scheme_buy'], row['scheme_free'], row['free_quantity'], row['total']), (0, 0, 0, '20.00'))
                medicine = main.add_medicine(main.MedicineInput(medicine_name='Dolo', quantity=21))
                item = main.SaleLine(medicine_id=medicine['id'], medicine_name='Dolo', quantity=10, scheme_buy=10, scheme_free=1)
                with self.assertRaises(main.HTTPException):
                    main.create_sale(main.SaleInput(items=[item, item]))
                self.assertEqual(main.list_medicines()[0]['quantity'], 21)
                self.assertEqual(main.list_stock_transactions(), [])
            finally:
                main.DB_PATH = original_path

    def test_legacy_purchase_suppliers_are_available_after_migration(self):
        with tempfile.TemporaryDirectory() as directory:
            original_path = main.DB_PATH
            main.DB_PATH = Path(directory) / 'legacy-supplier.sqlite3'
            try:
                with closing(main.connect()) as connection, connection:
                    connection.execute('''CREATE TABLE purchases (id TEXT PRIMARY KEY, user_id TEXT,
                        bill_no TEXT, supplier_name TEXT, purchase_date TEXT, total_amount TEXT,
                        notes TEXT, created_at TEXT)''')
                    connection.execute("INSERT INTO purchases VALUES ('old', 'owner', 'P-1', ' Old Supplier ', '2026-10-20', '100.00', NULL, 'now')")
                    connection.execute("INSERT INTO purchases VALUES ('old2', 'owner', 'P-2', 'old supplier', '2026-10-20', '20.00', NULL, 'now')")
                main.initialize()
                main.initialize()
                with closing(main.connect()) as connection:
                    self.assertEqual(connection.execute('SELECT COUNT(*) FROM suppliers').fetchone()[0], 1)
                    self.assertEqual(connection.execute('SELECT COUNT(DISTINCT supplier_id) FROM purchases').fetchone()[0], 1)
                    self.assertEqual(connection.execute("SELECT total_amount FROM purchases WHERE id='old'").fetchone()[0], '100.00')
                    self.assertEqual(connection.execute("SELECT supplier_snapshot FROM purchases WHERE id='old'").fetchone()[0], '{}')
            finally:
                main.DB_PATH = original_path

    def test_purchase_supplier_mapping_saved_atomically_and_reused(self):
        with tempfile.TemporaryDirectory() as directory:
            original_path = main.DB_PATH
            main.DB_PATH = Path(directory) / 'supplier.sqlite3'
            try:
                main.initialize()
                mapping = main.ExcelMappingInput(sheet='Stock', header_row=0, data_start_row=1,
                    columns={'medicine_name': 0, 'quantity': 1, 'rate': 2, 'mrp': 3},
                    headers=['Medicine', 'Qty', 'Rate', 'MRP'])
                supplier = main.SupplierInput(name=' Test Supplier ', phone='12345', address='Main Road', registration='DL-123')
                item = main.PurchaseLine(medicine_name='Dolo', quantity=10, rate=Decimal('2.00'), mrp=Decimal('3.00'))
                first = main.create_purchase(main.PurchaseInput(supplier=supplier, excel_mapping=mapping, items=[item]))
                self.assertEqual(first['supplier_name'], 'Test Supplier')
                supplier_id = first['supplier_id']
                self.assertEqual(json.loads(first['supplier_snapshot'])['phone'], '12345')
                second = main.create_purchase(main.PurchaseInput(
                    supplier=main.SupplierInput(id=supplier_id, name='Test Supplier', phone='67890', address='New address'), items=[item]))
                self.assertEqual(second['supplier_id'], supplier_id)
                self.assertEqual(main.list_medicines()[0]['quantity'], 20)
                self.assertEqual(json.loads(main.purchase_detail(UUID(first['id']))['supplier_snapshot'])['phone'], '12345')
                # Typing an existing name without selecting it does not erase its saved contacts.
                main.create_purchase(main.PurchaseInput(supplier_name='test supplier', items=[item]))
                with closing(main.connect()) as connection:
                    self.assertEqual(connection.execute('SELECT COUNT(*) FROM suppliers').fetchone()[0], 1)
                    saved = connection.execute('SELECT * FROM suppliers').fetchone()
                    self.assertEqual(saved['phone'], '67890')
                    self.assertEqual(json.loads(connection.execute('SELECT mapping_json FROM supplier_excel_mappings').fetchone()[0])['columns'], mapping.columns)
                    operations = json.loads(connection.execute('SELECT payload_json FROM desktop_sync_outbox ORDER BY rowid LIMIT 1').fetchone()[0])
                    self.assertEqual(operations['supplier']['id'], supplier_id)
                    self.assertEqual(operations['supplier_excel_mapping']['headers'], mapping.headers)
                # A failed purchase must not update supplier details or the remembered mapping.
                invalid = main.PurchaseLine(medicine_id=uuid4(), medicine_name='Missing', quantity=1)
                changed = mapping.model_copy(update={'sheet': 'Changed'})
                with self.assertRaises(main.HTTPException):
                    main.create_purchase(main.PurchaseInput(
                        supplier=main.SupplierInput(id=supplier_id, name='Test Supplier', phone='BAD'),
                        excel_mapping=changed, items=[invalid]))
                with self.assertRaises(main.HTTPException):
                    main.create_purchase(main.PurchaseInput(supplier=main.SupplierInput(name='Rollback supplier'),
                        excel_mapping=mapping, items=[invalid]))
                with closing(main.connect()) as connection:
                    self.assertEqual(connection.execute('SELECT COUNT(*) FROM suppliers').fetchone()[0], 1)
                    self.assertEqual(connection.execute('SELECT phone FROM suppliers').fetchone()[0], '67890')
                    self.assertEqual(json.loads(connection.execute('SELECT mapping_json FROM supplier_excel_mappings').fetchone()[0])['sheet'], 'Stock')
                with self.assertRaises(main.HTTPException):
                    main.create_purchase(main.PurchaseInput(items=[item], excel_mapping=mapping))
                with self.assertRaises(ValueError):
                    main.ExcelMappingInput(sheet='Stock', header_row=0, data_start_row=1,
                        columns={'medicine_name': 0, 'quantity': 0, 'rate': 2, 'mrp': 3}, headers=mapping.headers)
            finally:
                main.DB_PATH = original_path

    def test_legacy_billing_columns_migrate_without_changing_totals(self):
        with tempfile.TemporaryDirectory() as directory:
            original_path = main.DB_PATH
            main.DB_PATH = Path(directory) / 'legacy-billing.sqlite3'
            try:
                prefixes = tuple('    ' + name + ' ' for name in (
                    'gross_amount', 'item_discount_amount', 'discount_type', 'discount_value',
                    'discount_amount', 'pharmacy_snapshot', 'request_id', 'request_payload', 'source_draft_id'))
                schema = '\n'.join(line for line in (main.ROOT / 'schema.sql').read_text(encoding='utf-8').splitlines()
                                   if not line.startswith(prefixes))
                with closing(main.connect()) as connection, connection:
                    connection.executescript(schema)
                    connection.execute("INSERT INTO sales (id, user_id, total_amount) VALUES ('old', 'owner', '35.50')")
                    connection.execute("INSERT INTO sale_items (id, sale_id, medicine_name, quantity, rate, total) VALUES ('line', 'old', 'Dolo', 1, '35.50', '35.50')")
                main.initialize()
                main.initialize()
                with closing(main.connect()) as connection:
                    row = connection.execute("SELECT * FROM sales WHERE id='old'").fetchone()
                    self.assertEqual(row['total_amount'], '35.50')
                    self.assertEqual(row['gross_amount'], '35.50')
                    self.assertEqual(row['discount_amount'], '0.00')
                    self.assertEqual(connection.execute('SELECT total FROM sale_items').fetchone()[0], '35.50')
            finally:
                main.DB_PATH = original_path

    def test_held_bill_rechecks_stock_and_failed_sale_preserves_draft_and_number(self):
        with tempfile.TemporaryDirectory() as directory:
            original_path = main.DB_PATH
            main.DB_PATH = Path(directory) / 'held-stock.sqlite3'
            try:
                main.initialize()
                medicine = main.add_medicine(main.MedicineInput(medicine_name='Dolo', quantity=5))
                key = uuid4()
                items = [main.SaleLine(medicine_id=medicine['id'], medicine_name='Dolo', quantity=4)]
                main.hold_sale(key, main.HeldSaleInput(items=items))
                main.create_sale(main.SaleInput(items=[main.SaleLine(medicine_id=medicine['id'], medicine_name='Dolo', quantity=2)]))
                with self.assertRaises(main.HTTPException):
                    main.create_sale(main.SaleInput(items=items, request_id=key, draft_id=key, draft_version=1))
                with closing(main.connect()) as connection:
                    self.assertEqual(connection.execute('SELECT COUNT(*) FROM sale_drafts').fetchone()[0], 1)
                self.assertEqual(main.list_medicines()[0]['quantity'], 3)
                self.assertEqual(len(main.list_sales()), 1)
                self.assertEqual(main.create_sale(main.SaleInput(items=[main.SaleLine(medicine_name='X', quantity=1)]))['bill_no'], 'SAL-000002')
                main.delete_held_sale(key, version=1)
                self.assertEqual(main.list_medicines()[0]['quantity'], 3)
            finally:
                main.DB_PATH = original_path

    def test_discounts_holding_resuming_and_retry_do_not_double_post(self):
        with tempfile.TemporaryDirectory() as directory:
            original_path = main.DB_PATH
            main.DB_PATH = Path(directory) / 'billing.sqlite3'
            try:
                main.initialize()
                medicine = main.add_medicine(main.MedicineInput(medicine_name='Dolo', quantity=20))
                key = uuid4()
                items = [main.SaleLine(medicine_id=medicine['id'], medicine_name='Dolo', quantity=2,
                                      rate=Decimal('50'), discount_type='percent', discount_value=Decimal('10')),
                         main.SaleLine(medicine_name='Unlisted', quantity=1, rate=Decimal('10'), discount_value=Decimal('2'))]
                draft = main.HeldSaleInput(customer_name='Alice', items=items, discount_type='percent', discount_value=Decimal('10'))
                held = main.hold_sale(key, draft)
                self.assertEqual(held['version'], 1)
                self.assertEqual(held['total_amount'], '88.20')
                self.assertEqual(main.hold_sale(key, draft)['version'], 1)  # Retry of a lost hold response.
                self.assertEqual(main.list_medicines()[0]['quantity'], 20)
                self.assertEqual(main.list_sales(), [])
                self.assertEqual(main.list_stock_transactions(), [])
                with self.assertRaises(main.HTTPException):
                    main.hold_sale(key, main.HeldSaleInput(customer_name='Changed', items=items))
                second = main.hold_sale(key, draft.model_copy(update={'version': 1, 'customer_name': 'Bob'}))
                with self.assertRaises(main.HTTPException):
                    main.delete_held_sale(key, version=1)
                data = main.SaleInput(request_id=key, draft_id=key, draft_version=second['version'],
                                     customer_name='Bob', items=items, discount_type='percent', discount_value=Decimal('10'))
                saved = main.create_sale(data)
                self.assertEqual(saved['gross_amount'], '110.00')
                self.assertEqual(saved['item_discount_amount'], '12.00')
                self.assertEqual(saved['discount_amount'], '9.80')
                self.assertEqual(saved['total_amount'], '88.20')
                self.assertEqual(saved['items'][0]['total'], '90.00')
                self.assertEqual(main.create_sale(data)['id'], saved['id'])
                self.assertEqual(main.list_medicines()[0]['quantity'], 18)
                self.assertEqual(len(main.list_sales()), 1)
                self.assertEqual(len(main.list_stock_transactions()), 1)
                with closing(main.connect()) as connection:
                    self.assertEqual(connection.execute('SELECT COUNT(*) FROM sale_drafts').fetchone()[0], 0)
                with self.assertRaises(main.HTTPException):
                    main.create_sale(data.model_copy(update={'customer_name': 'Different'}))
                with self.assertRaises(main.HTTPException):
                    main.create_sale(data.model_copy(update={'request_id': uuid4()}))
                with self.assertRaises(main.HTTPException):
                    main.create_sale(main.SaleInput(items=[main.SaleLine(medicine_name='X', quantity=1, rate=Decimal('1'), discount_value=Decimal('2'))]))
                with self.assertRaises(main.HTTPException):
                    main.create_sale(main.SaleInput(items=items, discount_type='percent', discount_value=Decimal('101')))
                self.assertEqual(main.discounted(Decimal('.05'), 'percent', Decimal('10')), Decimal('.01'))
            finally:
                main.DB_PATH = original_path

    def test_numbering_rollback_parallel_saves_and_pharmacy_snapshot(self):
        with tempfile.TemporaryDirectory() as directory:
            original_path = main.DB_PATH
            main.DB_PATH = Path(directory) / 'numbers.sqlite3'
            try:
                main.initialize()
                settings = main.save_pharmacy_settings(main.PharmacySettingsInput(
                    name='Test Pharmacy', address='Main Road', layout='landscape', show_mrp=False))
                medicine = main.add_medicine(main.MedicineInput(medicine_name='Dolo', quantity=1))
                with self.assertRaises(main.HTTPException):
                    main.create_sale(main.SaleInput(items=[main.SaleLine(medicine_name='Dolo', medicine_id=medicine['id'], quantity=2)]))
                def save(_):
                    return main.create_sale(main.SaleInput(request_id=uuid4(), items=[main.SaleLine(medicine_name='X', quantity=1, rate=Decimal('2'))]))
                with ThreadPoolExecutor(max_workers=4) as executor:
                    results = list(executor.map(save, range(8)))
                self.assertEqual({row['bill_no'] for row in results}, {f'SAL-{index:06d}' for index in range(1, 9)})
                self.assertEqual(json.loads(results[0]['pharmacy_snapshot']), settings)
                main.save_pharmacy_settings(main.PharmacySettingsInput(name='New name'))
                self.assertEqual(json.loads(main.sale_detail(UUID(results[0]['id']))['pharmacy_snapshot'])['name'], 'Test Pharmacy')
                with self.assertRaises(main.HTTPException):
                    main.create_sale(main.SaleInput(bill_no='sal-000001', items=[main.SaleLine(medicine_name='X', quantity=1)]))
                main.create_sale(main.SaleInput(bill_no='SAL-000009', items=[main.SaleLine(medicine_name='X', quantity=1)]))
                self.assertEqual(save(0)['bill_no'], 'SAL-000010')
            finally:
                main.DB_PATH = original_path

    def test_legacy_database_migration_preserves_saved_stock_and_bills(self):
        with tempfile.TemporaryDirectory() as directory:
            original_path = main.DB_PATH
            main.DB_PATH = Path(directory) / 'legacy.sqlite3'
            try:
                legacy_schema = (main.ROOT / 'schema.sql').read_text(encoding='utf-8').replace(
                    "    base_unit TEXT NOT NULL DEFAULT 'unit',\n", '')
                with closing(main.connect()) as connection, connection:
                    connection.executescript(legacy_schema)
                    connection.execute("INSERT INTO medicines (id, user_id, medicine_name, quantity) VALUES ('medicine', 'owner', 'Dolo', 50)")
                    connection.execute("INSERT INTO sales (id, user_id, total_amount) VALUES ('sale', 'owner', '4.00')")
                    connection.execute("INSERT INTO sale_items (id, sale_id, medicine_id, medicine_name, quantity, rate, total) VALUES ('line', 'sale', 'medicine', 'Dolo', 2, '2.00', '4.00')")
                main.initialize()
                main.initialize()
                with closing(main.connect()) as connection:
                    self.assertEqual(connection.execute('SELECT quantity FROM medicines').fetchone()[0], 50)
                    row = connection.execute('SELECT * FROM sale_items').fetchone()
                    self.assertEqual(row['quantity'], 2)
                    self.assertEqual(row['total'], '4.00')
                    self.assertEqual(row['base_unit'], 'unit')
            finally:
                main.DB_PATH = original_path

    def test_configured_unit_survives_billing_and_stock_movements(self):
        with tempfile.TemporaryDirectory() as directory:
            original_path = main.DB_PATH
            main.DB_PATH = Path(directory) / 'units.sqlite3'
            try:
                main.initialize()
                medicine = main.add_medicine(main.MedicineInput(medicine_name='Dolo', batch_no='A'))
                main.update_stock_settings(main.StockSettingsInput(
                    medicine_ids=[medicine['id']], base_unit='tablet', units_per_strip=10, strips_per_box=10))
                purchase = main.create_purchase(main.PurchaseInput(items=[main.PurchaseLine(
                    medicine_id=medicine['id'], medicine_name='Dolo', batch_no='A', quantity=100,
                    rate=Decimal('1.00'), mrp=Decimal('2.00'))]))
                sale = main.create_sale(main.SaleInput(items=[main.SaleLine(
                    medicine_id=medicine['id'], medicine_name='Dolo', quantity=30, rate=Decimal('2.00'))]))
                self.assertEqual(purchase['items'][0]['base_unit'], 'tablet')
                self.assertEqual(sale['items'][0]['base_unit'], 'tablet')
                self.assertEqual(sale['total_amount'], '60.00')
                self.assertEqual(main.list_medicines()[0]['quantity'], 70)
                self.assertEqual([row['base_unit'] for row in main.list_stock_transactions()], ['tablet', 'tablet'])
                main.delete_medicine(UUID(medicine['id']))
                self.assertEqual(main.sale_detail(UUID(sale['id']))['items'][0]['base_unit'], 'tablet')
            finally:
                main.DB_PATH = original_path

    def test_stock_settings_bulk_shared_batches_and_atomic_validation(self):
        with tempfile.TemporaryDirectory() as directory:
            original_path = main.DB_PATH
            main.DB_PATH = Path(directory) / 'settings.sqlite3'
            try:
                main.initialize()
                first = main.add_medicine(main.MedicineInput(medicine_name='Dolo', batch_no='A', quantity=120))
                second = main.add_medicine(main.MedicineInput(medicine_name='Dolo', batch_no='B', quantity=30))
                other = main.add_medicine(main.MedicineInput(medicine_name='ORS', quantity=5))
                result = main.update_stock_settings(main.StockSettingsInput(
                    medicine_ids=[first['id'], second['id']], base_unit='tablet',
                    units_per_strip=10, strips_per_box=10, low_stock_threshold=20, reorder_target=100))
                self.assertEqual(len(result['updated']), 1)
                main.update_stock_settings(main.StockSettingsInput(
                    medicine_ids=[first['id'], other['id']], low_stock_threshold=40, reorder_target=120,
                    near_expiry_days=60))
                with closing(main.connect()) as connection:
                    settings = connection.execute('SELECT * FROM medicine_stock_settings ORDER BY medicine_name').fetchall()
                    self.assertEqual(len(settings), 2)
                    self.assertEqual([row['low_stock_threshold'] for row in settings], [40, 40])
                    self.assertEqual(settings[0]['base_unit'], 'tablet')
                    self.assertEqual(settings[0]['units_per_strip'], 10)
                # Invalid bulk changes must not partially update either medicine.
                with self.assertRaises(main.HTTPException):
                    main.update_stock_settings(main.StockSettingsInput(
                        medicine_ids=[first['id'], other['id']], low_stock_threshold=200))
                with self.assertRaises(main.HTTPException):
                    main.update_stock_settings(main.StockSettingsInput(medicine_ids=[first['id']], base_unit='bottle'))
                with self.assertRaises(main.HTTPException):
                    main.update_stock_settings(main.StockSettingsInput(medicine_ids=[first['id']], near_expiry_days=None))
                main.initialize()  # Safe on an already initialized database.
                with closing(main.connect()) as connection:
                    self.assertEqual(connection.execute('SELECT MIN(low_stock_threshold) FROM medicine_stock_settings').fetchone()[0], 40)
                    self.assertEqual(connection.execute('SELECT SUM(quantity) FROM medicines').fetchone()[0], 155)
                main.update_stock_settings(main.StockSettingsInput(
                    medicine_ids=[other['id']], low_stock_threshold=None, reorder_target=None))
                with closing(main.connect()) as connection:
                    self.assertIsNone(connection.execute("SELECT low_stock_threshold FROM medicine_stock_settings WHERE medicine_name='ORS'").fetchone()[0])
            finally:
                main.DB_PATH = original_path

    def test_saved_customers_and_filtered_bill_history(self):
        with tempfile.TemporaryDirectory() as directory:
            original_path = main.DB_PATH
            main.DB_PATH = Path(directory) / "customers.sqlite3"
            try:
                main.initialize()
                line = main.SaleLine(medicine_name="Unlisted", quantity=1,
                                     rate=Decimal("10.00"))
                for name in [" Alice ", "alice", "Bob", "", "A% Store"]:
                    main.create_sale(main.SaleInput(customer_name=name, items=[line]))
                self.assertEqual(main.list_sale_customers(), [])
                alice = main.list_sale_customers("Ali")
                self.assertEqual(len(alice), 1)
                self.assertEqual(alice[0]["bill_count"], 2)
                self.assertEqual(len(main.list_sales(" ALICE ")), 2)
                latest = main.list_sales("alice", limit=1)
                self.assertEqual(len(latest), 1)
                self.assertEqual(latest[0]["customer_name"], "alice")
                self.assertEqual(len(main.list_sales("Nobody")), 0)
                self.assertEqual(main.list_sale_customers("A%")[0]["name"], "A% Store")
                self.assertEqual(len(main.list_sales()), 5)
            finally:
                main.DB_PATH = original_path

    def test_excel_receipt_does_not_save_file(self):
        mapping = {"sheet": "Sheet1", "header_row": 0, "data_start_row": 1,
                   "columns": {"medicine_name": 0, "quantity": 1,
                               "rate": 2, "mrp": 3}}

        class UploadRequest:
            headers = {"x-filename": "supplier%20bill.xlsx",
                       "x-column-mapping": base64.urlsafe_b64encode(
                           json.dumps(mapping).encode()).decode()}

            async def stream(self):
                yield b"temporary workbook bytes"

        with tempfile.TemporaryDirectory() as directory:
            output = io.StringIO()
            with redirect_stdout(output):
                receipt = asyncio.run(main.receive_excel(UploadRequest()))
            self.assertEqual(receipt["status"], "received")
            self.assertEqual(receipt["filename"], "supplier bill.xlsx")
            self.assertEqual(receipt["bytes"], 24)
            self.assertEqual(receipt["mapping"], mapping)
            self.assertIn("BACKEND_EXCEL_RECEIVED", output.getvalue())
            self.assertEqual(list(Path(directory).iterdir()), [])

    def test_crud_and_outbox(self):
        with tempfile.TemporaryDirectory() as directory:
            original_path = main.DB_PATH
            main.DB_PATH = Path(directory) / "test.sqlite3"
            try:
                main.initialize()
                owner = main.health()["user_id"]
                item = main.add_medicine(main.MedicineInput(
                    medicine_name="Paracetamol 650",
                    batch_no="AB-123",
                    mrp=Decimal("35.50"),
                    rate=Decimal("22.00"),
                    quantity=10,
                ))
                self.assertEqual(item["user_id"], owner)
                self.assertEqual(item["mrp"], "35.50")
                self.assertEqual(len(main.list_medicines()), 1)

                updated = main.update_medicine(UUID(item["id"]), main.MedicineInput(
                    medicine_name="Paracetamol 650",
                    batch_no="AB-123",
                    mrp=Decimal("35.50"),
                    rate=Decimal("22.00"),
                    quantity=15,
                ))
                self.assertEqual(updated["quantity"], 15)
                main.delete_medicine(UUID(item["id"]))
                self.assertEqual(main.list_medicines(), [])

                with closing(sqlite3.connect(main.DB_PATH)) as connection:
                    actions = connection.execute(
                        "SELECT action FROM desktop_sync_outbox ORDER BY rowid"
                    ).fetchall()
                self.assertEqual(actions, [("create",), ("update",), ("delete",)])
            finally:
                main.DB_PATH = original_path

    def test_bills_batches_and_stock_are_atomic(self):
        with tempfile.TemporaryDirectory() as directory:
            original_path = main.DB_PATH
            main.DB_PATH = Path(directory) / "test.sqlite3"
            try:
                main.initialize()
                original = main.add_medicine(main.MedicineInput(
                    medicine_name="Paracetamol 650", batch_no="OLD",
                    quantity=10, rate=Decimal("20.00"), mrp=Decimal("30.00"),
                ))
                purchase = main.create_purchase(main.PurchaseInput(items=[
                    main.PurchaseLine(
                        medicine_id=UUID(original["id"]), medicine_name="Paracetamol 650",
                        batch_no="OLD", quantity=5, rate=Decimal("20.00"),
                        mrp=Decimal("30.00"),
                    ),
                    main.PurchaseLine(
                        medicine_id=UUID(original["id"]), medicine_name="Paracetamol 650",
                        batch_no="NEW", quantity=8, rate=Decimal("21.00"),
                        mrp=Decimal("32.00"),
                    ),
                ]))
                self.assertEqual(purchase["total_amount"], "268.00")
                medicines = main.list_medicines()
                self.assertEqual({row["batch_no"]: row["quantity"] for row in medicines},
                                 {"OLD": 15, "NEW": 8})
                self.assertEqual(len(main.purchase_detail(UUID(purchase["id"]))["items"]), 2)

                sale = main.create_sale(main.SaleInput(items=[
                    main.SaleLine(
                        medicine_id=UUID(original["id"]), medicine_name="Paracetamol 650",
                        quantity=3, rate=Decimal("29.00"),
                    ),
                    main.SaleLine(
                        medicine_name="Unlisted item", quantity=1,
                        rate=Decimal("10.00"),
                    ),
                ]))
                self.assertEqual(sale["total_amount"], "97.00")
                self.assertIsNone(sale["items"][1]["medicine_id"])
                self.assertEqual(len(main.sale_detail(UUID(sale["id"]))["items"]), 2)

                with self.assertRaises(Exception):
                    main.create_sale(main.SaleInput(items=[
                        main.SaleLine(
                            medicine_id=UUID(original["id"]), medicine_name="Paracetamol 650",
                            quantity=20, rate=Decimal("29.00"),
                        ),
                    ]))
                self.assertEqual(len(main.list_sales()), 1)
                self.assertEqual(next(row for row in main.list_medicines()
                                      if row["batch_no"] == "OLD")["quantity"], 12)

                main.adjust_stock(main.AdjustmentInput(
                    medicine_id=UUID(original["id"]), quantity_change=-2,
                ))
                self.assertEqual(next(row for row in main.list_medicines()
                                      if row["batch_no"] == "OLD")["quantity"], 10)
                self.assertEqual(len(main.list_stock_transactions()), 4)
                with closing(sqlite3.connect(main.DB_PATH)) as connection:
                    pending = connection.execute(
                        "SELECT COUNT(*) FROM desktop_sync_outbox WHERE status = 'pending'"
                    ).fetchone()[0]
                self.assertEqual(pending, 4)
            finally:
                main.DB_PATH = original_path


if __name__ == "__main__":
    unittest.main()
