import base64
import binascii
import json
import os
import sqlite3
from contextlib import asynccontextmanager, closing
from datetime import date, datetime, timezone
from decimal import Decimal
from pathlib import Path
from urllib.parse import unquote
from uuid import UUID, uuid4

from fastapi import FastAPI, HTTPException, Request
from pydantic import BaseModel, Field, field_validator


ROOT = Path(__file__).resolve().parent.parent
DEFAULT_DB = Path(os.environ.get("LOCALAPPDATA", str(ROOT))) / "MediWise" / "desktop" / "mediwise.sqlite3"
DB_PATH = Path(os.environ.get("MEDIWISE_DB_PATH", str(DEFAULT_DB)))


def utc_now() -> str:
    return datetime.now(timezone.utc).isoformat(timespec="microseconds").replace("+00:00", "Z")


def connect() -> sqlite3.Connection:
    connection = sqlite3.connect(DB_PATH)
    connection.row_factory = sqlite3.Row
    connection.execute("PRAGMA foreign_keys = ON")
    return connection


def initialize() -> None:
    DB_PATH.parent.mkdir(parents=True, exist_ok=True)
    with closing(connect()) as connection:
        connection.executescript((ROOT / "schema.sql").read_text(encoding="utf-8"))
        connection.execute(
            """CREATE TABLE IF NOT EXISTS desktop_sync_outbox (
                operation_id TEXT PRIMARY KEY,
                entity_id TEXT NOT NULL,
                action TEXT NOT NULL CHECK (action IN ('create', 'update', 'delete')),
                payload_json TEXT NOT NULL,
                created_at TEXT NOT NULL,
                status TEXT NOT NULL DEFAULT 'pending'
                    CHECK (status IN ('pending', 'synced'))
            )"""
        )
        configured = os.environ.get("MEDIWISE_USER_ID")
        if configured:
            configured = str(UUID(configured))
        existing = connection.execute("SELECT id FROM profiles LIMIT 1").fetchone()
        if existing and configured and existing["id"] != configured:
            raise RuntimeError("MEDIWISE_USER_ID differs from this database's owner")
        if not existing:
            connection.execute(
                "INSERT INTO profiles (id, role, created_at) VALUES (?, 'owner', ?)",
                (configured or str(uuid4()), utc_now()),
            )
        connection.commit()


def owner_id(connection: sqlite3.Connection) -> str:
    return connection.execute("SELECT id FROM profiles LIMIT 1").fetchone()["id"]


def queue_change(connection: sqlite3.Connection, action: str, medicine_id: str, payload: dict) -> None:
    connection.execute(
        """INSERT INTO desktop_sync_outbox
           (operation_id, entity_id, action, payload_json, created_at)
           VALUES (?, ?, ?, ?, ?)""",
        (str(uuid4()), medicine_id, action, json.dumps(payload), utc_now()),
    )


def money_amount(value: Decimal) -> Decimal:
    if not value.is_finite() or value < 0 or value > Decimal("9999999999.99"):
        raise ValueError("Amount is outside numeric(12,2) range")
    if value != value.quantize(Decimal("0.01")):
        raise ValueError("Amount can have at most two decimal places")
    return value.quantize(Decimal("0.01"))


def money_text(value: Decimal) -> str:
    return str(value.quantize(Decimal("0.01")))


def owned_medicine(connection: sqlite3.Connection, medicine_id: str, user_id: str) -> sqlite3.Row:
    row = connection.execute(
        "SELECT * FROM medicines WHERE id = ? AND user_id = ?", (medicine_id, user_id)
    ).fetchone()
    if row is None:
        raise HTTPException(404, "Medicine not found")
    return row


def stock_movement(
    connection: sqlite3.Connection, user_id: str, medicine_id: str,
    movement_type: str, change: int, reference_id: str | None,
    reference_type: str, notes: str | None,
) -> dict:
    movement = {
        "id": str(uuid4()), "user_id": user_id, "medicine_id": medicine_id,
        "type": movement_type, "quantity_change": change,
        "reference_id": reference_id, "reference_type": reference_type,
        "notes": notes, "created_at": utc_now(),
    }
    connection.execute(
        """INSERT INTO stock_transactions
           (id, user_id, medicine_id, type, quantity_change, reference_id,
            reference_type, notes, created_at)
           VALUES (:id, :user_id, :medicine_id, :type, :quantity_change,
                   :reference_id, :reference_type, :notes, :created_at)""",
        movement,
    )
    return movement


