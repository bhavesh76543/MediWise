from contextlib import asynccontextmanager, closing
from datetime import date
from decimal import Decimal, InvalidOperation, ROUND_HALF_UP
from uuid import uuid4

from fastapi import FastAPI, HTTPException, Query
from pydantic import BaseModel, Field

from app.core.database import connect, initialize, owner_id, transaction


@asynccontextmanager
async def lifespan(_: FastAPI):
    initialize()
    yield


app = FastAPI(title="MediWise Desktop API", lifespan=lifespan)
CENT = Decimal("0.01")


def money(value: Decimal) -> str:
    try:
        result = Decimal(str(value)).quantize(CENT, rounding=ROUND_HALF_UP)
    except (InvalidOperation, ValueError) as exc:
        raise HTTPException(422, "Invalid money value") from exc
    if not result.is_finite() or result < 0 or result > Decimal("9999999999.99"):
        raise HTTPException(422, "Money value is out of range")
    return str(result)


def record(row):
    return dict(row) if row is not None else None


def required_medicine(db, medicine_id: str, user_id: str):
    row = db.execute("SELECT * FROM medicines WHERE id=? AND user_id=?", (medicine_id, user_id)).fetchone()
    if row is None:
        raise HTTPException(404, "Medicine batch not found")
    return row


def movement(db, user_id, medicine_id, kind, change, reference_id=None, reference_type=None, notes=None):
    db.execute("""INSERT INTO stock_transactions
        (id,user_id,medicine_id,type,quantity_change,reference_id,reference_type,notes)
        VALUES (?,?,?,?,?,?,?,?)""", (str(uuid4()), user_id, medicine_id, kind, change,
                                    reference_id, reference_type, notes))


def change_stock(db, user_id, medicine_id, change, kind, reference_id=None, reference_type=None, notes=None):
    current = required_medicine(db, medicine_id, user_id)
    if current["quantity"] + change < 0:
        raise HTTPException(409, f"Not enough stock for {current['medicine_name']} ({current['batch_no'] or '-'})")
    db.execute("UPDATE medicines SET quantity=quantity+? WHERE id=? AND user_id=?",
               (change, medicine_id, user_id))
    movement(db, user_id, medicine_id, kind, change, reference_id, reference_type, notes)


class MedicineInput(BaseModel):
    medicine_name: str = Field(min_length=1, max_length=250)
    batch_no: str | None = Field(default=None, max_length=100)
    expiry_date: date | None = None
    quantity: int = Field(default=0, ge=0)
    rate: Decimal = Field(default=Decimal("0"), ge=0)
    mrp: Decimal = Field(default=Decimal("0"), ge=0)


class Adjustment(BaseModel):
    medicine_id: str
    quantity_change: int = Field(ne=0)
    notes: str | None = Field(default=None, max_length=2000)


class BillItem(BaseModel):
    medicine_id: str | None = None
    medicine_name: str = Field(min_length=1, max_length=250)
    batch_no: str | None = Field(default=None, max_length=100)
    expiry_date: date | None = None
    quantity: int = Field(gt=0)
    rate: Decimal = Field(ge=0)
    mrp: Decimal = Field(default=Decimal("0"), ge=0)


class BillInput(BaseModel):
    bill_no: str | None = Field(default=None, max_length=100)
    supplier_name: str | None = Field(default=None, max_length=250)
    customer_name: str | None = Field(default=None, max_length=250)
    party_name: str | None = Field(default=None, max_length=250)
    exchange_type: str | None = None
    purchase_date: date | None = None
    sale_date: date | None = None
    exchange_date: date | None = None
    notes: str | None = Field(default=None, max_length=2000)
    items: list[BillItem] = Field(min_length=1, max_length=500)


@app.get("/health")
def health():
    with closing(connect()) as db:
        db.execute("SELECT 1").fetchone()
    return {"status": "ok"}


@app.get("/medicines")
def list_medicines(q: str = "", limit: int = Query(50, ge=1, le=200), offset: int = Query(0, ge=0)):
    with closing(connect()) as db:
        user_id = owner_id(db)
        pattern = f"%{q.strip()}%"
        rows = db.execute("""SELECT * FROM medicines WHERE user_id=?
            AND (medicine_name LIKE ? OR COALESCE(batch_no,'') LIKE ?)
            ORDER BY medicine_name COLLATE NOCASE, expiry_date IS NULL, expiry_date, batch_no
            LIMIT ? OFFSET ?""", (user_id, pattern, pattern, limit, offset)).fetchall()
        return [record(row) for row in rows]


