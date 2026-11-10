import base64
import binascii
import json
import os
import sqlite3
from contextlib import asynccontextmanager, closing
from datetime import date, datetime, timezone
from decimal import Decimal, ROUND_HALF_UP
from pathlib import Path
from typing import Literal
from urllib.parse import unquote
from uuid import UUID, uuid4

from fastapi import FastAPI, HTTPException, Request
from pydantic import BaseModel, Field, field_validator, model_validator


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
        for table in ("purchase_items", "sale_items", "stock_transactions"):
            columns = {row["name"] for row in connection.execute(f"PRAGMA table_info({table})")}
            if "base_unit" not in columns:
                connection.execute(f"ALTER TABLE {table} ADD COLUMN base_unit TEXT NOT NULL DEFAULT 'unit'")
        additions = {
            "purchases": {"supplier_id": "TEXT REFERENCES suppliers(id) ON DELETE SET NULL",
                          "supplier_snapshot": "TEXT NOT NULL DEFAULT '{}'"},
            "sales": {"gross_amount": "TEXT NOT NULL DEFAULT '0.00'",
                      "item_discount_amount": "TEXT NOT NULL DEFAULT '0.00'",
                      "discount_type": "TEXT NOT NULL DEFAULT 'amount'",
                      "discount_value": "TEXT NOT NULL DEFAULT '0.00'",
                      "discount_amount": "TEXT NOT NULL DEFAULT '0.00'",
                      "pharmacy_snapshot": "TEXT NOT NULL DEFAULT '{}'",
                      "request_id": "TEXT", "request_payload": "TEXT", "source_draft_id": "TEXT"},
            "sale_items": {"discount_type": "TEXT NOT NULL DEFAULT 'amount'",
                           "discount_value": "TEXT NOT NULL DEFAULT '0.00'",
                           "discount_amount": "TEXT NOT NULL DEFAULT '0.00'",
                           "scheme_buy": "INTEGER NOT NULL DEFAULT 0",
                           "scheme_free": "INTEGER NOT NULL DEFAULT 0",
                           "free_quantity": "INTEGER NOT NULL DEFAULT 0"},
        }
        for table, definitions in additions.items():
            columns = {row["name"] for row in connection.execute(f"PRAGMA table_info({table})")}
            for column, definition in definitions.items():
                if column not in columns:
                    connection.execute(f"ALTER TABLE {table} ADD COLUMN {column} {definition}")
                    if column == "gross_amount":
                        connection.execute("UPDATE sales SET gross_amount = total_amount")
        legacy_suppliers = connection.execute(
            """SELECT user_id, trim(supplier_name) AS name FROM purchases
               WHERE supplier_id IS NULL AND trim(COALESCE(supplier_name, '')) != ''
               GROUP BY user_id, trim(supplier_name) COLLATE NOCASE""").fetchall()
        for legacy in legacy_suppliers:
            supplier = connection.execute('SELECT id FROM suppliers WHERE user_id = ? AND name = ? COLLATE NOCASE',
                                          (legacy['user_id'], legacy['name'])).fetchone()
            supplier_id = supplier['id'] if supplier else str(uuid4())
            if not supplier:
                connection.execute('INSERT INTO suppliers (id, user_id, name, created_at, updated_at) VALUES (?, ?, ?, ?, ?)',
                                   (supplier_id, legacy['user_id'], legacy['name'], utc_now(), utc_now()))
            connection.execute('''UPDATE purchases SET supplier_id = ? WHERE supplier_id IS NULL
                                  AND user_id = ? AND trim(supplier_name) = ? COLLATE NOCASE''',
                               (supplier_id, legacy['user_id'], legacy['name']))
        connection.execute("CREATE UNIQUE INDEX IF NOT EXISTS idx_sale_request ON sales(user_id, request_id) WHERE request_id IS NOT NULL")
        connection.execute("CREATE UNIQUE INDEX IF NOT EXISTS idx_sale_draft ON sales(user_id, source_draft_id) WHERE source_draft_id IS NOT NULL")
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
    name = owned_medicine(connection, medicine_id, user_id)["medicine_name"]
    movement = {
        "id": str(uuid4()), "user_id": user_id, "medicine_id": medicine_id,
        "type": movement_type, "quantity_change": change,
        "reference_id": reference_id, "reference_type": reference_type,
        "notes": notes, "created_at": utc_now(),
        "base_unit": medicine_unit(connection, user_id, name),
    }
    connection.execute(
        """INSERT INTO stock_transactions
           (id, user_id, medicine_id, type, quantity_change, reference_id,
            reference_type, notes, created_at, base_unit)
           VALUES (:id, :user_id, :medicine_id, :type, :quantity_change,
                   :reference_id, :reference_type, :notes, :created_at, :base_unit)""",
        movement,
    )
    return movement


