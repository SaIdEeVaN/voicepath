-- 016: the scheme_documents columns the code has used since the web-ingest
-- work, which no earlier file created.
--
-- retrieval.ingest(), admin.py (list_sources, verify, reject) and corpus_sync
-- read and write source_url, source_domain, trust_tier, status, retrieved_at
-- and last_verified. They were added to the Supabase project by hand, so a
-- database built from db/ alone lacked them; this was found when the database
-- moved to Neon on 2026-12-13. Idempotent: on a database that already has the
-- columns, nothing changes.

alter table scheme_documents add column if not exists source_url text;
alter table scheme_documents add column if not exists source_domain text;
alter table scheme_documents add column if not exists trust_tier integer not null default 2;
alter table scheme_documents add column if not exists status text not null default 'active';
alter table scheme_documents add column if not exists retrieved_at timestamptz;
alter table scheme_documents add column if not exists last_verified timestamptz;

do $$
begin
  if not exists (
    select 1 from pg_constraint where conname = 'scheme_documents_status_known'
  ) then
    alter table scheme_documents add constraint scheme_documents_status_known
      check (status in ('active', 'pending_verification', 'rejected'));
  end if;
end $$;
