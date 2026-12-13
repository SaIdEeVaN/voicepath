# Database

Postgres with `pgvector` -- Neon since 2026-12-13, Supabase before. Apply the
files **in order** — each one assumes the previous has run.

Outside Supabase, create the two roles its grants name before `004`:

```sql
create role anon nologin;
create role authenticated nologin;
```

```bash
psql "$DATABASE_URL" -f db/001_schema.sql
psql "$DATABASE_URL" -f db/002_functions.sql
psql "$DATABASE_URL" -f db/003_seed.sql
psql "$DATABASE_URL" -f db/004_policies.sql
```

Or paste each file into the Supabase SQL editor, in the same order.

Then compute the taxonomy embeddings — semantic normalization does nothing until
`skill_taxonomy.embedding` is populated:

```bash
cd backend
python -m app.scripts.embed_taxonomy
```

## Files

| File | Contents |
|---|---|
| `001_schema.sql` | All tables from PRD §3, plus constraints, indexes and the `updated_at` trigger |
| `002_functions.sql` | `match_skill_taxonomy` (vector search), `scheme_skill_vectors` (N+1 avoidance), `purge_expired_audio` (privacy safety net) |
| `003_seed.sql` | 43 taxonomy skills + 16 Salem/Erode schemes. Idempotent. |
| `004_policies.sql` | RLS. Catalogues are public-read; every personal-data table is unreachable by anon keys. |
| `005`–`009` | Documents corpus, the schemes rename, match language, document URLs. |
| `010_national_schemes.sql` | `schemes.skill_match`; 24 more skills (PM Vishwakarma's trades, street vending, sanitation work…); 11 national schemes quoted from their official releases. Generated from `backend/app/data/catalogue.py`. Idempotent. |
| `011_more_skills.sql` | Three skills people described that nothing could place (engine repair, pharmacy, medicine sales), and the phrases they used as aliases of Engine Diagnostics. Generated from `catalogue.py`. Idempotent. |
| `012_no_voice_clips.sql` | Clears `audio_retained` flags the removed passport toggle left behind -- recordings are never kept. Idempotent. |
| `013_session_keys.sql` | `sessions.key_hash`: the SHA-256 of each session's secret key. Apply **before** the code that writes it. Idempotent. |
| `014_scheme_kinds.sql` | `schemes.kind` and `schemes.details`. Idempotent. |
| `015_small_embeddings.sql` | Both `embedding` columns resized to 384 and cleared. |
| `016_scheme_document_sources.sql` | The `scheme_documents` source and review columns the code uses but no earlier file created. Idempotent. |

New skills have no embedding until one is computed. The API does that itself
on startup (`services/corpus_sync.py`), along with ingesting any new text file
in `backend/data/scheme_docs` and filling document URLs newly recorded in
`sources.json` -- so after applying a seed file, restarting the API is enough.
`embed_taxonomy` and `ingest_documents` still work by hand.

## Notes

**Embedding dimension is 384** (`multilingual-e5-small`, since
`015_small_embeddings.sql`; it was 768 for `multilingual-e5-base`). The size lives
in the two `embedding` columns only -- the vector functions take any size since
015. To change models, write a migration like 015 that resizes and clears both
columns, set `EMBEDDING_MODEL` and `EMBEDDING_DIMENSION`, and re-measure the
thresholds with `python -m app.scripts.measure_embeddings`. The API refuses to
embed while the columns and `EMBEDDING_DIMENSION` differ, and refills cleared
vectors by itself once they agree.

**The browser never connects to Postgres.** The FastAPI backend holds `DATABASE_URL`
and is the only database client. RLS is a containment measure for leaked anon keys,
not the primary access control — that is the API.

**Re-running the seed is safe.** `003_seed.sql` uses `on conflict` throughout, so it
updates in place rather than duplicating.

**Audio retention.** `sessions` carries a check constraint that makes `audio_url`
non-null *only* when `audio_retained` is true, so the PRD §7 rule is enforced by the
database and not just by application code. Schedule the purge as a safety net:

```sql
select cron.schedule('purge-audio', '0 3 * * *', $$select purge_expired_audio(90)$$);
```
