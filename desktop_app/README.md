# MediWise desktop: offline medicine stock

The Windows Flutter app reads the existing SQLite database directly in read-only
mode using `sqflite_common_ffi`. Medicine lists/search, customer suggestions,
sale/purchase bill lists and details, and stock history do not need FastAPI running.
All changes still go through the local FastAPI service, which stores records
in SQLite using `schema.sql`. It currently supports batch-wise
medicine stock, multi-line purchase and sale bills, manual stock adjustments,
and bill/stock history. Every write adds a pending record to
`desktop_sync_outbox` in the same transaction. No Supabase connection or upload
is active yet.

Medicine image scanning stays mobile-only. Desktop Excel import reads XLS/XLSX,
supports manual column mapping and an editable review, and sends confirmed items
to FastAPI to save the purchase and update stock. Supplier-image extraction and
cloud synchronization are not implemented yet.

## Units and stock alerts

On the Medicines screen, use the settings icon next to a medicine to set its
base unit, units per strip, strips per box, low-stock threshold, reorder target,
and near-expiry warning days. Settings apply to every batch of that medicine,
including batches received later. Select multiple medicines and choose
**Set alerts** to apply the same alert settings together; pack sizes are not
changed by bulk alert updates.

Stock, bill quantities, adjustments, rates, and MRP are stored in base units.
For example, with 10 tablets per strip and 10 strips per box, receiving one box
adds 100 tablets and selling two strips removes 20 tablets. Enter prices per
tablet in this example, not per strip. Excel review quantities and prices are
also base-unit values. Existing quantities/prices are never automatically
rescaled when pack settings change. Configure them consistently before billing.

Low-stock alerts trigger when combined non-expired batch stock is at or below
the configured threshold. A blank/disabled threshold means no low-stock alert.
Reorder suggestions show target minus available stock when low; a blank target
uses twice the threshold, minimum 1, capped at the stock limit. They do not place
orders. Unknown-expiry stock counts as available but cannot produce an expiry
warning. Expiry today is near-expiry, not already expired; expired batches with
stock have their own filter. Near-expiry defaults to 90 days and is configurable.
Alerts are on-screen, not push notifications. Use Refresh to reload external
database changes; the date-based calculations refresh each minute.

Restart the backend after updating so it creates the additional
`medicine_stock_settings` table safely in an existing database. Flutter continues
to read settings and stock directly; saving settings uses `PUT /stock/settings`.
The backend also adds a base-unit snapshot column to purchase items, sale items,
and stock transactions, preserving new record labels independently of the medicine.
Existing records retain their quantities/prices and default to the generic `unit`
label. No cloud schema is changed. These additions are desktop-only until a
matching cloud schema and sync contract are added.

## Suppliers and remembered Excel mappings

In **Purchases > Import Excel**, the mapping dialog starts with supplier name,
phone, address, and registration/licence fields. The typing search below them
finds existing suppliers by name or phone; it does not load suggestions for an
empty query. Selecting a supplier fills the fields and offers **Use previous
mapping** when a mapping was saved for that supplier.

Reuse checks the complete ordered header row, ignoring letter case and whitespace.
It can find a header row moved within the 20-row preview and use a renamed sheet
when the selected sheet matches. Changed/reordered headers, repeated header rows,
or missing headers require manual mapping. Reused mappings remain editable, and
the imported medicine rows must still be reviewed before confirmation.

The review screen carries the supplier details and mapping into the final
purchase request. Only **Save purchase and update stock** persists the supplier,
latest supplier mapping, bill/items, stock changes, and transaction history in one
backend transaction. Cancelling the import saves none of them. A failed purchase
rolls them all back. Manual purchases use the same supplier fields and save a
supplier record on confirmation, without changing a remembered Excel mapping.

Each saved purchase keeps a supplier snapshot so later contact changes do not
rewrite old bill details. Restart the backend to create the supplier/mapping
tables and purchase-link fields. Existing supplier names from old purchases are
linked into the supplier list without inventing contacts or changing old totals.
Only the latest mapping per supplier is retained. These additions remain local
to desktop; mobile and cloud schema/sync are unchanged.

## Sales discounts, held bills, and invoices

Each medicine row in the sale cart has a scheme icon. Set **Buy X, Get Y Free**
or remove the scheme there. Quantity is the paid quantity in the medicine's base
unit. Free quantity is `floor(paid / X) * Y`. For example, 20 paid units on a
10+1 scheme gives 2 free units, bills 20 units, and deducts 22 units from stock.
The preview, stock checks, and backend all include free units. Discounts apply
only to the paid amount. Free units come from the selected batch, not another
medicine/batch, and schemes apply independently to each cart line.