def set_quantity(connection: sqlite3.Connection, row: sqlite3.Row, change: int) -> dict:
    quantity = row["quantity"] + change
    if quantity < 0 or quantity > 2147483647:
        raise HTTPException(400, f"Invalid stock level for {row['medicine_name']}")
    connection.execute(
        "UPDATE medicines SET quantity = ?, updated_at = ? WHERE id = ?",
        (quantity, utc_now(), row["id"]),
    )
    return dict(connection.execute("SELECT * FROM medicines WHERE id = ?", (row["id"],)).fetchone())


class MedicineInput(BaseModel):
    medicine_name: str = Field(min_length=1, max_length=200)
    batch_no: str | None = None
    expiry_date: date | None = None
    mrp: Decimal = Decimal("0.00")
    rate: Decimal = Decimal("0.00")
    quantity: int = Field(default=0, ge=0, le=2147483647)

    @field_validator("medicine_name")
    @classmethod
    def validate_name(cls, value: str) -> str:
        value = value.strip()
        if not value:
            raise ValueError("Medicine name is required")
        return value

    @field_validator("mrp", "rate")
    @classmethod
    def validate_money(cls, value: Decimal) -> Decimal:
        return money_amount(value)


class PurchaseLine(BaseModel):
    medicine_id: UUID | None = None
    medicine_name: str = Field(min_length=1)
    batch_no: str | None = None
    expiry_date: date | None = None
    quantity: int = Field(gt=0, le=2147483647)
    rate: Decimal = Decimal("0.00")
    mrp: Decimal = Decimal("0.00")

    @field_validator("rate", "mrp")
    @classmethod
    def validate_money(cls, value: Decimal) -> Decimal:
        return money_amount(value)


class PurchaseInput(BaseModel):
    bill_no: str | None = None
    supplier_name: str | None = None
    purchase_date: date | None = None
    notes: str | None = None
    items: list[PurchaseLine] = Field(min_length=1)


class SaleLine(BaseModel):
    medicine_id: UUID | None = None
    medicine_name: str = Field(min_length=1)
    batch_no: str | None = None
    expiry_date: date | None = None
    quantity: int = Field(gt=0, le=2147483647)
    rate: Decimal = Decimal("0.00")
    mrp: Decimal = Decimal("0.00")

    @field_validator("rate", "mrp")
    @classmethod
    def validate_money(cls, value: Decimal) -> Decimal:
        return money_amount(value)


class SaleInput(BaseModel):
    bill_no: str | None = None
    customer_name: str | None = None
    sale_date: date | None = None
    notes: str | None = None
    items: list[SaleLine] = Field(min_length=1)


class AdjustmentInput(BaseModel):
    medicine_id: UUID
    quantity_change: int = Field(ge=-2147483648, le=2147483647)
    notes: str | None = None


def values(data: MedicineInput) -> tuple:
    return (
        data.medicine_name,
        data.batch_no.strip() or None if data.batch_no else None,
        data.expiry_date.isoformat() if data.expiry_date else None,
        str(data.mrp),
        str(data.rate),
        data.quantity,
    )


@asynccontextmanager
async def lifespan(_: FastAPI):
    initialize()
    yield


app = FastAPI(title="MediWise Desktop Offline API", lifespan=lifespan)


@app.get("/health")
def health():
    with closing(connect()) as connection:
        return {"status": "offline-ready", "user_id": owner_id(connection)}


@app.get("/medicines")
def list_medicines(search: str = ""):
    with closing(connect()) as connection:
        user_id = owner_id(connection)
        if search.strip():
            rows = connection.execute(
                """SELECT * FROM medicines WHERE user_id = ?
                   AND (medicine_name LIKE ? OR batch_no LIKE ?)
                   ORDER BY medicine_name COLLATE NOCASE, expiry_date, batch_no""",
                (user_id, f"%{search.strip()}%", f"%{search.strip()}%"),
            ).fetchall()
        else:
            rows = connection.execute(
                """SELECT * FROM medicines WHERE user_id = ?
                   ORDER BY medicine_name COLLATE NOCASE, expiry_date, batch_no""",
                (user_id,),
            ).fetchall()
        return [dict(row) for row in rows]


@app.post("/medicines", status_code=201)
def add_medicine(data: MedicineInput):
    medicine_id = str(uuid4())
    stamp = utc_now()
    with closing(connect()) as connection, connection:
        user_id = owner_id(connection)
        connection.execute(
            """INSERT INTO medicines
               (id, user_id, medicine_name, batch_no, expiry_date, mrp, rate,
                quantity, created_at, updated_at)
               VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?)""",
            (medicine_id, user_id, *values(data), stamp, stamp),
        )
        row = dict(connection.execute("SELECT * FROM medicines WHERE id = ?", (medicine_id,)).fetchone())
        queue_change(connection, "create", medicine_id, {"medicine": row})
    return row


