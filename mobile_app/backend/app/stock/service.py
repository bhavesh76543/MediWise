from supabase import Client

from app.common.errors import bad_request, not_found
from app.stock.schemas import StockAdjustmentCreate, StockExchangeCreate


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

    def exchange(self, payload: StockExchangeCreate) -> dict:
        total_amount = sum(item.quantity * item.rate for item in payload.items)
        exchange = (
            self.supabase.table("stock_exchanges")
            .insert(
                {
                    "user_id": self.user_id,
                    "exchange_type": payload.exchange_type,
                    "party_name": payload.party_name,
                    "total_amount": total_amount,
                    "notes": payload.notes,
                }
            )
            .execute()
            .data[0]
        )

        movement_type = "exchange_in" if payload.exchange_type == "in" else "exchange_out"
        sign = 1 if payload.exchange_type == "in" else -1
        for item in payload.items:
            medicine = self._get_medicine(str(item.medicine_id))
            quantity_change = sign * item.quantity
            new_quantity = medicine["quantity"] + quantity_change
            if new_quantity < 0:
                raise bad_request(f"Not enough stock for {medicine['medicine_name']}")

            self.supabase.table("stock_exchange_items").insert(
                {
                    "stock_exchange_id": exchange["id"],
                    "medicine_id": medicine["id"],
                    "medicine_name": medicine["medicine_name"],
                    "batch_no": medicine.get("batch_no"),
                    "expiry_date": medicine.get("expiry_date"),
                    "quantity": item.quantity,
                    "rate": item.rate,
                    "mrp": medicine["mrp"],
                    "total": item.quantity * item.rate,
                }
            ).execute()
            self._set_quantity(medicine["id"], new_quantity)
            self._create_transaction(
                medicine_id=medicine["id"],
                movement_type=movement_type,
                quantity_change=quantity_change,
                reference_id=exchange["id"],
                reference_type="exchange",
                notes=payload.notes,
            )

        return exchange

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
