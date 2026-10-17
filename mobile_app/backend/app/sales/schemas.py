from datetime import date
from uuid import UUID

from pydantic import BaseModel, Field


class SaleItemCreate(BaseModel):
    medicine_id: UUID
    quantity: int = Field(gt=0)
    rate: float = Field(ge=0)


class SaleCreate(BaseModel):
    bill_no: str | None = None
    customer_name: str | None = None
    sale_date: date | None = None
    notes: str | None = None
    items: list[SaleItemCreate] = Field(min_length=1)


class SaleOut(BaseModel):
    id: UUID
    user_id: UUID
    bill_no: str | None = None
    customer_name: str | None = None
    sale_date: date
    total_amount: float
    notes: str | None = None
