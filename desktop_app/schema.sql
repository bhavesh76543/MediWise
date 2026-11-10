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

-- Desktop-only product settings shared by all batches; cloud sync needs a
-- matching settings contract before these records can be synchronized.
CREATE TABLE IF NOT EXISTS medicine_stock_settings (
    user_id TEXT NOT NULL,
    medicine_name TEXT NOT NULL COLLATE NOCASE,
    base_unit TEXT NOT NULL DEFAULT 'unit'
        CHECK (base_unit IN ('unit', 'tablet', 'capsule', 'bottle', 'tube', 'sachet', 'ampoule', 'vial')),
    units_per_strip INTEGER NOT NULL DEFAULT 1 CHECK (units_per_strip BETWEEN 1 AND 1000000),
    strips_per_box INTEGER NOT NULL DEFAULT 1 CHECK (strips_per_box BETWEEN 1 AND 1000000),
    low_stock_threshold INTEGER CHECK (low_stock_threshold BETWEEN 0 AND 2147483647),
    reorder_target INTEGER CHECK (reorder_target BETWEEN 1 AND 2147483647),
    near_expiry_days INTEGER NOT NULL DEFAULT 90 CHECK (near_expiry_days BETWEEN 0 AND 3650),
    updated_at TEXT NOT NULL,
    PRIMARY KEY (user_id, medicine_name),
    CHECK (units_per_strip * strips_per_box <= 2147483647),
    CHECK (reorder_target IS NULL OR low_stock_threshold IS NULL OR reorder_target > low_stock_threshold)
);

CREATE TRIGGER IF NOT EXISTS set_medicines_updated_at
AFTER UPDATE ON medicines
FOR EACH ROW WHEN NEW.updated_at = OLD.updated_at
BEGIN
    UPDATE medicines
    SET updated_at = strftime('%Y-%m-%dT%H:%M:%f', 'now') || '000Z'
    WHERE id = NEW.id;
END;

CREATE TABLE IF NOT EXISTS suppliers (
    id TEXT PRIMARY KEY,
    user_id TEXT NOT NULL,
    name TEXT NOT NULL COLLATE NOCASE,
    phone TEXT NOT NULL DEFAULT '',
    address TEXT NOT NULL DEFAULT '',
    registration TEXT NOT NULL DEFAULT '',
    created_at TEXT NOT NULL,
    updated_at TEXT NOT NULL,
    UNIQUE (user_id, name)
);

CREATE TABLE IF NOT EXISTS supplier_excel_mappings (
    supplier_id TEXT PRIMARY KEY REFERENCES suppliers(id) ON DELETE CASCADE,
    mapping_json TEXT NOT NULL,
    updated_at TEXT NOT NULL
);

CREATE TABLE IF NOT EXISTS purchases (
    id TEXT PRIMARY KEY,
    user_id TEXT NOT NULL,
    bill_no TEXT,
    supplier_name TEXT,
    supplier_id TEXT REFERENCES suppliers(id) ON DELETE SET NULL,
    supplier_snapshot TEXT NOT NULL DEFAULT '{}',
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
    base_unit TEXT NOT NULL DEFAULT 'unit',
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
    gross_amount TEXT NOT NULL DEFAULT '0.00',
    item_discount_amount TEXT NOT NULL DEFAULT '0.00',
    discount_type TEXT NOT NULL DEFAULT 'amount',
    discount_value TEXT NOT NULL DEFAULT '0.00',
    discount_amount TEXT NOT NULL DEFAULT '0.00',
    pharmacy_snapshot TEXT NOT NULL DEFAULT '{}',
    request_id TEXT,
    request_payload TEXT,
    source_draft_id TEXT,
    notes TEXT,
    created_at TEXT DEFAULT (strftime('%Y-%m-%dT%H:%M:%f', 'now') || '000Z')
);

CREATE INDEX IF NOT EXISTS idx_sales_user_id ON sales(user_id);
CREATE INDEX IF NOT EXISTS idx_sales_date ON sales(user_id, sale_date);

CREATE TABLE IF NOT EXISTS sale_items (
    id TEXT PRIMARY KEY,
    sale_id TEXT NOT NULL REFERENCES sales(id) ON DELETE CASCADE,
    medicine_id TEXT REFERENCES medicines(id) ON DELETE SET NULL,
    medicine_name TEXT NOT NULL,
    batch_no TEXT,
    expiry_date TEXT,
    quantity INTEGER NOT NULL CHECK (quantity BETWEEN -2147483648 AND 2147483647),
    base_unit TEXT NOT NULL DEFAULT 'unit',
    rate TEXT NOT NULL DEFAULT '0.00',
    mrp TEXT NOT NULL DEFAULT '0.00',
    discount_type TEXT NOT NULL DEFAULT 'amount',
    discount_value TEXT NOT NULL DEFAULT '0.00',
    discount_amount TEXT NOT NULL DEFAULT '0.00',
    scheme_buy INTEGER NOT NULL DEFAULT 0,
    scheme_free INTEGER NOT NULL DEFAULT 0,
    free_quantity INTEGER NOT NULL DEFAULT 0,
    total TEXT NOT NULL DEFAULT '0.00'
);

CREATE TABLE IF NOT EXISTS sale_drafts (
    id TEXT PRIMARY KEY,
    user_id TEXT NOT NULL,
    payload_json TEXT NOT NULL,
    version INTEGER NOT NULL DEFAULT 1,
    updated_at TEXT NOT NULL
);
CREATE INDEX IF NOT EXISTS idx_sale_drafts_user ON sale_drafts(user_id, updated_at);

CREATE TABLE IF NOT EXISTS sale_number_sequences (
    user_id TEXT PRIMARY KEY,
    last_value INTEGER NOT NULL DEFAULT 0
);

CREATE TABLE IF NOT EXISTS pharmacy_settings (
    user_id TEXT PRIMARY KEY,
    settings_json TEXT NOT NULL,
    updated_at TEXT NOT NULL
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
    base_unit TEXT NOT NULL DEFAULT 'unit',
    reference_id TEXT,
    reference_type TEXT,
    notes TEXT,
    created_at TEXT DEFAULT (strftime('%Y-%m-%dT%H:%M:%f', 'now') || '000Z')
);

CREATE INDEX IF NOT EXISTS idx_stock_transactions_user_id ON stock_transactions(user_id);
