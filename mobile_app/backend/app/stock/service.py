from supabase import Client

from app.common.errors import bad_request, not_found
from app.stock.schemas import StockAdjustmentCreate


class StockService:
    def __init__(self, supabase: Client, user_id: str):
        self.supabase = supabase
        self.user_id = user_id

    def adjust(self, payload: StockAdjustmentCreate) -> dict[str, str]:
        medicine = self._get_medicine(str(payload.medicine_id))
        new_quantity = medicine["quantity"] + payload.quantity_change
        if new_quantity < 0:
            raise bad_request("Adjustment would make stock negative")

        self._set_quantity(medicine["id"], new_quantity)
        self._create_transaction(
            medicine_id=medicine["id"],
            movement_type="adjustment",
            quantity_change=payload.quantity_change,
            reference_id=None,
            reference_type="manual",
            notes=payload.notes,
        )
        return {"status": "adjusted"}

    def _get_medicine(self, medicine_id: str) -> dict:
        result = (
            self.supabase.table("medicines")
            .select("*")
            .eq("id", medicine_id)
            .eq("user_id", self.user_id)
            .execute()
            .data
        )
        if not result:
            raise not_found("Medicine not found")
        return result[0]

    def _set_quantity(self, medicine_id: str, quantity: int) -> None:
        self.supabase.table("medicines").update({"quantity": quantity}).eq(
            "id", medicine_id
        ).eq("user_id", self.user_id).execute()

    def _create_transaction(
        self,
        medicine_id: str,
        movement_type: str,
        quantity_change: int,
        reference_id: str | None,
        reference_type: str,
        notes: str | None,
    ) -> None:
        self.supabase.table("stock_transactions").insert(
            {
                "user_id": self.user_id,
                "medicine_id": medicine_id,
                "type": movement_type,
                "quantity_change": quantity_change,
                "reference_id": reference_id,
                "reference_type": reference_type,
                "notes": notes,
            }
        ).execute()
