create table if not exists public.ai_scan_results (
  id uuid primary key default gen_random_uuid(),
  user_id uuid not null references auth.users(id) on delete cascade,
  scan_type text not null check (scan_type in ('medicine', 'invoice')),
  raw_text text not null,
  result jsonb not null,
  created_at timestamptz default now()
);

create index if not exists idx_ai_scan_results_user_id
on public.ai_scan_results using btree (user_id);

create index if not exists idx_ai_scan_results_scan_type
on public.ai_scan_results using btree (scan_type);

grant select, insert, update, delete on public.ai_scan_results to service_role;
