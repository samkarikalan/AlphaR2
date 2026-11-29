# Rev2 — Tournament ↔ Scoreboard match sync on Cloudflare D1

## What is ready and what is not live

The Worker adapter, D1 schema, guarded migration tool, Rev2 app assets and regression tests are prepared. No Cloudflare D1 database has been created or bound by this workspace, no production match has been copied, and live traffic has not been switched. Cloudflare account deployment access is not configured here.

This phase moves tournament assignments, match scoring passwords, live/final scores, organizer actions and approvals to D1. Tournament setup can remain local with its existing optional Supabase backup. Ordinary rounds, club/player directory, login, device sessions and authorization still use Supabase. **This is not a fix for Supabase login availability. Existing authentication/authorization checks still need Supabase, including on match requests.** It is a focused replacement of match storage, not an offline authentication bypass.

## 1. Create the D1 database

In Cloudflare Dashboard → Storage & databases → D1, create `scs-tournament-matches-rev2`. Run/import `schema.sql` into this EMPTY database. The schema must be applied before any match traffic goes to it. Do not apply this SQLite file to Supabase.

Alternatively, in an authenticated Wrangler environment:

```
npx wrangler d1 create scs-tournament-matches-rev2
npx wrangler d1 execute scs-tournament-matches-rev2 --remote --file schema.sql
```

Add a D1 binding to the EXISTING `scs-app` Worker named exactly `MATCH_DB`. The example JSONC is a fragment to merge, not a replacement for existing Worker settings.

## 2. Configure and stage the Worker

Keep all existing Supabase/authentication/other bindings and secrets. Add:

- Plain variable `SCS_MATCH_STORE` = `supabase` initially.
- Plain variable `MATCH_STORE_ID` = `scs-d1-rev2-2026-11-29` (a unique identity for this database/cutover).
- Plain variable `SCS_MATCH_WRITES_PAUSED` = `1` for the migration window.
- Secret `MATCH_PASSWORD_KEY`: a base64-encoded 32-byte random key. It encrypts match passwords with AES-GCM. Back it up securely; losing/changing it without re-encryption makes existing passwords unreadable.
- Temporary secret `MATCH_MIGRATION_TOKEN`: a separate long random token used only for migration. Remove it after verification/cutover.

Generate each secret separately with a secure password generator or `openssl rand -base64 32`. Do not reuse the Supabase service-role key, a club password, or the same value for both secrets.

Deploy `SCS-Worker-Rev2.js` as the existing scs-app Worker, retaining its current route and secrets. It remains on Supabase match storage until you explicitly select D1. Match writes will pause while the variable is `1`; apps keep local pending work. Schedule this short window between matches and have organizers/scorers close active scoring views.

There is NO automatic fallback from D1 to Supabase for match data. Missing D1 bindings/key/schema fail visibly and retain client outbox work.

## 3. Export source, import and verify

Use Node 20+ on your own computer. Set `MATCH_MIGRATION_TOKEN` in that terminal environment to the temporary Worker secret. Keep the export outside your website/repository and outside shared folders: it contains match passwords as well as player/score data.

```
node migrate.mjs status https://scs-app.karikalan-indo.workers.dev
node migrate.mjs export https://scs-app.karikalan-indo.workers.dev /private/rev2-matches.json
node migrate.mjs import https://scs-app.karikalan-indo.workers.dev /private/rev2-matches.json
node migrate.mjs verify https://scs-app.karikalan-indo.workers.dev /private/rev2-matches.json
```

On Windows use a suitable private absolute file path. The export creates a new file and refuses to overwrite an existing backup. Unix file permissions are owner-only. Keep the temporary token and export private. The token-authorized migration route is the only route capable of exporting passwords across matches. Delete its secret after use.

Export needs the source Supabase database to respond. If it is unhealthy, wait for recovery or restore a verified backup first. **Do not cut over to an empty D1 database while existing matches/results/passwords remain only in Supabase.** Device history or a cached assignment is not a complete source backup.

Import preserves original match UUIDs, event IDs, fixture keys, source references, scores, winners, submitted/approved states and revision numbers. D1 encrypts passwords before storing them. Each imported record is atomic; if import stops, fix the issue and rerun. Identical records are skipped. Conflicting records are never overwritten. The occupied-court constraint also applies during import; do not delete or mark real matches approved merely to make import succeed.

The verify command compares EVERY imported match and its password, not just row counts. Source data remains untouched. Migration tools require match writes to be paused.

## 4. Upload the Rev2 app files

Upload files at the ZIP root to their existing relative paths. Include all five app entry pages and `sw.js` so the version reads Rev2 and the updated transport loads on every app. Other existing app assets/images must remain in place. Reopen/update Tournament and Scoreboard on every phone. **Do not clear app/site data**; it holds pending local work.

Only after verification passes:

1. Set Worker variable `SCS_MATCH_STORE` = `d1` while leaving writes paused.
2. POST `/tournament/live` with `{"action":"capabilities"}`. It must return `revision:"Rev2"`, `storage:"d1"`, `storeId:"scs-d1-rev2-2026-11-29"`, `directPublication:true` and `matchManagement:true`.
3. Confirm the same assigned/submitted/approved matches are visible on the organizer and scorer devices. Approved matches must remain locked.
4. Remove `MATCH_MIGRATION_TOKEN`; set `SCS_MATCH_WRITES_PAUSED` = `0`.
5. With an isolated test fixture, verify assignment, password prompt, live scoring, finish, server-confirmed receipt and organizer approval across two devices. Observe one pending offline submission/retry without changing a real approved result.

Client changes include namespaced match feed caches and visible reconnection when the authoritative store identity changes. Original IDs/revisions are retained so existing outbox jobs do not target new fixtures. Old unresolved occupied-court/invalid-data jobs are retained for review instead of endlessly repeating in the background.

## Rollback

Before D1 accepts new writes, it is safe to keep/return `SCS_MATCH_STORE=supabase` and resume source writes. Preserve the imported D1 copy for review.

After D1 accepts ANY new writes, do NOT just switch the flag back: Supabase will be stale. Pause writes, securely export D1, reconcile all new scores/approvals/passwords/operations and verify the target before changing authority. Keep both databases and local queues intact. Reverse reconciliation is not automated by this first-phase package.

## Validation

- Real Cloudflare D1 through Miniflare, including concurrent revision CAS and atomic rollback.
- Indexed club/cursor feed and unique active court occupancy.
- Passwords encrypted at rest; no passwords in ordinary match feeds; missing/wrong passwords rejected for scorer and organizer.
- One finished result, idempotent retries and immutable approvals (API and SQLite triggers).
- Reassign/unassign/manual result actions and stale publication generations.
- Guarded migration export/import, original IDs/revisions/approval locks and no silent overwrite.
- Actual separate organizer/Scoreboard browser contexts: Group/Team/KO publish, score, finish and approve using D1, with full tournament/session uploads stalled and Supabase match reads/RPCs forbidden.
- Rev1 regression suites cover existing authentication/routing, round scoring, local-first Save & Close, snapshot protection, match management and roster administration.

No production results/passwords were changed for these tests.
