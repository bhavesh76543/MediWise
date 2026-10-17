# Desktop database and sync contract

`schema.sql` mirrors the nine Supabase `public` tables. PostgreSQL is the source
of truth for customer records and the final stock quantity. The desktop SQLite
database is a local working copy, not an independent customer database.

## Lossless field mapping

| Supabase | SQLite | Rule |
| --- | --- | --- |
| `uuid` | `TEXT` | Lowercase, hyphenated UUID; retain the same ID on both sides. |
| `numeric(12,2)` | `TEXT` | Canonical decimal such as `150.00`; parse with Python `Decimal`, never float. Maximum absolute value is `9999999999.99`. |
| `integer` | `INTEGER` | Signed 32-bit range; quantities are further validated by business rules. |
| `date` | `TEXT` | ISO `YYYY-MM-DD`. |
| `timestamptz` | `TEXT` | UTC ISO 8601 with six fractional digits and `Z`; convert to UTC on import/export. |
| `text` | `TEXT` | Preserve null versus empty string. |

SQLite's column affinity is not PostgreSQL type enforcement. The desktop API
must validate UUIDs, decimals, dates, timestamps, and quantity rules before
every write and before sending records to Supabase. SQLite's timestamp defaults
have millisecond resolution padded to six digits; cloud timestamps must be
preserved when downloaded. `user_id` maps to the Supabase Auth UUID, but there
is no local `auth.users` foreign key.

## Sync rules to implement

1. On first sync, download cloud records for the signed-in user with their
   original IDs. Do not create new IDs for downloaded records.
2. Save each offline sale, purchase, adjustment, or medicine edit locally in
   one SQLite transaction with a unique operation ID in a **local-only outbox**.
   Never upload the entire local `medicines.quantity` as a replacement value.
3. On reconnect, send pending operations to an authenticated FastAPI endpoint.
   The server must apply each operation **once**, in a PostgreSQL transaction:
   check ownership and stock, write bill/items/stock transaction, update stock,
   and record the operation ID for retry deduplication. IDs for new medicines
   and bills are generated offline and reused on retry.
4. After acknowledgement, download authoritative cloud changes and update
   SQLite. Mark an outbox operation complete only after the server confirms it.
   Resume safely after network interruption.
5. If two devices edit the same medicine details, compare a cloud revision/base
   version and request review on conflict; do not use last-write-wins for stock.
   If an offline sale exceeds the stock available when it syncs, keep it pending
   for review instead of silently reducing stock below the allowed level.

The local outbox is implemented for medicine add, edit, and delete, plus
purchase bills, sale bills, and manual adjustments. Each
operation is saved with its local rows in one SQLite transaction. If
`MEDIWISE_USER_ID` is set before the first run, it becomes the local owner ID;
otherwise the offline backend generates a provisional owner UUID. That
provisional ID must be linked to a real Supabase Auth user before any sync.
The cloud idempotency storage, sync API, initial download, and conflict review
UI are **not implemented yet**. `updated_at` is useful for display and
incremental reads but is not a reliable conflict version by itself. Until this
pipeline is built and tested, the schemas are compatible for data conversion,
but offline-to-cloud sync is not ready.
