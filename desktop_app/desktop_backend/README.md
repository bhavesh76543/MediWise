# MediWise Desktop Backend

This is the local FastAPI service for the Windows desktop app. It stores data in SQLite and does not need Supabase or an internet connection to run.

## Run on Windows

Open CMD in `C:\MediWise\desktop_app\desktop_backend` and run:

```cmd
python -m venv venv
venv\Scripts\activate
python -m pip install -r requirements.txt
python -m uvicorn app.main:app --host 127.0.0.1 --port 8001
```

For later runs, activate the existing `venv` and run only the last command. Keep the CMD window open while using `mediwise_pc`.

Open http://127.0.0.1:8001/health to check the connection, or http://127.0.0.1:8001/docs to explore the API. The desktop Flutter app connects to `http://127.0.0.1:8001` by default.

The database is created automatically at `%LOCALAPPDATA%\MediWise\desktop\mediwise.sqlite3`. To use another location, set the `MEDIWISE_DESKTOP_DB` environment variable before starting the backend.
