from fastapi import APIRouter, Depends
from supabase import Client

from app.core.auth import get_current_user_id
from app.core.supabase import get_supabase
from app.stock.schemas import StockAdjustmentCreate
from app.stock.service import StockService

router = APIRouter()


def get_service(
    user_id: str = Depends(get_current_user_id),
    supabase: Client = Depends(get_supabase),
) -> StockService:
    return StockService(supabase=supabase, user_id=user_id)


@router.post("/adjust")
def adjust_stock(
    payload: StockAdjustmentCreate,
    service: StockService = Depends(get_service),
) -> dict[str, str]:
    return service.adjust(payload)
