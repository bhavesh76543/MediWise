-- SQLite counterpart of the nine public tables in the Mediwise Supabase project.
-- UUIDs use canonical lowercase TEXT; dates use YYYY-MM-DD TEXT; timestamps
-- use UTC ISO 8601 TEXT. Store NUMERIC(12,2) as decimal TEXT, never float.
-- The application must validate these values before writing or syncing.
-- Supabase's auth.users is outside public; user IDs remain TEXT here.
-- Authentication and ownership checks must be handled by the desktop app.
-- Run PRAGMA foreign_keys = ON for every SQLite connection, not just setup.

PRAGMA foreign_keys = ON;

CREATE TABLE IF NOT EXISTS profiles (
    id TEXT PRIMARY KEY,
    name TEXT,
    phone TEXT,
    role TEXT DEFAULT 'owner',
    created_at TEXT DEFAULT (strftime('%Y-%m-%dT%H:%M:%f', 'now') || '000Z')
);

CREATE TABLE IF NOT EXISTS medicines (
    id TEXT PRIMARY KEY,
    user_id TEXT NOT NULL,
    medicine_name TEXT NOT NULL,
    mrp TEXT NOT NULL DEFAULT '0.00',
    rate TEXT NOT NULL DEFAULT '0.00',
    batch_no TEXT,
    expiry_date TEXT,
    quantity INTEGER NOT NULL DEFAULT 0 CHECK (quantity BETWEEN -2147483648 AND 2147483647),
    created_at TEXT DEFAULT (strftime('%Y-%m-%dT%H:%M:%f', 'now') || '000Z'),
    updated_at TEXT DEFAULT (strftime('%Y-%m-%dT%H:%M:%f', 'now') || '000Z')
);

CREATE INDEX IF NOT EXISTS idx_medicines_user_id ON medicines(user_id);
CREATE INDEX IF NOT EXISTS idx_medicines_name ON medicines(medicine_name);
CREATE INDEX IF NOT EXISTS idx_medicines_batch ON medicines(batch_no);

CREATE TRIGGER IF NOT EXISTS set_medicines_updated_at
AFTER UPDATE ON medicines
FOR EACH ROW WHEN NEW.updated_at = OLD.updated_at
BEGIN
    UPDATE medicines
    SET updated_at = strftime('%Y-%m-%dT%H:%M:%f', 'now') || '000Z'
    WHERE id = NEW.id;
END;

CREATE TABLE IF NOT EXISTS purchases (
    id TEXT PRIMARY KEY,
    user_id TEXT NOT NULL,
    bill_no TEXT,
    supplier_name TEXT,
    purchase_date TEXT NOT NULL DEFAULT CURRENT_DATE,
    total_amount TEXT NOT NULL DEFAULT '0.00',
    notes TEXT,
    created_at TEXT DEFAULT (strftime('%Y-%m-%dT%H:%M:%f', 'now') || '000Z')
);

CREATE INDEX IF NOT EXISTS idx_purchases_user_id ON purchases(user_id);

CREATE TABLE IF NOT EXISTS purchase_items (
    id TEXT PRIMARY KEY,
    purchase_id TEXT NOT NULL REFERENCES purchases(id) ON DELETE CASCADE,
    medicine_id TEXT REFERENCES medicines(id) ON DELETE SET NULL,
    medicine_name TEXT NOT NULL,
    batch_no TEXT,
    expiry_date TEXT,
    quantity INTEGER NOT NULL CHECK (quantity BETWEEN -2147483648 AND 2147483647),
    rate TEXT NOT NULL DEFAULT '0.00',
    mrp TEXT NOT NULL DEFAULT '0.00',
    total TEXT NOT NULL DEFAULT '0.00'
);

CREATE TABLE IF NOT EXISTS sales (
    id TEXT PRIMARY KEY,
    user_id TEXT NOT NULL,
    bill_no TEXT,
    customer_name TEXT,
    sale_date TEXT NOT NULL DEFAULT CURRENT_DATE,
    total_amount TEXT NOT NULL DEFAULT '0.00',
    notes TEXT,
    created_at TEXT DEFAULT (strftime('%Y-%m-%dT%H:%M:%f', 'now') || '000Z')
);

CREATE INDEX IF NOT EXISTS idx_sales_user_id ON sales(user_id);

CREATE TABLE IF NOT EXISTS sale_items (
    id TEXT PRIMARY KEY,
    sale_id TEXT NOT NULL REFERENCES sales(id) ON DELETE CASCADE,
    medicine_id TEXT REFERENCES medicines(id) ON DELETE SET NULL,
    medicine_name TEXT NOT NULL,
    batch_no TEXT,
    expiry_date TEXT,
    quantity INTEGER NOT NULL CHECK (quantity BETWEEN -2147483648 AND 2147483647),
    rate TEXT NOT NULL DEFAULT '0.00',
    mrp TEXT NOT NULL DEFAULT '0.00',
    total TEXT NOT NULL DEFAULT '0.00'
);

CREATE TABLE IF NOT EXISTS stock_exchanges (
    id TEXT PRIMARY KEY,
    user_id TEXT NOT NULL,
    exchange_type TEXT NOT NULL CHECK (exchange_type IN ('in', 'out')),
    party_name TEXT,
    exchange_date TEXT NOT NULL DEFAULT CURRENT_DATE,
    total_amount TEXT NOT NULL DEFAULT '0.00',
    notes TEXT,
    created_at TEXT DEFAULT (strftime('%Y-%m-%dT%H:%M:%f', 'now') || '000Z')
);

CREATE INDEX IF NOT EXISTS idx_stock_exchanges_user_id ON stock_exchanges(user_id);

CREATE TABLE IF NOT EXISTS stock_exchange_items (
    id TEXT PRIMARY KEY,
    stock_exchange_id TEXT NOT NULL REFERENCES stock_exchanges(id) ON DELETE CASCADE,
    medicine_id TEXT REFERENCES medicines(id) ON DELETE SET NULL,
    medicine_name TEXT NOT NULL,
    batch_no TEXT,
    expiry_date TEXT,
    quantity INTEGER NOT NULL CHECK (quantity BETWEEN -2147483648 AND 2147483647),
    rate TEXT NOT NULL DEFAULT '0.00',
    mrp TEXT NOT NULL DEFAULT '0.00',
    total TEXT NOT NULL DEFAULT '0.00'
);

CREATE TABLE IF NOT EXISTS stock_transactions (
    id TEXT PRIMARY KEY,
    user_id TEXT NOT NULL,
    medicine_id TEXT REFERENCES medicines(id) ON DELETE SET NULL,
    type TEXT NOT NULL CHECK (type IN (
        'purchase', 'sale', 'adjustment', 'exchange_in', 'exchange_out'
    )),
    quantity_change INTEGER NOT NULL CHECK (quantity_change BETWEEN -2147483648 AND 2147483647),
    reference_id TEXT,
    reference_type TEXT,
    notes TEXT,
    created_at TEXT DEFAULT (strftime('%Y-%m-%dT%H:%M:%f', 'now') || '000Z')
);

CREATE INDEX IF NOT EXISTS idx_stock_transactions_user_id ON stock_transactions(user_id);