@app.put("/medicines/{medicine_id}")
def update_medicine(medicine_id: UUID, data: MedicineInput):
    key = str(medicine_id)
    with closing(connect()) as connection, connection:
        user_id = owner_id(connection)
        previous = connection.execute(
            "SELECT * FROM medicines WHERE id = ? AND user_id = ?", (key, user_id)
        ).fetchone()
        if not previous:
            raise HTTPException(404, "Medicine not found")
        connection.execute(
            """UPDATE medicines SET medicine_name = ?, batch_no = ?, expiry_date = ?,
               mrp = ?, rate = ?, quantity = ?, updated_at = ?
               WHERE id = ? AND user_id = ?""",
            (*values(data), utc_now(), key, user_id),
        )
        row = dict(connection.execute("SELECT * FROM medicines WHERE id = ?", (key,)).fetchone())
        queue_change(connection, "update", key, {"medicine": row, "base_updated_at": previous["updated_at"]})
    return row


@app.delete("/medicines/{medicine_id}", status_code=204)
def delete_medicine(medicine_id: UUID):
    key = str(medicine_id)
    with closing(connect()) as connection, connection:
        user_id = owner_id(connection)
        previous = connection.execute(
            "SELECT * FROM medicines WHERE id = ? AND user_id = ?", (key, user_id)
        ).fetchone()
        if not previous:
            raise HTTPException(404, "Medicine not found")
        connection.execute("DELETE FROM medicines WHERE id = ? AND user_id = ?", (key, user_id))
        queue_change(connection, "delete", key, {"id": key, "user_id": user_id,
                                                  "base_updated_at": previous["updated_at"]})


@app.get("/purchases")
def list_purchases():
    with closing(connect()) as connection:
        return [dict(row) for row in connection.execute(
            "SELECT * FROM purchases WHERE user_id = ? ORDER BY created_at DESC",
            (owner_id(connection),),
        )]


@app.post("/purchases/import-excel")
async def receive_excel(request: Request):
    filename = unquote(request.headers.get("x-filename", ""))
    filename = filename.replace("\\", "/").rsplit("/", 1)[-1]
    if not filename.lower().endswith((".xlsx", ".xls")):
        raise HTTPException(400, "Choose an .xlsx or .xls file")

    try:
        encoded = request.headers["x-column-mapping"]
        if len(encoded) > 8192:
            raise ValueError("mapping too large")
        mapping = json.loads(base64.urlsafe_b64decode(encoded).decode("utf-8"))
        if not isinstance(mapping, dict):
            raise ValueError("invalid mapping")
        columns = mapping["columns"]
        if not isinstance(columns, dict):
            raise ValueError("invalid columns")
        selected = list(columns.values())
        if (not isinstance(mapping["sheet"], str) or not mapping["sheet"]
                or not {"medicine_name", "quantity", "rate", "mrp"} <= columns.keys()
                or not columns.keys() <= {"medicine_name", "batch_no", "expiry_date", "quantity", "rate", "mrp"}
                or any(type(index) is not int or index < 0 for index in selected)
                or len(selected) != len(set(selected))
                or type(mapping["data_start_row"]) is not int
                or mapping["data_start_row"] < 0):
            raise ValueError("invalid mapping")
    except (KeyError, ValueError, TypeError, UnicodeDecodeError, binascii.Error) as error:
        raise HTTPException(400, "Invalid Excel column mapping") from error

    size = 0
    async for chunk in request.stream():
        size += len(chunk)
        if size > 20 * 1024 * 1024:
            raise HTTPException(413, "Excel file exceeds 20 MB")
    if size == 0:
        raise HTTPException(400, "Excel file is empty")

    print(f"BACKEND_EXCEL_RECEIVED: filename={filename!r} bytes={size} mapping={mapping!r}", flush=True)
    return {"status": "received", "filename": filename, "bytes": size, "mapping": mapping}


@app.get("/sales")
def list_sales():
    with closing(connect()) as connection:
        return [dict(row) for row in connection.execute(
            "SELECT * FROM sales WHERE user_id = ? ORDER BY created_at DESC",
            (owner_id(connection),),
        )]


