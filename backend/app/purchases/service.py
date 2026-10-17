from datetime import date

from supabase import Client

from app.common.errors import bad_request, not_found
from app.purchases.schemas import PurchaseCreate, PurchaseItemCreate


class PurchaseService:
    def __init__(self, supabase: Client, user_id: str):
        self.supabase = supabase
        self.user_id = user_id

    def list(self) -> list[dict]:
        return (
            self.supabase.table("purchases")
            .select("*")
            .eq("user_id", self.user_id)
            .order("created_at", desc=True)
            .execute()
            .data
        )

    def create(self, payload: PurchaseCreate) -> dict:
        total_amount = sum(item.quantity * item.rate for item in payload.items)
        purchase_data = {
            "user_id": self.user_id,
            "bill_no": payload.bill_no,
            "supplier_name": payload.supplier_name,
            "purchase_date": (payload.purchase_date or date.today()).isoformat(),
            "total_amount": total_amount,
            "notes": payload.notes,
        }
        purchase = self.supabase.table("purchases").insert(purchase_data).execute().data[0]

        for item in payload.items:
            medicine = self._upsert_medicine_for_purchase(item)
            line_total = item.quantity * item.rate
            self.supabase.table("purchase_items").insert(
                {
                    "purchase_id": purchase["id"],
                    "medicine_id": medicine["id"],
                    "medicine_name": item.medicine_name,
                    "batch_no": item.batch_no,
                    "expiry_date": item.expiry_date.isoformat() if item.expiry_date else None,
                    "quantity": item.quantity,
                    "rate": item.rate,
                    "mrp": item.mrp,
                    "total": line_total,
                }
            ).execute()
            self._create_stock_transaction(
                medicine_id=medicine["id"],
                quantity_change=item.quantity,
                reference_id=purchase["id"],
                notes=f"Purchase bill {payload.bill_no or purchase['id']}",
            )

        return purchase

    def _upsert_medicine_for_purchase(self, item: PurchaseItemCreate) -> dict:
        if item.medicine_id:
            existing = (
                self.supabase.table("medicines")
                .select("*")
                .eq("id", str(item.medicine_id))
                .eq("user_id", self.user_id)
                .execute()
                .data
            )
            if not existing:
                raise not_found("Medicine not found for purchase item")
            medicine = existing[0]
            new_quantity = medicine["quantity"] + item.quantity
            updated = (
                self.supabase.table("medicines")
                .update(
                    {
                        "quantity": new_quantity,
                        "rate": item.rate,
                        "mrp": item.mrp,
                        "batch_no": item.batch_no,
                        "expiry_date": item.expiry_date.isoformat() if item.expiry_date else None,
                    }
                )
                .eq("id", medicine["id"])
                .eq("user_id", self.user_id)
                .execute()
                .data
            )
            return updated[0]

        created = (
            self.supabase.table("medicines")
            .insert(
                {
                    "user_id": self.user_id,
                    "medicine_name": item.medicine_name,
                    "batch_no": item.batch_no,
                    "expiry_date": item.expiry_date.isoformat() if item.expiry_date else None,
                    "quantity": item.quantity,
                    "rate": item.rate,
                    "mrp": item.mrp,
                }
            )
            .execute()
            .data
        )
        if not created:
            raise bad_request("Could not create medicine from purchase item")
        return created[0]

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
                "type": "purchase",
                "quantity_change": quantity_change,
                "reference_id": reference_id,
                "reference_type": "purchase",
                "notes": notes,
            }
        ).execute()
