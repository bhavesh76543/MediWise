from fastapi import FastAPI
from fastapi.middleware.cors import CORSMiddleware

from app.core.auth import get_current_user_id
from app.core.supabase import get_supabase
from app.ai.routes import router as ai_router
from app.medicines.routes import router as medicines_router
from app.purchases.routes import router as purchases_router
from app.sales.routes import router as sales_router
from app.stock.routes import router as stock_router

app = FastAPI(title="MediWise ERP API", version="0.1.0")

app.add_middleware(
    CORSMiddleware,
    allow_origins=["*"],
    allow_credentials=True,
    allow_methods=["*"],
    allow_headers=["*"],
)


@app.get("/health")
def health_check() -> dict[str, str]:
    return {"status": "ok"}


@app.get("/debug/db")
def debug_database_connection() -> dict:
    supabase = get_supabase()
    demo_user_id = get_current_user_id()
    profile_result = (
        supabase.table("profiles").select("id").eq("id", demo_user_id).limit(1).execute()
    )
    medicine_result = (
        supabase.table("medicines")
        .select("id,medicine_name")
        .eq("user_id", demo_user_id)
        .limit(1)
        .execute()
    )
    return {
        "status": "connected",
        "demo_user_id": demo_user_id,
        "profile_found": len(profile_result.data) > 0,
        "medicine_rows_checked": len(medicine_result.data),
    }


app.include_router(medicines_router, prefix="/medicines", tags=["Medicines"])
app.include_router(purchases_router, prefix="/purchases", tags=["Purchases"])
app.include_router(sales_router, prefix="/sales", tags=["Sales"])
app.include_router(stock_router, prefix="/stock", tags=["Stock"])
app.include_router(ai_router, prefix="/ai", tags=["AI"])
