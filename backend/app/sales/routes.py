from fastapi import APIRouter, Depends
from supabase import Client

from app.core.auth import get_current_user_id
from app.core.supabase import get_supabase
from app.sales.schemas import SaleCreate, SaleOut
from app.sales.service import SaleService

router = APIRouter()


def get_service(
    user_id: str = Depends(get_current_user_id),
    supabase: Client = Depends(get_supabase),
) -> SaleService:
    return SaleService(supabase=supabase, user_id=user_id)


@router.get("", response_model=list[SaleOut])
def list_sales(service: SaleService = Depends(get_service)) -> list[dict]:
    return service.list()


@router.post("", response_model=SaleOut)
def create_sale(payload: SaleCreate, service: SaleService = Depends(get_service)) -> dict:
    return service.create(payload)
