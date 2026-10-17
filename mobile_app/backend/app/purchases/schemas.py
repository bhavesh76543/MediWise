from datetime import date
from uuid import UUID

from pydantic import BaseModel, Field


class PurchaseItemCreate(BaseModel):
    medicine_id: UUID | None = None
    medicine_name: str = Field(min_length=1)
    batch_no: str | None = None
    expiry_date: date | None = None
    quantity: int = Field(gt=0)
    rate: float = Field(default=0, ge=0)
    mrp: float = Field(default=0, ge=0)


class PurchaseCreate(BaseModel):
    bill_no: str | None = None
    supplier_name: str | None = None
    purchase_date: date | None = None
    notes: str | None = None
    items: list[PurchaseItemCreate] = Field(min_length=1)


class PurchaseOut(BaseModel):
    id: UUID
    user_id: UUID
    bill_no: str | None = None
    supplier_name: str | None = None
    purchase_date: date
    total_amount: float
    notes: str | None = None