@app.get("/medicines/{medicine_id}")
def get_medicine(medicine_id: str):
    with closing(connect()) as db:
        return record(required_medicine(db, medicine_id, owner_id(db)))


@app.post("/medicines", status_code=201)
def create_medicine(data: MedicineInput):
    with transaction() as db:
        user_id = owner_id(db)
        medicine_id = str(uuid4())
        db.execute("""INSERT INTO medicines
            (id,user_id,medicine_name,batch_no,expiry_date,quantity,rate,mrp)
            VALUES (?,?,?,?,?,?,?,?)""", (medicine_id, user_id, data.medicine_name.strip(),
                data.batch_no, str(data.expiry_date) if data.expiry_date else None,
                data.quantity, money(data.rate), money(data.mrp)))
        if data.quantity:
            movement(db, user_id, medicine_id, "adjustment", data.quantity, notes="Opening stock")
        return record(required_medicine(db, medicine_id, user_id))


@app.put("/medicines/{medicine_id}")
def update_medicine(medicine_id: str, data: MedicineInput):
    with transaction() as db:
        user_id = owner_id(db)
        old = required_medicine(db, medicine_id, user_id)
        db.execute("""UPDATE medicines SET medicine_name=?,batch_no=?,expiry_date=?,
            rate=?,mrp=? WHERE id=? AND user_id=?""", (data.medicine_name.strip(), data.batch_no,
                str(data.expiry_date) if data.expiry_date else None, money(data.rate),
                money(data.mrp), medicine_id, user_id))
        delta = data.quantity - old["quantity"]
        if delta:
            change_stock(db, user_id, medicine_id, delta, "adjustment", notes="Medicine edit")
        return record(required_medicine(db, medicine_id, user_id))


@app.delete("/medicines/{medicine_id}")
def delete_medicine(medicine_id: str):
    with transaction() as db:
        user_id = owner_id(db)
        medicine = required_medicine(db, medicine_id, user_id)
        if medicine["quantity"]:
            raise HTTPException(409, "Adjust stock to zero before deleting this medicine")
        db.execute("DELETE FROM medicines WHERE id=? AND user_id=?", (medicine_id, user_id))
        return {"deleted": medicine_id}


@app.post("/stock/adjust", status_code=201)
def adjust_stock(data: Adjustment):
    with transaction() as db:
        user_id = owner_id(db)
        change_stock(db, user_id, data.medicine_id, data.quantity_change,
                     "adjustment", notes=data.notes)
        return record(required_medicine(db, data.medicine_id, user_id))


@app.get("/stock/transactions")
def list_transactions(medicine_id: str | None = None, limit: int = Query(50, ge=1, le=200),
                      offset: int = Query(0, ge=0)):
    with closing(connect()) as db:
        user_id = owner_id(db)
        rows = db.execute("""SELECT t.*,m.medicine_name,m.batch_no FROM stock_transactions t
            LEFT JOIN medicines m ON m.id=t.medicine_id AND m.user_id=t.user_id
            WHERE t.user_id=? AND (? IS NULL OR t.medicine_id=?)
            ORDER BY t.created_at DESC,t.rowid DESC LIMIT ? OFFSET ?""",
            (user_id, medicine_id, medicine_id, limit, offset)).fetchall()
        return [record(row) for row in rows]


KINDS = {
    "purchase": ("purchases", "purchase_items", "purchase_id", "purchase_date", "supplier_name"),
    "sale": ("sales", "sale_items", "sale_id", "sale_date", "customer_name"),
    "exchange": ("stock_exchanges", "stock_exchange_items", "stock_exchange_id", "exchange_date", "party_name"),
}


