# MediWise

![Status: active development](https://img.shields.io/badge/status-active%20development-blue)
![Flutter](https://img.shields.io/badge/frontend-Flutter-02569B)
![FastAPI](https://img.shields.io/badge/backend-FastAPI-009688)
![Supabase](https://img.shields.io/badge/mobile%20data-Supabase-3ECF8E)
![SQLite](https://img.shields.io/badge/desktop%20data-SQLite-003B57)

**An AI-enabled pharmacy ERP for wholesale and retail workflows.**

MediWise brings medicine inventory, batch tracking, purchases, sales, and stock movements into one project. Its mobile app is a connected assistant for pharmacy operations; its Windows app is the foundation for a local, offline-capable ERP. OCR and extraction are being developed to reduce manual entry, while people remain responsible for reviewing medicine and invoice details before saving them.

This repository is an **MVP in active development**, not a production-ready pharmacy system. Features described as planned below are not yet implemented.

## Product Vision

MediWise aims to support day-to-day pharmacy work with fast billing, accurate batch-wise stock, supplier invoice processing, expiry awareness, and useful business reports. Longer-term goals include cloud synchronization between desktop and mobile, role-based access, and AI-assisted replenishment and decision support.

## Product Status

### Working Foundation

**Mobile (`frontend` + `backend`)**

- Flutter inventory list with search, pagination, batch grouping, and medicine details.
- Medicine add, edit, and delete; purchase and sale entry; stock transaction history.
- Supabase reads from Flutter and stock-changing writes through FastAPI.
- Medicine-image OCR and a local parser, with a Qwen/Ollama backend path for low-confidence scans.
- Supplier-invoice OCR, local parsing, and a review screen in the current code.

**Windows desktop (`mediwise_pc` + `desktop_backend`)**

- Local SQLite-backed medicine inventory and batch search.
- Multi-item purchase and sale bills, including non-inventory sale items.
- Stock exchange in/out, manual adjustments, saved-bill viewing, and movement history.
- A local FastAPI server that applies bill and stock changes in SQLite transactions.

### Incomplete or Planned

- Mobile medicine scans do not yet automatically add the extracted item to a sale.
- Mobile sale entry is still single-item; the invoice review is not editable.
- Excel/CSV import and export, invoice PDFs/printing, and the AI chatbot are not complete.
- Real login, roles, GST/accounting, reports, low-stock and expiry alerts are not complete.
- Desktop cloud sync, conflict resolution, automatic backend startup, and a packaged installer are not implemented.

## Architecture

The two apps intentionally use different storage paths today:

```text
Mobile Flutter --read/search--> Supabase PostgreSQL
Mobile Flutter --stock writes--> FastAPI --service key--> Supabase PostgreSQL

Windows Flutter --> local FastAPI (127.0.0.1:8001) --> SQLite
```

The mobile FastAPI service owns stock-changing operations such as purchases, sales, and adjustments. The desktop service keeps its data local so it can work without internet once both desktop processes are running. **There is no automatic synchronization between desktop SQLite and Supabase yet.** Do not replace either database with a copy of the other to simulate sync.

The desktop database defaults to `%LOCALAPPDATA%\MediWise\desktop\mediwise.sqlite3`; `MEDIWISE_DESKTOP_DB` can override that path.

## System Pipelines

### Purchase

For manual entry, the user selects an existing medicine batch or enters a new one. FastAPI stores the purchase bill and items, increases stock, and records movements. The current mobile invoice workflow runs OCR and local parsing before a review step; the more advanced invoice extraction flow remains under development.

### Sale

The user selects a medicine and quantity, reviews the bill, and saves it. FastAPI records the sale and reduces stock. The desktop app supports multiple lines in one bill. Mobile medicine scanning can extract batch, expiry, and MRP candidates, but its result is not yet wired into the sale entry automatically.

### Example OCR Result

```text
B.NO. LTA-46362  EXP. DEC.2026  M.R.P. Rs.150.00
```

```json
{
  "batch_no": "LTA-46362",
  "expiry_month": 12,
  "expiry_year": 2026,
  "mrp": 150.00
}
```

Extraction is fallible. Always verify medicine details, expiry, and price against the package or invoice before posting stock changes.

## Technology Stack

| Area | Current technology |
| --- | --- |
| Mobile and Windows UI | Flutter / Dart |
| APIs | Python / FastAPI |
| Mobile database and direct reads | Supabase / PostgreSQL |
| Desktop local database | SQLite |
| Mobile OCR | Google ML Kit text recognition |
| Optional legacy AI endpoint | Qwen 2.5 7B through Ollama |

This repository does **not** use React Native or SQLAlchemy. PaddleOCR and Gemini are not part of the current checked-in workflow.

## Repository Layout

```text
mobile_app/
  backend/        Mobile FastAPI service and Supabase stock operations
  frontend/       Flutter mobile app
desktop_app/
  desktop_backend/ Local FastAPI service and SQLite schema
  mediwise_pc/    Flutter Windows app
featurestoadd.txt Product feature roadmap
```

## Local Setup

Run the commands below from the repository root in separate CMD windows.

### Mobile Backend

Install Python and create `mobile_app/backend/.env` using `mobile_app/backend/.env.example` as a guide. At minimum, set `SUPABASE_URL`, `SUPABASE_SERVICE_ROLE_KEY`, and `DEMO_USER_ID`. The demo user ID must exist in the Supabase project. **Never put the service-role key in Flutter or commit `.env`.**

In CMD:

```cmd
cd mobile_app\backend
python -m venv venv
venv\Scripts\activate
python -m pip install -r requirements.txt
python -m uvicorn app.main:app --reload --host YOUR_PC_IPV4 --port 8000
```

Use `127.0.0.1` as the host when testing only on the same PC. For an Android phone, use the PC's current local IPv4 address and connect both devices to the same network. Check `http://YOUR_PC_IPV4:8000/health` and then `/debug/db` to verify Supabase access. The demo/service-key configuration is for development only; do not expose this API to the public internet.

### Mobile App

Set the API URL, Supabase URL, publishable key, and demo user ID in `mobile_app/frontend/lib/core/config/app_config.dart` or provide them as Dart defines. The API URL must match the host used above.

```cmd
cd mobile_app\frontend
flutter pub get
flutter run
```

### Desktop Backend

The desktop service is separate from the mobile backend and does not need internet or Supabase credentials.

```cmd
cd desktop_app\desktop_backend
python -m venv venv
venv\Scripts\activate
python -m pip install -r requirements.txt
python -m uvicorn app.main:app --host 127.0.0.1 --port 8001
```

Check `http://127.0.0.1:8001/health`. Leave this CMD window running while using the desktop app.

### Windows App

```cmd
cd desktop_app\mediwise_pc
flutter pub get
flutter run -d windows
```

The desktop app currently expects its local API at `http://127.0.0.1:8001`. The Python service does not start automatically with the Flutter window yet.

## Troubleshooting

- **Mobile API offline:** Check the PC's current IPv4 address, the Flutter API URL, the backend host, and that phone and PC share a network.
- **Supabase error:** Check `mobile_app/backend/.env`, the demo user, the database tables and permissions. Do not move the service-role key to the frontend.
- **Desktop API offline:** Start `desktop_app/desktop_backend` on `127.0.0.1:8001` and open its `/health` endpoint.
- **Windows build issue:** Run `flutter pub get` and `flutter analyze` inside `desktop_app/mediwise_pc`; confirm Flutter Windows desktop support is installed.
- **OCR error:** Verify the image is cropped, readable, and well lit. Review extracted values before saving.

## Roadmap

See [`featurestoadd.txt`](featurestoadd.txt) for the broader feature list. Near-term priorities are reliable billing and batch stock, editable extraction review, CSV/Excel interoperability, invoice PDFs, and tested desktop/mobile synchronization. Advanced accounting, GST, multi-store support, and AI decision support come later.

## Contributing

Bug reports, feature requests, and implementation suggestions are welcome. Please separate implemented behavior from planned behavior when proposing or documenting changes.

## License

No license file has been added yet. Do not assume this repository is open source for reuse until a license is chosen.
