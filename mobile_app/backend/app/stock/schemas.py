from uuid import UUID

from pydantic import BaseModel


class StockAdjustmentCreate(BaseModel):
    medicine_id: UUID
    quantity_change: int
    notes: str | None = None