def save_bill(kind: str, data: BillInput):
    table, item_table, parent_key, date_key, party_key = KINDS[kind]
    if kind == "exchange" and data.exchange_type not in ("in", "out"):
        raise HTTPException(422, "Exchange type must be in or out")
    bill_id = str(uuid4())
    total = Decimal("0")
    with transaction() as db:
        user_id = owner_id(db)
        bill_date = getattr(data, date_key) or date.today()
        party = getattr(data, party_key)
        if kind == "exchange":
            db.execute("""INSERT INTO stock_exchanges
                (id,user_id,exchange_type,party_name,exchange_date,total_amount,notes)
                VALUES (?,?,?,?,?,'0.00',?)""",
                (bill_id, user_id, data.exchange_type, party, str(bill_date), data.notes))
        else:
            db.execute(f"""INSERT INTO {table}
                (id,user_id,bill_no,{party_key},{date_key},total_amount,notes)
                VALUES (?,?,?,?,?,'0.00',?)""",
                (bill_id, user_id, data.bill_no, party, str(bill_date), data.notes))
        for item in data.items:
            medicine_id = item.medicine_id
            name = item.medicine_name.strip()
            batch = item.batch_no
            expiry = str(item.expiry_date) if item.expiry_date else None
            rate = money(item.rate)
            mrp = money(item.mrp)
            line_total = Decimal(rate) * item.quantity
            total += line_total
            if total > Decimal("9999999999.99"):
                raise HTTPException(422, "Bill total is out of range")
            if medicine_id:
                existing = required_medicine(db, medicine_id, user_id)
                if kind == "purchase":
                    db.execute("UPDATE medicines SET rate=?,mrp=? WHERE id=? AND user_id=?",
                               (rate, mrp, medicine_id, user_id))
                name = existing["medicine_name"]
                batch = existing["batch_no"]
                expiry = existing["expiry_date"]
            elif kind == "purchase":
                medicine_id = str(uuid4())
                db.execute("""INSERT INTO medicines
                    (id,user_id,medicine_name,batch_no,expiry_date,quantity,rate,mrp)
                    VALUES (?,?,?,?,?,0,?,?)""",
                    (medicine_id, user_id, name, batch, expiry, rate, mrp))
            if medicine_id:
                direction = 1 if kind == "purchase" or (kind == "exchange" and data.exchange_type == "in") else -1
                movement_type = kind if kind != "exchange" else "exchange_" + data.exchange_type
                change_stock(db, user_id, medicine_id, direction * item.quantity,
                             movement_type, bill_id, table)
            db.execute(f"""INSERT INTO {item_table}
                (id,{parent_key},medicine_id,medicine_name,batch_no,expiry_date,quantity,rate,mrp,total)
                VALUES (?,?,?,?,?,?,?,?,?,?)""",
                (str(uuid4()), bill_id, medicine_id, name, batch, expiry,
                 item.quantity, rate, mrp, money(line_total)))
        db.execute(f"UPDATE {table} SET total_amount=? WHERE id=? AND user_id=?",
                   (money(total), bill_id, user_id))
        return record(db.execute(f"SELECT * FROM {table} WHERE id=?", (bill_id,)).fetchone())


@app.post("/purchases", status_code=201)
def create_purchase(data: BillInput):
    return save_bill("purchase", data)


@app.post("/sales", status_code=201)
def create_sale(data: BillInput):
    return save_bill("sale", data)


@app.post("/stock/exchange", status_code=201)
def create_exchange(data: BillInput):
    return save_bill("exchange", data)


def list_bills(kind: str, limit: int, offset: int):
    table = KINDS[kind][0]
    with closing(connect()) as db:
        rows = db.execute(f"""SELECT * FROM {table} WHERE user_id=?
            ORDER BY created_at DESC,rowid DESC LIMIT ? OFFSET ?""",
            (owner_id(db), limit, offset)).fetchall()
        return [record(row) for row in rows]


def get_bill(kind: str, bill_id: str):
    table, item_table, parent_key, _, _ = KINDS[kind]
    with closing(connect()) as db:
        row = db.execute(f"SELECT * FROM {table} WHERE id=? AND user_id=?",
                         (bill_id, owner_id(db))).fetchone()
        if row is None:
            raise HTTPException(404, "Bill not found")
        result = record(row)
        result["items"] = [record(item) for item in db.execute(
            f"SELECT * FROM {item_table} WHERE {parent_key}=? ORDER BY rowid", (bill_id,))]
        return result


@app.get("/purchases")
def purchases(limit: int = Query(50, ge=1, le=200), offset: int = Query(0, ge=0)):
    return list_bills("purchase", limit, offset)


@app.get("/purchases/{bill_id}")
def purchase(bill_id: str):
    return get_bill("purchase", bill_id)


@app.get("/sales")
def sales(limit: int = Query(50, ge=1, le=200), offset: int = Query(0, ge=0)):
    return list_bills("sale", limit, offset)


@app.get("/sales/{bill_id}")
def sale(bill_id: str):
    return get_bill("sale", bill_id)


@app.get("/stock/exchanges")
def exchanges(limit: int = Query(50, ge=1, le=200), offset: int = Query(0, ge=0)):
    return list_bills("exchange", limit, offset)


@app.get("/stock/exchanges/{bill_id}")
def exchange(bill_id: str):
    return get_bill("exchange", bill_id)