def medicine_unit(connection: sqlite3.Connection, user_id: str, name: str) -> str:
    settings = connection.execute(
        "SELECT base_unit FROM medicine_stock_settings WHERE user_id = ? AND medicine_name = ? COLLATE NOCASE",
        (user_id, name.strip()),
    ).fetchone()
    return settings["base_unit"] if settings else "unit"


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


class SupplierInput(BaseModel):
    id: UUID | None = None
    name: str = Field(min_length=1, max_length=200)
    phone: str = Field(default='', max_length=50)
    address: str = Field(default='', max_length=500)
    registration: str = Field(default='', max_length=150)

    @field_validator('name', 'phone', 'address', 'registration')
    @classmethod
    def trim_details(cls, value: str) -> str:
        return value.strip()

    @model_validator(mode='after')
    def nonblank_name(self):
        if not self.name:
            raise ValueError('Supplier name is required')
        return self


class ExcelMappingInput(BaseModel):
    sheet: str = Field(min_length=1, max_length=100)
    header_row: int | None = Field(default=None, ge=0, le=19)
    data_start_row: int = Field(ge=0, le=20)
    columns: dict[str, int]
    headers: list[str] = Field(default_factory=list, max_length=16384)

    @model_validator(mode='after')
    def validate_mapping(self):
        required = {'medicine_name', 'quantity', 'rate', 'mrp'}
        allowed = required | {'batch_no', 'expiry_date'}
        indices = list(self.columns.values())
        if (not required <= self.columns.keys() or not self.columns.keys() <= allowed
                or len(set(indices)) != len(indices) or any(index < 0 or index >= 16384 for index in indices)
                or self.data_start_row != (self.header_row + 1 if self.header_row is not None else 0)
                or any(len(header) > 1000 for header in self.headers)
                or (self.header_row is not None and any(index >= len(self.headers) for index in indices))):
            raise ValueError('Invalid supplier Excel mapping')
        return self


class PurchaseInput(BaseModel):
    bill_no: str | None = None
    supplier_name: str | None = None
    purchase_date: date | None = None
    notes: str | None = None
    items: list[PurchaseLine] = Field(min_length=1)
    supplier: SupplierInput | None = None
    excel_mapping: ExcelMappingInput | None = None


def save_purchase_supplier(connection: sqlite3.Connection, user_id: str, data: SupplierInput) -> dict:
    if data.id:
        previous = connection.execute('SELECT * FROM suppliers WHERE id = ? AND user_id = ?',
                                      (str(data.id), user_id)).fetchone()
        if previous is None:
            raise HTTPException(404, 'Supplier not found')
        if previous['name'].lower() != data.name.lower():
            raise HTTPException(400, 'Select the matching supplier or enter a new supplier')
    else:
        previous = connection.execute('SELECT * FROM suppliers WHERE user_id = ? AND name = ? COLLATE NOCASE',
                                      (user_id, data.name)).fetchone()
    details = data.model_dump(exclude={'id'})
    if previous and not data.id:
        # A typed existing name should not erase saved contact details by omission.
        for field in ('phone', 'address', 'registration'):
            if not details[field]:
                details[field] = previous[field]
    supplier_id = previous['id'] if previous else str(uuid4())
    stamp = utc_now()
    connection.execute(
        '''INSERT INTO suppliers (id, user_id, name, phone, address, registration, created_at, updated_at)
           VALUES (?, ?, ?, ?, ?, ?, ?, ?)
           ON CONFLICT(id) DO UPDATE SET name=excluded.name, phone=excluded.phone,
             address=excluded.address, registration=excluded.registration, updated_at=excluded.updated_at''',
        (supplier_id, user_id, details['name'], details['phone'], details['address'], details['registration'],
         previous['created_at'] if previous else stamp, stamp))
    return dict(connection.execute('SELECT * FROM suppliers WHERE id = ?', (supplier_id,)).fetchone())


