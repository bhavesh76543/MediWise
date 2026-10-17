from uuid import UUID

from pydantic import BaseModel, Field


class StockAdjustmentCreate(BaseModel):
    medicine_id: UUID
    quantity_change: int
    notes: str | None = None


class StockExchangeItemCreate(BaseModel):
    medicine_id: UUID
    quantity: int = Field(gt=0)
    rate: float = Field(default=0, ge=0)


class StockExchangeCreate(BaseModel):
    exchange_type: str = Field(pattern="^(in|out)$")
    party_name: str | None = None
    notes: str | None = None
    items: list[StockExchangeItemCreate] = Field(min_length=1)