Schemes are retained during item edits, hold/resume, and reselling; they are
recorded in sale items, bill details, stock notes, and PDFs. Existing bills default
to no scheme. Restart the backend to add the scheme columns safely. This is the
basic desktop base-unit implementation; market-aligned pack rules and other
wholesale operations are deferred in the product scope. Mobile is unchanged.

- In a sale item editor, enter an item discount as a rupee amount for that line
  or a percentage. The cart also supports a bill-wide amount or percentage.
  Item discounts apply first; the bill discount applies to the remaining subtotal.
  Percentages round half-up to two decimals per line and once for the bill.
  The backend recalculates and validates every amount; stock deduction still
  follows the actual sold quantities, not discounted prices.
- **Hold bill** saves the cart and discounts locally without changing or
  reserving stock. On **Sales > Held bills**, resume or delete a held bill.
  Held bills survive app restarts. Stock is checked again on final save; a
  shortage leaves the held bill available for correction. Version checks stop
  an older open copy from overwriting or posting an updated held bill.
- Leave the bill-number field blank for automatic numbering: `SAL-000001`,
  `SAL-000002`, etc. Numbers are assigned transactionally when a sale is posted,
  not while it is held. Failed saves do not consume a number. Manual sale
  numbers remain supported but must not duplicate another saved sale number.
  New desktop save requests have stable IDs so retrying the same request does
  not deduct stock a second time.
- The Sales search matches bill number or customer name. Use the date-range
  picker to include both start and end dates. These reads go directly to SQLite.
- The store icon on Sales opens **Pharmacy and invoice settings**: name,
  address, phone, email, registration/licence text, invoice title, footer,
  A4 portrait/landscape, and batch/expiry/MRP column toggles.
  Details and layout are snapshotted at sale time; later settings edits do not
  change already saved invoices. Older bills without a snapshot use the generic
  header. This is PDF configuration, not direct printing or tax compliance.

Restart the backend after updating to migrate existing databases safely. This
adds sales discount/snapshot/request fields, line discount fields, and desktop
tables for held bills, number sequences, and pharmacy settings. Existing bill
totals remain unchanged. Drafts/settings are desktop-only; cloud sync still
needs corresponding schema and reconciliation work. No new packages are needed.

## Start the backend (Command Prompt)

```bat
cd C:\MediWise\desktop_app\backend
python -m venv venv
venv\Scripts\activate
pip install -r requirements.txt
python -m uvicorn main:app --host 127.0.0.1 --port 8001
```

The first start creates `%LOCALAPPDATA%\MediWise\desktop\mediwise.sqlite3`.
Flutter opens this same existing file; it never creates or migrates it.
If using a custom database location, set the same absolute `MEDIWISE_DB_PATH`
environment variable in both terminals before starting the backend and Flutter.
Flutter also accepts `--dart-define=MEDIWISE_DB_PATH=<absolute path>`.
If you already know the real Supabase Auth user UUID, set
`MEDIWISE_USER_ID` in Command Prompt **before the first start**. Otherwise a
provisional offline UUID is created and must be linked before future sync.
Use `http://127.0.0.1:8001/docs` to inspect the local API.

## Start the frontend (another Command Prompt)

```bat
cd C:\MediWise\desktop_app\frontend
flutter create --platforms=windows .
flutter pub get
flutter run -d windows
```

Run `flutter create` only once to add the standard Windows runner files; do
not use `--overwrite`, so the prepared `lib/main.dart` stays in place.
The app expects the backend at `127.0.0.1:8001`.
The backend must be running for additions, edits, deletions, sales, purchases,
and stock adjustments. Existing records can still be read when it is stopped.

## Accounting frontend preview

Open **Accounts** in the desktop sidebar (or bottom navigation in a narrow
window). This first frontend stage contains searchable customer/supplier lists,
account-type and balance filters, an inactive-account toggle, add/edit forms,
account details, and a date-filtered ledger with opening, debit, credit, running,
and closing balances. Click a ledger reference to inspect its sample entry.

The entire Accounts workspace uses clearly labelled sample/session data, not
existing purchase suppliers or actual customer bills. New accounts and edits
remain in memory while switching screens and are discarded when the app closes
or the accounting preview is reset. Applying an opening balance changes the
preview only; no opening entry, payment, receipt, or settlement is posted.

The preview uses integer paise and debit-minus-credit running balances, with
Dr/Cr labels. Date filters carry earlier entries into the opening balance of
the selected period. Accounts with sample ledger activity cannot change type,
and their opening date cannot move past an existing entry.

No accounting endpoints, schema changes, database writes, or new packages are
introduced. Payments/outstanding management, expenses, financial reports,
accounting exports, and real backend persistence are later implementation stages.

## Isolated backend test

With the backend virtual environment active:

```bat
cd C:\MediWise\desktop_app\backend
python -m unittest test_main.py
```

The test uses a temporary SQLite database. It never touches your normal
desktop database or Supabase.