class SaleLine(BaseModel):
    medicine_id: UUID | None = None
    medicine_name: str = Field(min_length=1)
    batch_no: str | None = None
    expiry_date: date | None = None
    quantity: int = Field(gt=0, le=2147483647)
    rate: Decimal = Decimal("0.00")
    mrp: Decimal = Decimal("0.00")
    discount_type: Literal['amount', 'percent'] = 'amount'
    discount_value: Decimal = Decimal('0.00')
    requires_review: bool = False
    scheme_buy: int = Field(default=0, ge=0, le=2147483647)
    scheme_free: int = Field(default=0, ge=0, le=2147483647)

    @model_validator(mode='after')
    def validate_scheme(self):
        if (self.scheme_buy == 0) != (self.scheme_free == 0):
            raise ValueError('Enter both buy and free quantities, or remove the scheme')
        if self.quantity + self.free_quantity > 2147483647:
            raise ValueError('Paid plus free quantity exceeds stock limits')
        return self

    @property
    def free_quantity(self) -> int:
        return self.quantity // self.scheme_buy * self.scheme_free if self.scheme_buy else 0

    @field_validator("rate", "mrp", "discount_value")
    @classmethod
    def validate_money(cls, value: Decimal) -> Decimal:
        return money_amount(value)


class SaleDraftInput(BaseModel):
    bill_no: str | None = None
    customer_name: str | None = None
    sale_date: date | None = None
    notes: str | None = None
    items: list[SaleLine] = Field(min_length=1)
    discount_type: Literal['amount', 'percent'] = 'amount'
    discount_value: Decimal = Decimal('0.00')

    @field_validator('discount_value')
    @classmethod
    def validate_discount(cls, value: Decimal) -> Decimal:
        return money_amount(value)


class SaleInput(SaleDraftInput):
    request_id: UUID | None = None
    draft_id: UUID | None = None
    draft_version: int | None = Field(default=None, ge=1)


class HeldSaleInput(SaleDraftInput):
    version: int = Field(default=0, ge=0)


class PharmacySettingsInput(BaseModel):
    name: str = Field(default='MediWise', min_length=1, max_length=150)
    address: str = Field(default='', max_length=500)
    phone: str = Field(default='', max_length=50)
    email: str = Field(default='', max_length=150)
    registration: str = Field(default='', max_length=150)
    invoice_title: str = Field(default='Sale Bill', min_length=1, max_length=80)
    layout: Literal['portrait', 'landscape'] = 'portrait'
    show_batch: bool = True
    show_expiry: bool = True
    show_mrp: bool = True
    footer: str = Field(default='', max_length=500)

    @field_validator('name', 'invoice_title')
    @classmethod
    def nonblank(cls, value: str) -> str:
        if not value.strip():
            raise ValueError('Required')
        return value.strip()


def discounted(amount: Decimal, kind: str, value: Decimal) -> Decimal:
    if (kind == 'percent' and value > 100) or (kind == 'amount' and value > amount):
        raise HTTPException(400, 'Discount exceeds the item or bill amount')
    return (amount * value / 100 if kind == 'percent' else value).quantize(
        Decimal('0.01'), rounding=ROUND_HALF_UP)


def sale_totals(data: SaleDraftInput) -> dict:
    try:
        gross = money_amount(sum((item.quantity * item.rate for item in data.items), Decimal('0')))
        reductions = [discounted(item.quantity * item.rate, item.discount_type, item.discount_value)
                      for item in data.items]
        item_discount = sum(reductions, Decimal('0'))
        bill_discount = discounted(gross - item_discount, data.discount_type, data.discount_value)
        return {'gross_amount': money_text(gross), 'item_discount_amount': money_text(item_discount),
                'discount_amount': money_text(bill_discount),
                'total_amount': money_text(gross - item_discount - bill_discount),
                'line_discounts': reductions}
    except ValueError as error:
        raise HTTPException(400, str(error)) from error


