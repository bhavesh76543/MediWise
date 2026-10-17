from fastapi import APIRouter, Depends
from supabase import Client

from app.core.auth import get_current_user_id
from app.core.supabase import get_supabase
from app.medicines.schemas import MedicineCreate, MedicineOut, MedicineUpdate
from app.medicines.service import MedicineService

router = APIRouter()


def get_service(
    user_id: str = Depends(get_current_user_id),
    supabase: Client = Depends(get_supabase),
) -> MedicineService:
    return MedicineService(supabase=supabase, user_id=user_id)


@router.post("", response_model=MedicineOut)
def create_medicine(
    payload: MedicineCreate,
    service: MedicineService = Depends(get_service),
) -> dict:
    return service.create(payload)


@router.patch("/{medicine_id}", response_model=MedicineOut)
def update_medicine(
    medicine_id: str,
    payload: MedicineUpdate,
    service: MedicineService = Depends(get_service),
) -> dict:
    return service.update(medicine_id, payload)


@router.delete("/{medicine_id}")
def delete_medicine(
    medicine_id: str,
    service: MedicineService = Depends(get_service),
) -> dict[str, str]:
    return service.delete(medicine_id)
