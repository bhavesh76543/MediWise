import json
from typing import Any

from fastapi import APIRouter, Depends, HTTPException, status
from supabase import Client

from app.ai.qwen_service import QwenService
from app.ai.schemas import (
    InvoiceScanRequest,
    InvoiceScanResponse,
    MedicineScanRequest,
    MedicineScanResponse,
)
from app.core.auth import get_current_user_id
from app.core.supabase import get_supabase

router = APIRouter()


@router.post("/scan-medicine", response_model=MedicineScanResponse)
def scan_medicine(
    payload: MedicineScanRequest,
    user_id: str = Depends(get_current_user_id),
    supabase: Client = Depends(get_supabase),
) -> dict[str, Any]:
    qwen = QwenService()
    print("BACKEND_MEDICINE_SCAN_OCR_TEXT:", payload.raw_text, flush=True)
    prompt = qwen.build_medicine_scan_prompt(payload.raw_text)
    model_response = qwen.send_prompt(prompt)
    print("QWEN_MEDICINE_SCAN_OUTPUT:", model_response, flush=True)
    result = _parse_model_json(model_response)

    saved = (
        supabase.table("ai_scan_results")
        .insert(
            {
                "user_id": user_id,
                "scan_type": "medicine",
                "raw_text": payload.raw_text,
                "result": result,
            }
        )
        .execute()
        .data
    )
    if not saved:
        raise HTTPException(
            status_code=status.HTTP_500_INTERNAL_SERVER_ERROR,
            detail="Could not save medicine scan result",
        )

    return saved[0]


@router.post("/scan-invoice", response_model=InvoiceScanResponse)
def scan_invoice(
    payload: InvoiceScanRequest,
    user_id: str = Depends(get_current_user_id),
    supabase: Client = Depends(get_supabase),
) -> dict[str, Any]:
    qwen = QwenService()
    invoice_input = json.dumps(
        {
            "raw_text": payload.raw_text,
            "reconstructed_rows": payload.rows,
        },
        ensure_ascii=False,
    )
    print("BACKEND_INVOICE_SCAN_ROW_COUNT:", len(payload.rows), flush=True)
    print("BACKEND_INVOICE_SCAN_TEXT_LENGTH:", len(payload.raw_text), flush=True)
    prompt = qwen.build_invoice_scan_prompt(invoice_input)
    model_response = qwen.send_prompt(prompt)
    print("QWEN_INVOICE_SCAN_OUTPUT:", model_response, flush=True)
    result = _parse_model_json(model_response)

    saved = (
        supabase.table("ai_scan_results")
        .insert(
            {
                "user_id": user_id,
                "scan_type": "invoice",
                "raw_text": payload.raw_text,
                "result": result,
            }
        )
        .execute()
        .data
    )
    if not saved:
        raise HTTPException(
            status_code=status.HTTP_500_INTERNAL_SERVER_ERROR,
            detail="Could not save invoice scan result",
        )

    return saved[0]


def _parse_model_json(model_response: str) -> dict[str, Any]:
    try:
        return json.loads(model_response)
    except json.JSONDecodeError:
        start = model_response.find("{")
        end = model_response.rfind("}")
        if start >= 0 and end > start:
            try:
                return json.loads(model_response[start : end + 1])
            except json.JSONDecodeError:
                pass

    raise HTTPException(
        status_code=status.HTTP_502_BAD_GATEWAY,
        detail="Qwen returned invalid JSON",
    )