@app.get("/purchases/{purchase_id}")
def purchase_detail(purchase_id: UUID):
    with closing(connect()) as connection:
        header = connection.execute(
            "SELECT * FROM purchases WHERE id = ? AND user_id = ?",
            (str(purchase_id), owner_id(connection)),
        ).fetchone()
        if not header:
            raise HTTPException(404, "Purchase not found")
        items = connection.execute(
            "SELECT * FROM purchase_items WHERE purchase_id = ? ORDER BY rowid", (str(purchase_id),)
        ).fetchall()
        return {**dict(header), "items": [dict(item) for item in items]}


@app.get("/sales/{sale_id}")
def sale_detail(sale_id: UUID):
    with closing(connect()) as connection:
        header = connection.execute(
            "SELECT * FROM sales WHERE id = ? AND user_id = ?",
            (str(sale_id), owner_id(connection)),
        ).fetchone()
        if not header:
            raise HTTPException(404, "Sale not found")
        items = connection.execute(
            "SELECT * FROM sale_items WHERE sale_id = ? ORDER BY rowid", (str(sale_id),)
        ).fetchall()
        return {**dict(header), "items": [dict(item) for item in items]}


@app.get("/stock/transactions")
def list_stock_transactions():
    with closing(connect()) as connection:
        return [dict(row) for row in connection.execute(
            """SELECT t.*, m.medicine_name FROM stock_transactions t
               LEFT JOIN medicines m ON m.id = t.medicine_id
               WHERE t.user_id = ? ORDER BY t.created_at DESC, t.rowid DESC""",
            (owner_id(connection),),
        )]


@app.post("/purchases", status_code=201)
def create_purchase(data: PurchaseInput):
    purchase_id = str(uuid4())
    stamp = utc_now()
    date_text = (data.purchase_date or date.today()).isoformat()
    with closing(connect()) as connection, connection:
        connection.execute("BEGIN IMMEDIATE")
        user_id = owner_id(connection)
        total = money_amount(sum((item.quantity * item.rate for item in data.items), Decimal("0")))
        connection.execute(
            """INSERT INTO purchases
               (id, user_id, bill_no, supplier_name, purchase_date, total_amount, notes, created_at)
               VALUES (?, ?, ?, ?, ?, ?, ?, ?)""",
            (purchase_id, user_id, data.bill_no, data.supplier_name, date_text,
             money_text(total), data.notes, stamp),
        )
        rows, medicines, movements = [], [], []
        for item in data.items:
            batch = item.batch_no.strip() or None if item.batch_no else None
            existing = None
            name = item.medicine_name.strip()
            if not name:
                raise HTTPException(400, "Medicine name is required")
            if item.medicine_id:
                selected = owned_medicine(connection, str(item.medicine_id), user_id)
                name = selected["medicine_name"]
                if (selected["batch_no"] or "") == (batch or ""):
                    existing = selected
            else:
                existing = connection.execute(
                    """SELECT * FROM medicines WHERE user_id = ?
                       AND lower(medicine_name) = lower(?)
                       AND COALESCE(batch_no, '') = ? LIMIT 1""",
                    (user_id, name, batch or ""),
                ).fetchone()
            if existing:
                quantity = existing["quantity"] + item.quantity
                if quantity > 2147483647:
                    raise HTTPException(400, f"Invalid stock level for {name}")
                connection.execute(
                    """UPDATE medicines SET quantity = ?, rate = ?, mrp = ?,
                       expiry_date = ?, updated_at = ?
                       WHERE id = ?""",
                    (quantity, money_text(item.rate), money_text(item.mrp),
                     item.expiry_date.isoformat() if item.expiry_date else existing["expiry_date"],
                     utc_now(), existing["id"]),
                )
                medicine_id = existing["id"]
                updated = dict(connection.execute(
                    "SELECT * FROM medicines WHERE id = ?", (medicine_id,)
                ).fetchone())
            else:
                medicine_id = str(uuid4())
                connection.execute(
                    """INSERT INTO medicines
                       (id, user_id, medicine_name, batch_no, expiry_date, quantity,
                        rate, mrp, created_at, updated_at)
                       VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?)""",
                    (medicine_id, user_id, name, batch,
                     item.expiry_date.isoformat() if item.expiry_date else None,
                     item.quantity, money_text(item.rate), money_text(item.mrp), stamp, stamp),
                )
                updated = dict(connection.execute(
                    "SELECT * FROM medicines WHERE id = ?", (medicine_id,)
                ).fetchone())
            medicines.append(updated)
            line = {
                "id": str(uuid4()), "purchase_id": purchase_id,
                "medicine_id": medicine_id, "medicine_name": name,
                "batch_no": batch, "expiry_date": updated["expiry_date"],
                "quantity": item.quantity, "rate": money_text(item.rate),
                "mrp": money_text(item.mrp),
                "total": money_text(money_amount(item.quantity * item.rate)),
            }
            connection.execute(
                """INSERT INTO purchase_items
                   (id, purchase_id, medicine_id, medicine_name, batch_no,
                    expiry_date, quantity, rate, mrp, total)
                   VALUES (:id, :purchase_id, :medicine_id, :medicine_name,
                           :batch_no, :expiry_date, :quantity, :rate, :mrp, :total)""",
                line,
            )
            rows.append(line)
            movements.append(stock_movement(
                connection, user_id, medicine_id, "purchase", item.quantity,
                purchase_id, "purchase", f"Purchase bill {data.bill_no or purchase_id}",
            ))
        header = dict(connection.execute(
            "SELECT * FROM purchases WHERE id = ?", (purchase_id,)
        ).fetchone())
        queue_change(connection, "create", purchase_id, {
            "purchase": header, "items": rows, "medicines": medicines,
            "stock_transactions": movements,
        })
    return {**header, "items": rows}


