# Shelf-Rain Build & DX Notes

Honest log of building **Shelf** (a real-world Read-It-Later & Bookmark Archive with SSRF-safe outbound URL fetching, full-text search, live WebSockets, bookmarklet, and systemd deploy units) on **Rain `v0.0.6`** + **Blood `0.0.25`**.

---

## Measured Results
- **Release binary (`rain-app`)**: **6.1 MB** (single static-style native executable containing HTTP/WebSocket server, pure-Blood SQLite `bsqlite`, migrations, SSR `pkg/html` views, `blood-fetch` HTTP(S) client with TLS 1.2 + TLS 1.3 fallback, and durable job/fetch workers).
- **Request latency (live SQLite)**: **123–201 µs** (`through_journal_us` on `GET /`, `POST /api/bookmarks`, `GET /api/bookmarks?q=...`).
- **Idle / active RSS**: **~9.2 MiB** idle → **~29.9 MiB** after Argon2/PBKDF2 registration + writes.
- **Test & Security Audit**: **64/64 tests passed** (`0` failed, `0` refused) · **`rain audit`: 39/39 checks passed across 10 custom routes, 0 findings**.
- **Live outbound fetch**: `./rain-app fetch-once` fetched `https://example.com` over real TLS via `blood-fetch`, extracted `"Example Domain"` + readable body excerpt, indexed it for full-text search, and rendered it on `GET /`.

---

## Biggest Wins (What Felt Effortless)
1. **Batch `rain intent apply` is a superpower**:
   - 2 models + 5 indexes + 1 composite unique index generated in 1 JSON call (<1s).
   - 10 API vertical slices (`slices/*.blood`) + OpenAPI `web.json` + `gen/rain_contract.blood` + `gen/rain_client.ts` generated in 1 JSON call and passed `blood check` immediately.
2. **Third-party Blood `0.0.25` ecosystem (`blood-fetch`) worked out of the box**:
   - Adding `github.com/jamesward/blood-fetch` took 1 `Dep` + 1 `Grant` in `package.blood`, locked in ~3 seconds, and gave us SSRF-safe connected-socket IP checks + TLS 1.2 fallback for free.
3. **`rain views` + `pkg/html` (`v0.0.6`) feels rock solid**:
   - Typed `{@item.safe_url:Url}`, `view_classes`, `view_url`, `ViewHome` props struct, and `{#each}` loops compiled cleanly on the first pass with zero XSS footguns.
4. **`rain audit` + `rain probe` caught real contract mismatches immediately**:
   - Caught our `DELETE` routes returning `200` instead of OpenAPI `204`, `refetchBookmark` returning `200` instead of `201`, and short test `Idempotency-Key` values (`< 16` chars) in one 17-second run.

---

## Friction Points & Concrete Rain `v0.0.7` Improvements Discovered
1. **`perform_job` runs inside `sql.tx_write` with only `{ sql.Db, std.sys.Clock }`**:
   - **Problem**: Any real-world background job doing outbound I/O (URL fetching, webhooks, email, LLM calls) cannot run inside `perform_job` — both because `Net`/`TlsRoots`/`Dns` aren't provided and because holding a SQLite write transaction open during a 15s network call would stall the database.
   - **Workaround**: Added `fetch-worker` / `fetch-once` commands in `main.blood` + `deploy/rain-fetch-worker.service` that claim work, fetch outside any transaction, and commit in a short write tx.
   - **Rain `v0.0.7` idea**: Add an optional `perform_io_job(job, now)` hook in `jobs.blood` invoked *outside* `sql.tx_write` with network capabilities (or a first-class `--io-worker` pattern).
2. **SQLite `bsqlite` does not include C `fts5` virtual tables**:
   - **Problem**: `CREATE VIRTUAL TABLE ... USING fts5(...)` fails at runtime with `sql.Error (tag 1)` on Blood's pure-Blood `bsqlite` engine.
   - **Workaround**: Built a zero-extension `bookmark_search` table with multi-token weighted ranking (`title > tags > notes > summary > url > excerpt`) in `fts.blood`. Works identically on `bsqlite` and PostgreSQL!
   - **Rain `v0.0.7` idea**: Note this clearly in `SKILL_TEXT` / `AGENT_WORKFLOWS.md` (and consider a built-in pure-SQLite search helper).
3. **`rain verify` refuses to run on stock Blood `0.0.25` (`check_faults == 0`)**:
   - **Problem**: Stock Blood `0.0.25` doesn't yet advertise Codex's `check_faults: 1` capability, so `rain verify` exits with `compiler_capability_missing` even though `blood check`, `rain test`, and `rain audit` all work!
   - **Rain `v0.0.7` idea**: Fall back to stock `blood --json check` when `check_faults == 0` (just like `rain test --affected` now falls back to `blood show --callers`!), instead of hard-blocking `rain verify`.
4. **`rain audit` `index_hints` false-positive on `INTEGER PRIMARY KEY`**:
   - **Problem**: `audit_missing_indexes` flagged `bookmark_search.bookmark_id` even though it is declared `INTEGER PRIMARY KEY`.
   - **Rain `v0.0.7` idea**: Skip columns that are `PRIMARY KEY` in `sqlite_master` DDL inspection.
5. **Minor DX papercuts**:
   - `Shelf` pluralized to `shelfs` (naive `+s`).
   - `test_get` / `test_post_json` return `http.TestReq` (need `http.call_req(...)`), whereas `as_user` calls `http.call_req` directly — unifying or adding a `register_test_user` helper in `WebTests` would save ~15 lines per app.
   - `blood lint` emits `unused_needs` advice on generated `slices/*.blood` stubs (because `rain_contract.blood` passes uniform capability rows). Generating a default `blood-lint.json` or trimming unused `needs` in slice stubs would keep `blood lint` at 0 findings out of the box.
