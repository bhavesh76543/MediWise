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
from uuid import UUID

import main


class MedicineOfflineTests(unittest.TestCase):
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