def pharmacy_details(connection: sqlite3.Connection, user_id: str) -> dict:
    row = connection.execute('SELECT settings_json FROM pharmacy_settings WHERE user_id = ?', (user_id,)).fetchone()
    return json.loads(row['settings_json']) if row else PharmacySettingsInput().model_dump()


class AdjustmentInput(BaseModel):
    medicine_id: UUID
    quantity_change: int = Field(ge=-2147483648, le=2147483647)
    notes: str | None = None


class StockSettingsInput(BaseModel):
    medicine_ids: list[UUID] = Field(min_length=1, max_length=10000)
    base_unit: Literal['unit', 'tablet', 'capsule', 'bottle', 'tube', 'sachet', 'ampoule', 'vial'] | None = None
    units_per_strip: int | None = Field(default=None, ge=1, le=1000000)
    strips_per_box: int | None = Field(default=None, ge=1, le=1000000)
    low_stock_threshold: int | None = Field(default=None, ge=0, le=2147483647)
    reorder_target: int | None = Field(default=None, ge=1, le=2147483647)
    near_expiry_days: int | None = Field(default=None, ge=0, le=3650)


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


@app.put('/pharmacy-settings')
def save_pharmacy_settings(data: PharmacySettingsInput):
    with closing(connect()) as connection, connection:
        user_id = owner_id(connection)
        settings = data.model_dump()
        connection.execute(
            '''INSERT INTO pharmacy_settings (user_id, settings_json, updated_at) VALUES (?, ?, ?)
               ON CONFLICT(user_id) DO UPDATE SET settings_json=excluded.settings_json, updated_at=excluded.updated_at''',
            (user_id, json.dumps(settings), utc_now()))
        queue_change(connection, 'update', user_id, {'pharmacy_settings': settings})
    return settings


@app.put('/sales/drafts/{draft_id}')
def hold_sale(draft_id: UUID, data: HeldSaleInput):
    totals = sale_totals(data)
    key = str(draft_id)
    with closing(connect()) as connection, connection:
        connection.execute('BEGIN IMMEDIATE')
        user_id = owner_id(connection)
        if connection.execute('SELECT 1 FROM sales WHERE user_id = ? AND (request_id = ? OR source_draft_id = ?)',
                              (user_id, key, key)).fetchone():
            raise HTTPException(409, 'This bill has already been saved as a sale')
        previous = connection.execute('SELECT * FROM sale_drafts WHERE id = ? AND user_id = ?', (key, user_id)).fetchone()
        payload = data.model_dump(mode='json', exclude={'version'})
        if (previous and data.version == previous['version'] - 1
                and json.loads(previous['payload_json']) == payload):
            return {'id': key, 'version': previous['version'], 'total_amount': totals['total_amount']}
        if data.version != (previous['version'] if previous else 0):
            raise HTTPException(409, 'Held bill changed or was removed; reopen it before continuing')
        version = data.version + 1
        connection.execute(
            '''INSERT INTO sale_drafts (id, user_id, payload_json, version, updated_at) VALUES (?, ?, ?, ?, ?)
               ON CONFLICT(id) DO UPDATE SET payload_json=excluded.payload_json,
               version=excluded.version, updated_at=excluded.updated_at WHERE sale_drafts.user_id=excluded.user_id''',
            (key, user_id, json.dumps(payload), version, utc_now()))
        if connection.execute('SELECT changes()').fetchone()[0] != 1:
            raise HTTPException(409, 'Held bill is unavailable')
    return {'id': key, 'version': version, 'total_amount': totals['total_amount']}


@app.delete('/sales/drafts/{draft_id}', status_code=204)
def delete_held_sale(draft_id: UUID, version: int):
    with closing(connect()) as connection, connection:
        connection.execute('DELETE FROM sale_drafts WHERE id = ? AND user_id = ? AND version = ?',
                           (str(draft_id), owner_id(connection), version))
        if connection.execute('SELECT changes()').fetchone()[0] != 1:
            raise HTTPException(409, 'Held bill changed or was removed; refresh the list')


