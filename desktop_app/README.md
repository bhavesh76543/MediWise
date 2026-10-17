# MediWise desktop: offline medicine stock

The Windows Flutter app talks only to the local FastAPI service. The service
stores records in SQLite using `schema.sql`. It currently supports batch-wise
medicine stock, multi-line purchase and sale bills, manual stock adjustments,
and bill/stock history. Every write adds a pending record to
`desktop_sync_outbox` in the same transaction. No Supabase connection or upload
is active yet.

Medicine image scanning stays mobile-only. Desktop supplier-invoice extraction
and Excel parsing/stock updates are not implemented yet. The Purchases screen
can select an `.xlsx` or `.xls` file and send it to the local backend. The
backend prints `BACKEND_EXCEL_RECEIVED` with the filename and byte count, then
discards the bytes without saving or importing them.

## Start the backend (Command Prompt)

```bat
cd C:\MediWise\desktop_app\backend
python -m venv venv
venv\Scripts\activate
pip install -r requirements.txt
python -m uvicorn main:app --host 127.0.0.1 --port 8001
```

The first start creates `%LOCALAPPDATA%\MediWise\desktop\mediwise.sqlite3`.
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

## Isolated backend test

With the backend virtual environment active:

```bat
cd C:\MediWise\desktop_app\backend
python -m unittest test_main.py
```

The test uses a temporary SQLite database. It never touches your normal
desktop database or Supabase.
