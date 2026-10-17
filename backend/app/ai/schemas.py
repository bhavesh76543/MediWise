from typing import Any

from pydantic import BaseModel, Field


class MedicineScanRequest(BaseModel):
    raw_text: str = Field(min_length=1)


class MedicineScanResponse(BaseModel):
    id: str
    scan_type: str
    raw_text: str
    result: dict[str, Any]


class InvoiceScanRequest(BaseModel):
    raw_text: str = Field(min_length=1)
    rows: list[dict[str, Any]] = Field(default_factory=list)


class InvoiceScanResponse(BaseModel):
    id: str
    scan_type: str
    raw_text: str
    result: dict[str, Any]