def sale_number(connection: sqlite3.Connection, user_id: str, manual: str | None) -> str:
    def exists(number):
        return connection.execute('SELECT 1 FROM sales WHERE user_id = ? AND trim(bill_no) = ? COLLATE NOCASE',
                                  (user_id, number)).fetchone() is not None
    if manual and manual.strip():
        number = manual.strip()
        if exists(number):
            raise HTTPException(400, 'Sale bill number already exists')
        return number
    row = connection.execute('SELECT last_value FROM sale_number_sequences WHERE user_id = ?', (user_id,)).fetchone()
    number = (row['last_value'] if row else 0) + 1
    while exists(f'SAL-{number:06d}'):
        number += 1
    connection.execute('''INSERT INTO sale_number_sequences (user_id, last_value) VALUES (?, ?)
                          ON CONFLICT(user_id) DO UPDATE SET last_value=excluded.last_value''', (user_id, number))
    return f'SAL-{number:06d}'


@app.put("/stock/settings")
def update_stock_settings(data: StockSettingsInput):
    fields = data.model_fields_set - {"medicine_ids"}
    if not fields:
        raise HTTPException(400, "Choose settings to update")
    required = {"base_unit", "units_per_strip", "strips_per_box", "near_expiry_days"}
    if any(getattr(data, field) is None for field in fields & required):
        raise HTTPException(400, "Unit sizes and expiry days cannot be empty")
    with closing(connect()) as connection, connection:
        connection.execute("BEGIN IMMEDIATE")
        user_id = owner_id(connection)
        products = {}
        for key in data.medicine_ids:
            row = owned_medicine(connection, str(key), user_id)
            name = row["medicine_name"].strip()
            products[name.lower()] = (name, row["id"])
        updated = []
        for name, representative_id in sorted(products.values()):
            previous = connection.execute(
                "SELECT * FROM medicine_stock_settings WHERE user_id = ? AND medicine_name = ? COLLATE NOCASE",
                (user_id, name),
            ).fetchone()
            settings = dict(previous) if previous else {
                "user_id": user_id, "medicine_name": name, "base_unit": "unit",
                "units_per_strip": 1, "strips_per_box": 1, "low_stock_threshold": None,
                "reorder_target": None, "near_expiry_days": 90,
            }
            # Renaming an established base unit would reinterpret stock and old bills.
            if ("base_unit" in fields and settings["base_unit"] not in ("unit", data.base_unit)):
                occupied = connection.execute(
                    """SELECT 1 FROM medicines WHERE user_id = ?
                       AND trim(medicine_name) = ? COLLATE NOCASE AND quantity != 0
                       UNION ALL SELECT 1 FROM sale_items i JOIN sales s ON s.id = i.sale_id
                       WHERE s.user_id = ? AND trim(i.medicine_name) = ? COLLATE NOCASE
                       UNION ALL SELECT 1 FROM purchase_items i JOIN purchases p ON p.id = i.purchase_id
                       WHERE p.user_id = ? AND trim(i.medicine_name) = ? COLLATE NOCASE LIMIT 1""",
                    (user_id, name, user_id, name, user_id, name),
                ).fetchone()
                if occupied:
                    raise HTTPException(400, f"Cannot change the base unit of stocked or billed medicine {name}")
            settings.update({field: getattr(data, field) for field in fields})
            if settings["units_per_strip"] * settings["strips_per_box"] > 2147483647:
                raise HTTPException(400, f"Box size is too large for {name}")
            threshold, target = settings["low_stock_threshold"], settings["reorder_target"]
            if threshold is not None and target is not None and target <= threshold:
                raise HTTPException(400, f"Reorder target must exceed the low-stock threshold for {name}")
            settings["updated_at"] = utc_now()
            connection.execute(
                """INSERT INTO medicine_stock_settings
                   (user_id, medicine_name, base_unit, units_per_strip, strips_per_box,
                    low_stock_threshold, reorder_target, near_expiry_days, updated_at)
                   VALUES (:user_id, :medicine_name, :base_unit, :units_per_strip, :strips_per_box,
                           :low_stock_threshold, :reorder_target, :near_expiry_days, :updated_at)
                   ON CONFLICT(user_id, medicine_name) DO UPDATE SET
                       base_unit = excluded.base_unit, units_per_strip = excluded.units_per_strip,
                       strips_per_box = excluded.strips_per_box,
                       low_stock_threshold = excluded.low_stock_threshold,
                       reorder_target = excluded.reorder_target,
                       near_expiry_days = excluded.near_expiry_days, updated_at = excluded.updated_at""",
                settings,
            )
            queue_change(connection, "update", representative_id, {"medicine_stock_settings": settings})
            updated.append(settings)
    return {"updated": updated}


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
def list_sales(customer_name: str = "", limit: int = 0):
    if limit < 0:
        raise HTTPException(400, "Limit cannot be negative")
    with closing(connect()) as connection:
        if customer_name.strip():
            return [dict(row) for row in connection.execute(
                """SELECT * FROM sales WHERE user_id = ?
                   AND lower(trim(customer_name)) = lower(?)
                   ORDER BY created_at DESC, rowid DESC LIMIT ?""",
                (owner_id(connection), customer_name.strip(), limit or -1),
            )]
        return [dict(row) for row in connection.execute(
            "SELECT * FROM sales WHERE user_id = ? ORDER BY created_at DESC, rowid DESC LIMIT ?",
            (owner_id(connection), limit or -1),
        )]


