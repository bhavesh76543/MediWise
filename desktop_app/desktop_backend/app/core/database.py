import os
import sqlite3
from contextlib import closing, contextmanager
from pathlib import Path
from uuid import uuid4


def database_path() -> Path:
    override = os.getenv("MEDIWISE_DESKTOP_DB")
    if override:
        return Path(override).expanduser().resolve()
    base = Path(os.getenv("LOCALAPPDATA", Path.home()))
    return base / "MediWise" / "desktop" / "mediwise.sqlite3"


SCHEMA = """
CREATE TABLE IF NOT EXISTS local_auth_users (
    id TEXT PRIMARY KEY, created_at TEXT DEFAULT CURRENT_TIMESTAMP
);
CREATE TABLE IF NOT EXISTS profiles (
    id TEXT PRIMARY KEY REFERENCES local_auth_users(id) ON DELETE CASCADE,
    name TEXT, phone TEXT, role TEXT DEFAULT 'owner', created_at TEXT DEFAULT CURRENT_TIMESTAMP
);
CREATE TABLE IF NOT EXISTS medicines (
    id TEXT PRIMARY KEY, user_id TEXT NOT NULL REFERENCES local_auth_users(id) ON DELETE CASCADE,
    medicine_name TEXT NOT NULL, mrp TEXT NOT NULL DEFAULT '0.00', rate TEXT NOT NULL DEFAULT '0.00',
    batch_no TEXT, expiry_date TEXT, quantity INTEGER NOT NULL DEFAULT 0 CHECK(quantity >= 0),
    created_at TEXT DEFAULT CURRENT_TIMESTAMP, updated_at TEXT DEFAULT CURRENT_TIMESTAMP
);
CREATE INDEX IF NOT EXISTS idx_medicines_user_id ON medicines(user_id);
CREATE INDEX IF NOT EXISTS idx_medicines_name ON medicines(medicine_name);
CREATE INDEX IF NOT EXISTS idx_medicines_batch ON medicines(batch_no);
CREATE TRIGGER IF NOT EXISTS set_medicines_updated_at AFTER UPDATE ON medicines
BEGIN UPDATE medicines SET updated_at = CURRENT_TIMESTAMP WHERE id = NEW.id; END;
CREATE TABLE IF NOT EXISTS purchases (
    id TEXT PRIMARY KEY, user_id TEXT NOT NULL REFERENCES local_auth_users(id) ON DELETE CASCADE,
    bill_no TEXT, supplier_name TEXT, purchase_date TEXT NOT NULL DEFAULT CURRENT_DATE,
    total_amount TEXT NOT NULL DEFAULT '0.00', notes TEXT, created_at TEXT DEFAULT CURRENT_TIMESTAMP
);
CREATE INDEX IF NOT EXISTS idx_purchases_user_id ON purchases(user_id);
CREATE TABLE IF NOT EXISTS purchase_items (
    id TEXT PRIMARY KEY, purchase_id TEXT NOT NULL REFERENCES purchases(id) ON DELETE CASCADE,
    medicine_id TEXT REFERENCES medicines(id) ON DELETE SET NULL, medicine_name TEXT NOT NULL,
    batch_no TEXT, expiry_date TEXT, quantity INTEGER NOT NULL, rate TEXT NOT NULL DEFAULT '0.00',
    mrp TEXT NOT NULL DEFAULT '0.00', total TEXT NOT NULL DEFAULT '0.00'
);
CREATE TABLE IF NOT EXISTS sales (
    id TEXT PRIMARY KEY, user_id TEXT NOT NULL REFERENCES local_auth_users(id) ON DELETE CASCADE,
    bill_no TEXT, customer_name TEXT, sale_date TEXT NOT NULL DEFAULT CURRENT_DATE,
    total_amount TEXT NOT NULL DEFAULT '0.00', notes TEXT, created_at TEXT DEFAULT CURRENT_TIMESTAMP
);
CREATE INDEX IF NOT EXISTS idx_sales_user_id ON sales(user_id);
CREATE TABLE IF NOT EXISTS sale_items (
    id TEXT PRIMARY KEY, sale_id TEXT NOT NULL REFERENCES sales(id) ON DELETE CASCADE,
    medicine_id TEXT REFERENCES medicines(id) ON DELETE SET NULL, medicine_name TEXT NOT NULL,
    batch_no TEXT, expiry_date TEXT, quantity INTEGER NOT NULL, rate TEXT NOT NULL DEFAULT '0.00',
    mrp TEXT NOT NULL DEFAULT '0.00', total TEXT NOT NULL DEFAULT '0.00'
);
CREATE TABLE IF NOT EXISTS stock_exchanges (
    id TEXT PRIMARY KEY, user_id TEXT NOT NULL REFERENCES local_auth_users(id) ON DELETE CASCADE,
    exchange_type TEXT NOT NULL CHECK(exchange_type IN ('in','out')), party_name TEXT,
    exchange_date TEXT NOT NULL DEFAULT CURRENT_DATE, total_amount TEXT NOT NULL DEFAULT '0.00',
    notes TEXT, created_at TEXT DEFAULT CURRENT_TIMESTAMP
);
CREATE INDEX IF NOT EXISTS idx_stock_exchanges_user_id ON stock_exchanges(user_id);
CREATE TABLE IF NOT EXISTS stock_exchange_items (
    id TEXT PRIMARY KEY, stock_exchange_id TEXT NOT NULL REFERENCES stock_exchanges(id) ON DELETE CASCADE,
    medicine_id TEXT REFERENCES medicines(id) ON DELETE SET NULL, medicine_name TEXT NOT NULL,
    batch_no TEXT, expiry_date TEXT, quantity INTEGER NOT NULL, rate TEXT NOT NULL DEFAULT '0.00',
    mrp TEXT NOT NULL DEFAULT '0.00', total TEXT NOT NULL DEFAULT '0.00'
);
CREATE TABLE IF NOT EXISTS stock_transactions (
    id TEXT PRIMARY KEY, user_id TEXT NOT NULL REFERENCES local_auth_users(id) ON DELETE CASCADE,
    medicine_id TEXT REFERENCES medicines(id) ON DELETE SET NULL,
    type TEXT NOT NULL CHECK(type IN ('purchase','sale','adjustment','exchange_in','exchange_out')),
    quantity_change INTEGER NOT NULL, reference_id TEXT, reference_type TEXT, notes TEXT,
    created_at TEXT DEFAULT CURRENT_TIMESTAMP
);
CREATE INDEX IF NOT EXISTS idx_stock_transactions_user_id ON stock_transactions(user_id);
CREATE TABLE IF NOT EXISTS settings (key TEXT PRIMARY KEY, value TEXT NOT NULL);
CREATE TABLE IF NOT EXISTS sync_outbox (
    sequence INTEGER PRIMARY KEY AUTOINCREMENT, operation_id TEXT NOT NULL UNIQUE,
    device_id TEXT NOT NULL, operation_type TEXT NOT NULL, request_hash TEXT NOT NULL,
    payload_json TEXT NOT NULL, response_json TEXT NOT NULL, status TEXT NOT NULL DEFAULT 'pending',
    created_at TEXT NOT NULL DEFAULT CURRENT_TIMESTAMP
);
CREATE TABLE IF NOT EXISTS local_record_state (
    table_name TEXT NOT NULL, record_id TEXT NOT NULL, data_json TEXT NOT NULL,
    PRIMARY KEY(table_name, record_id)
);
PRAGMA user_version = 2;
"""


def connect() -> sqlite3.Connection:
    path = database_path()
    path.parent.mkdir(parents=True, exist_ok=True)
    db = sqlite3.connect(path, timeout=10)
    db.row_factory = sqlite3.Row
    db.execute("PRAGMA foreign_keys = ON")
    db.execute("PRAGMA busy_timeout = 10000")
    return db


def initialize() -> None:
    with closing(connect()) as db:
        with db:
            db.executescript(SCHEMA)
            if not db.execute("SELECT 1 FROM local_auth_users LIMIT 1").fetchone():
                user_id = str(uuid4())
                db.execute("INSERT INTO local_auth_users(id) VALUES (?)", (user_id,))
                db.execute("INSERT INTO profiles(id, role) VALUES (?, 'owner')", (user_id,))


@contextmanager
def transaction():
    db = connect()
    try:
        db.execute("BEGIN IMMEDIATE")
        yield db
        db.commit()
    except Exception:
        db.rollback()
        raise
    finally:
        db.close()


def owner_id(db: sqlite3.Connection) -> str:
    row = db.execute("SELECT id FROM local_auth_users ORDER BY created_at LIMIT 1").fetchone()
    if row is None:
        raise RuntimeError("Desktop database has no local owner")
    return row["id"]