@app.post("/sales", status_code=201)
def create_sale(data: SaleInput):
    sale_id = str(uuid4())
    stamp = utc_now()
    date_text = (data.sale_date or date.today()).isoformat()
    with closing(connect()) as connection, connection:
        connection.execute("BEGIN IMMEDIATE")
        user_id = owner_id(connection)
        total = money_amount(sum((item.quantity * item.rate for item in data.items), Decimal("0")))
        connection.execute(
            """INSERT INTO sales
               (id, user_id, bill_no, customer_name, sale_date, total_amount, notes, created_at)
               VALUES (?, ?, ?, ?, ?, ?, ?, ?)""",
            (sale_id, user_id, data.bill_no, data.customer_name, date_text,
             money_text(total), data.notes, stamp),
        )
        rows, medicines, movements = [], [], []
        for item in data.items:
            medicine_id = str(item.medicine_id) if item.medicine_id else None
            name = item.medicine_name.strip()
            if not name:
                raise HTTPException(400, "Medicine name is required")
            batch = item.batch_no.strip() or None if item.batch_no else None
            expiry = item.expiry_date.isoformat() if item.expiry_date else None
            mrp = money_text(item.mrp)
            if medicine_id:
                current = owned_medicine(connection, medicine_id, user_id)
                name, batch, expiry, mrp = (
                    current["medicine_name"], current["batch_no"],
                    current["expiry_date"], current["mrp"],
                )
                medicines.append(set_quantity(connection, current, -item.quantity))
                movements.append(stock_movement(
                    connection, user_id, medicine_id, "sale", -item.quantity,
                    sale_id, "sale", f"Sale bill {data.bill_no or sale_id}",
                ))
            line = {
                "id": str(uuid4()), "sale_id": sale_id, "medicine_id": medicine_id,
                "medicine_name": name, "batch_no": batch, "expiry_date": expiry,
                "quantity": item.quantity, "rate": money_text(item.rate),
                "mrp": mrp, "total": money_text(money_amount(item.quantity * item.rate)),
            }
            connection.execute(
                """INSERT INTO sale_items
                   (id, sale_id, medicine_id, medicine_name, batch_no,
                    expiry_date, quantity, rate, mrp, total)
                   VALUES (:id, :sale_id, :medicine_id, :medicine_name,
                           :batch_no, :expiry_date, :quantity, :rate, :mrp, :total)""",
                line,
            )
            rows.append(line)
        header = dict(connection.execute("SELECT * FROM sales WHERE id = ?", (sale_id,)).fetchone())
        queue_change(connection, "create", sale_id, {
            "sale": header, "items": rows, "medicines": medicines,
            "stock_transactions": movements,
        })
    return {**header, "items": rows}


@app.post("/stock/adjust")
def adjust_stock(data: AdjustmentInput):
    if data.quantity_change == 0:
        raise HTTPException(400, "Quantity change cannot be zero")
    with closing(connect()) as connection, connection:
        connection.execute("BEGIN IMMEDIATE")
        user_id = owner_id(connection)
        current = owned_medicine(connection, str(data.medicine_id), user_id)
        updated = set_quantity(connection, current, data.quantity_change)
        movement = stock_movement(
            connection, user_id, current["id"], "adjustment", data.quantity_change,
            None, "manual", data.notes,
        )
        queue_change(connection, "create", movement["id"], {
            "stock_adjustment": movement, "medicine": updated,
        })
    return {"medicine": updated, "stock_transaction": movement}


