from fastapi import APIRouter, Depends
from supabase import Client

from app.core.auth import get_current_user_id
from app.core.supabase import get_supabase
from app.purchases.schemas import PurchaseCreate, PurchaseOut
from app.purchases.service import PurchaseService

router = APIRouter()


def get_service(
    user_id: str = Depends(get_current_user_id),
    supabase: Client = Depends(get_supabase),
) -> PurchaseService:
    return PurchaseService(supabase=supabase, user_id=user_id)


@router.get("", response_model=list[PurchaseOut])
def list_purchases(service: PurchaseService = Depends(get_service)) -> list[dict]:
    return service.list()


@router.post("", response_model=PurchaseOut)
def create_purchase(
    payload: PurchaseCreate,
    service: PurchaseService = Depends(get_service),
) -> dict:
    return service.create(payload)
