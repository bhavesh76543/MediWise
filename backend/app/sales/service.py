from datetime import date

from supabase import Client

from app.common.errors import bad_request, not_found
from app.sales.schemas import SaleCreate


class SaleService:
    def __init__(self, supabase: Client, user_id: str):
        self.supabase = supabase
        self.user_id = user_id

    def list(self) -> list[dict]:
        return (
            self.supabase.table("sales")
            .select("*")
            .eq("user_id", self.user_id)
            .order("created_at", desc=True)
            .execute()
            .data
        )

    def create(self, payload: SaleCreate) -> dict:
        resolved_items = [self._resolve_sale_item(item) for item in payload.items]
        total_amount = sum(item["quantity"] * item["rate"] for item in resolved_items)
        sale_data = {
            "user_id": self.user_id,
            "bill_no": payload.bill_no,
            "customer_name": payload.customer_name,
            "sale_date": (payload.sale_date or date.today()).isoformat(),
            "total_amount": total_amount,
            "notes": payload.notes,
        }
        sale = self.supabase.table("sales").insert(sale_data).execute().data[0]

        for item in resolved_items:
            medicine = item["medicine"]
            line_total = item["quantity"] * item["rate"]
            self.supabase.table("sale_items").insert(
                {
                    "sale_id": sale["id"],
                    "medicine_id": medicine["id"],
                    "medicine_name": medicine["medicine_name"],
                    "batch_no": medicine.get("batch_no"),
                    "expiry_date": medicine.get("expiry_date"),
                    "quantity": item["quantity"],
                    "rate": item["rate"],
                    "mrp": medicine["mrp"],
                    "total": line_total,
                }
            ).execute()
            self._reduce_stock(medicine["id"], item["quantity"])
            self._create_stock_transaction(
                medicine_id=medicine["id"],
                quantity_change=-item["quantity"],
                reference_id=sale["id"],
                notes=f"Sale bill {payload.bill_no or sale['id']}",
            )

        return sale

    def _resolve_sale_item(self, item) -> dict:
        result = (
            self.supabase.table("medicines")
            .select("*")
            .eq("id", str(item.medicine_id))
            .eq("user_id", self.user_id)
            .execute()
            .data
        )
        if not result:
            raise not_found("Medicine not found for sale item")

        medicine = result[0]
        if medicine["quantity"] < item.quantity:
            raise bad_request(f"Not enough stock for {medicine['medicine_name']}")

        return {"medicine": medicine, "quantity": item.quantity, "rate": item.rate}

    def _reduce_stock(self, medicine_id: str, quantity: int) -> None:
        medicine = (
            self.supabase.table("medicines")
            .select("quantity")
            .eq("id", medicine_id)
            .eq("user_id", self.user_id)
            .execute()
            .data[0]
        )
        self.supabase.table("medicines").update(
            {"quantity": medicine["quantity"] - quantity}
        ).eq("id", medicine_id).eq("user_id", self.user_id).execute()

    def _create_stock_transaction(
        self,
        medicine_id: str,
        quantity_change: int,
        reference_id: str,
        notes: str,
    ) -> None:
        self.supabase.table("stock_transactions").insert(
            {
                "user_id": self.user_id,
                "medicine_id": medicine_id,
                "type": "sale",
                "quantity_change": quantity_change,
                "reference_id": reference_id,
                "reference_type": "sale",
                "notes": notes,
            }
        ).execute()
