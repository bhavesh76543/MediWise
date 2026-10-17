from supabase import Client

from app.common.errors import not_found
from app.medicines.schemas import MedicineCreate, MedicineUpdate


class MedicineService:
    def __init__(self, supabase: Client, user_id: str):
        self.supabase = supabase
        self.user_id = user_id

    def create(self, payload: MedicineCreate) -> dict:
        data = payload.model_dump(mode="json")
        data["user_id"] = self.user_id
        return self.supabase.table("medicines").insert(data).execute().data[0]

    def update(self, medicine_id: str, payload: MedicineUpdate) -> dict:
        data = payload.model_dump(exclude_unset=True, mode="json")
        result = (
            self.supabase.table("medicines")
            .update(data)
            .eq("id", medicine_id)
            .eq("user_id", self.user_id)
            .execute()
            .data
        )
        if not result:
            raise not_found("Medicine not found")
        return result[0]

    def delete(self, medicine_id: str) -> dict[str, str]:
        result = (
            self.supabase.table("medicines")
            .delete()
            .eq("id", medicine_id)
            .eq("user_id", self.user_id)
            .execute()
            .data
        )
        if not result:
            raise not_found("Medicine not found")
        return {"status": "deleted"}
