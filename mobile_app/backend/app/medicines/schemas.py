from datetime import date, datetime
from uuid import UUID

from pydantic import BaseModel, Field


class MedicineCreate(BaseModel):
    medicine_name: str = Field(min_length=1)
    mrp: float = Field(default=0, ge=0)
    rate: float = Field(default=0, ge=0)
    batch_no: str | None = None
    expiry_date: date | None = None
    quantity: int = Field(default=0, ge=0)


class MedicineUpdate(BaseModel):
    medicine_name: str | None = None
    mrp: float | None = Field(default=None, ge=0)
    rate: float | None = Field(default=None, ge=0)
    batch_no: str | None = None
    expiry_date: date | None = None
    quantity: int | None = Field(default=None, ge=0)


class MedicineOut(BaseModel):
    id: UUID
    user_id: UUID
    medicine_name: str
    mrp: float
    rate: float
    batch_no: str | None = None
    expiry_date: date | None = None
    quantity: int
    created_at: datetime | None = None
    updated_at: datetime | None = None