@app.get("/sales/customers")
def list_sale_customers(search: str = ""):
    query = search.strip().lower()
    if not query:
        return []
    pattern = query.replace("\\", "\\\\").replace("%", "\\%").replace("_", "\\_") + "%"
    with closing(connect()) as connection:
        return [dict(row) for row in connection.execute(
            """SELECT MAX(trim(customer_name)) AS name, COUNT(*) AS bill_count
               FROM sales WHERE user_id = ? AND trim(customer_name) != ''
               AND lower(trim(customer_name)) LIKE ? ESCAPE '\\'
               GROUP BY lower(trim(customer_name))
               ORDER BY MAX(created_at) DESC LIMIT 20""",
            (owner_id(connection), pattern),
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
        supplier_input = data.supplier
        if supplier_input is None and data.supplier_name and data.supplier_name.strip():
            supplier_input = SupplierInput(name=data.supplier_name)
        if data.excel_mapping is not None and supplier_input is None:
            raise HTTPException(400, 'Choose or enter a supplier before saving an Excel mapping')
        supplier = save_purchase_supplier(connection, user_id, supplier_input) if supplier_input else None
        total = money_amount(sum((item.quantity * item.rate for item in data.items), Decimal("0")))
        connection.execute(
            """INSERT INTO purchases
               (id, user_id, bill_no, supplier_name, purchase_date, total_amount, notes, created_at,
                supplier_id, supplier_snapshot)
               VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?)""",
            (purchase_id, user_id, data.bill_no, supplier['name'] if supplier else data.supplier_name, date_text,
             money_text(total), data.notes, stamp, supplier['id'] if supplier else None,
             json.dumps(supplier) if supplier else '{}'),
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
                "base_unit": medicine_unit(connection, user_id, name),
                "mrp": money_text(item.mrp),
                "total": money_text(money_amount(item.quantity * item.rate)),
            }
            connection.execute(
                """INSERT INTO purchase_items
                   (id, purchase_id, medicine_id, medicine_name, batch_no,
                    expiry_date, quantity, rate, mrp, total, base_unit)
                   VALUES (:id, :purchase_id, :medicine_id, :medicine_name,
                           :batch_no, :expiry_date, :quantity, :rate, :mrp, :total, :base_unit)""",
                line,
            )
            rows.append(line)
            movements.append(stock_movement(
                connection, user_id, medicine_id, "purchase", item.quantity,
                purchase_id, "purchase", f"Purchase bill {data.bill_no or purchase_id}",
            ))
        if data.excel_mapping is not None:
            connection.execute(
                '''INSERT INTO supplier_excel_mappings (supplier_id, mapping_json, updated_at) VALUES (?, ?, ?)
                   ON CONFLICT(supplier_id) DO UPDATE SET mapping_json=excluded.mapping_json, updated_at=excluded.updated_at''',
                (supplier['id'], data.excel_mapping.model_dump_json(), stamp))
        header = dict(connection.execute(
            "SELECT * FROM purchases WHERE id = ?", (purchase_id,)
        ).fetchone())
        queue_change(connection, "create", purchase_id, {
            "purchase": header, "items": rows, "medicines": medicines,
            "stock_transactions": movements,
            "supplier": supplier,
            "supplier_excel_mapping": data.excel_mapping.model_dump(mode='json') if data.excel_mapping else None,
        })
    return {**header, "items": rows}


@app.post("/sales", status_code=201)
def create_sale(data: SaleInput):
    sale_id = str(uuid4())
    stamp = utc_now()
    date_text = (data.sale_date or date.today()).isoformat()
    totals = sale_totals(data)
    request_payload = json.dumps(data.model_dump(mode='json', exclude={'request_id'}), sort_keys=True)
    with closing(connect()) as connection, connection:
        connection.execute("BEGIN IMMEDIATE")
        user_id = owner_id(connection)
        if data.request_id:
            previous = connection.execute('SELECT * FROM sales WHERE user_id = ? AND request_id = ?',
                                           (user_id, str(data.request_id))).fetchone()
            if previous:
                if previous['request_payload'] != request_payload:
                    raise HTTPException(409, 'This save request already posted a different bill; reopen saved sales')
                rows = connection.execute('SELECT * FROM sale_items WHERE sale_id = ? ORDER BY rowid', (previous['id'],)).fetchall()
                return {**dict(previous), 'items': [dict(row) for row in rows]}
        if data.draft_id:
            draft = connection.execute('SELECT * FROM sale_drafts WHERE id = ? AND user_id = ?',
                                        (str(data.draft_id), user_id)).fetchone()
            if draft is None or data.draft_version != draft['version']:
                raise HTTPException(409, 'Held bill changed, was removed, or was already sold; refresh held bills')
        number = sale_number(connection, user_id, data.bill_no)
        connection.execute(
            """INSERT INTO sales
               (id, user_id, bill_no, customer_name, sale_date, total_amount, notes, created_at,
                gross_amount, item_discount_amount, discount_type, discount_value, discount_amount,
                pharmacy_snapshot, request_id, request_payload, source_draft_id)
               VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?)""",
            (sale_id, user_id, number, data.customer_name, date_text, totals['total_amount'], data.notes, stamp,
             totals['gross_amount'], totals['item_discount_amount'], data.discount_type,
             money_text(data.discount_value), totals['discount_amount'], json.dumps(pharmacy_details(connection, user_id)),
             str(data.request_id) if data.request_id else None, request_payload,
             str(data.draft_id) if data.draft_id else None),
        )
        rows, medicines, movements = [], [], []
        for index, item in enumerate(data.items):
            if item.requires_review:
                raise HTTPException(400, f'Review {item.medicine_name} before saving')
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
                stock_quantity = item.quantity + item.free_quantity
                medicines.append(set_quantity(connection, current, -stock_quantity))
                movements.append(stock_movement(
                    connection, user_id, medicine_id, "sale", -stock_quantity,
                    sale_id, "sale", f"Sale bill {number}" + (
                        f" (Paid {item.quantity}, free {item.free_quantity})" if item.free_quantity else ''),
                ))
            line = {
                "id": str(uuid4()), "sale_id": sale_id, "medicine_id": medicine_id,
                "medicine_name": name, "batch_no": batch, "expiry_date": expiry,
                "quantity": item.quantity, "rate": money_text(item.rate),
                "base_unit": medicine_unit(connection, user_id, name),
                "mrp": mrp, "total": money_text(item.quantity * item.rate - totals['line_discounts'][index]),
                "discount_type": item.discount_type, "discount_value": money_text(item.discount_value),
                "discount_amount": money_text(totals['line_discounts'][index]),
                "scheme_buy": item.scheme_buy, "scheme_free": item.scheme_free,
                "free_quantity": item.free_quantity,
            }
            connection.execute(
                """INSERT INTO sale_items
                   (id, sale_id, medicine_id, medicine_name, batch_no,
                    expiry_date, quantity, rate, mrp, total, base_unit, discount_type, discount_value, discount_amount,
                    scheme_buy, scheme_free, free_quantity)
                   VALUES (:id, :sale_id, :medicine_id, :medicine_name,
                           :batch_no, :expiry_date, :quantity, :rate, :mrp, :total, :base_unit,
                           :discount_type, :discount_value, :discount_amount, :scheme_buy, :scheme_free, :free_quantity)""",
                line,
            )
            rows.append(line)
        if data.draft_id:
            connection.execute('DELETE FROM sale_drafts WHERE id = ? AND user_id = ?', (str(data.draft_id), user_id))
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


