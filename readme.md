# MediWise

MediWise is a pharmacy ERP for wholesale and retail workflows. The current skeleton has a FastAPI backend and a Flutter frontend structure.

## Backend

The backend owns stock-changing operations:

- create purchase
- create sale
- stock adjustment
- stock exchange
- stock transaction creation

Run it from `backend` after creating a `.env` file:

```bash
pip install -r requirements.txt
uvicorn app.main:app --reload
```

## Frontend

The Flutter app owns the user interface:

- login placeholder
- dashboard
- medicine list/form placeholder
- purchase entry placeholder
- sale entry placeholder
- stock transaction placeholder

Run it from `frontend` after setting Supabase/API values:

```bash
flutter pub get
flutter run
```

For Android emulator, the default API URL is:

```txt
http://10.0.2.2:8000
```

## Data Rule

Simple reads and medicine CRUD can use Supabase directly from Flutter.

Anything that changes stock should use:

```txt
Flutter -> FastAPI -> Supabase
```

## Desktop MVP

`mediwise_pc` is the Windows Flutter UI. `desktop_backend` is its local FastAPI
server. The desktop server uses SQLite at
`%LOCALAPPDATA%\MediWise\desktop\mediwise.sqlite3` by default. Set
`MEDIWISE_DESKTOP_DB` to use a different path. It does not use the root
`pharmacy.db` file or the mobile Supabase service.

Run these separately in CMD:

```cmd
cd C:\MediWise\desktop_backend
python -m venv venv
venv\Scripts\activate
python -m pip install -r requirements.txt
python -m uvicorn app.main:app --host 127.0.0.1 --port 8001
```

```cmd
cd C:\MediWise\mediwise_pc
flutter create . --platforms=windows
flutter pub get
flutter run -d windows
```

The desktop UI currently supports local medicine records, purchase/sale bills,
stock exchanges, adjustments, and history. Its import/export and PDF controls
are placeholders. Automatic cloud sync, conflict resolution, and packaging the
Python server with the Windows app are future work. Do not copy or replace the
SQLite database with a Supabase export to synchronize stock.

