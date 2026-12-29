# Shelf

A fast, single-binary **Read-It-Later & Bookmark Archive** built with [Rain v0.0.7](https://github.com/abradburne/rain) and [Blood 0.0.25](https://github.com/anomalyco/blood).

## Highlights

- **Single 6.1 MB native binary** (`rain-app`) — zero external runtime, zero Redis, zero Node in production.
- **SSRF-safe background URL enrichment** (`fetcher.blood`) powered by [`blood-fetch`](https://github.com/jamesward/blood-fetch) (connected-socket IP checks on every redirect hop + TLS 1.2/1.3 fallback) and Blood 0.0.25's first-party `pkg/html` (`html.decode_entities`), run via `./rain-app fetch-worker` or `./rain-app fetch-once`.
- **Ranked full-text search** (`fts.blood`) across titles, tags, notes, summaries, URLs, and archived page excerpts — strictly scoped by `owner_id` on pure-Blood SQLite (`bsqlite`).
- **Compiled single-buffer SSR views** (`views/*.rain` on `pkg/html`): typed `{@item.safe_url:Url}`, `view_classes`, `view_url`, `{#param item:BookmarkCard}` zero-copy partial ([views/bookmark_card.rain](views/bookmark_card.rain)), drag-to-bar Bookmarklet, and live `/live/me` WebSocket in-place updates (`assets/shelf.js`).
- **Multi-tenant security & idempotency**: 10 co-located vertical slices (`slices/*.blood`) using compile-time `Authorized`, `write_once` idempotency, CSRF protection, rate limiting, and **39/39 `rain audit` checks (0 findings)**.
- **Daily link-rot sweep** (`jobs.blood`): durable `rain_jobs` schedule re-queues stale bookmarks for background re-verification.

## Measured Performance (Single Process, SQLite WAL, Apple Silicon)

| Workload | Throughput | p50 | p99 | RSS |
|---|---:|---:|---:|---:|
| `GET /_rain/live` (`c=64`) | **57,087 req/s** | 1.1 ms | 2.2 ms | 29.4 MiB |
| `GET /api/bookmarks` (auth + 50 rows JSON, `c=32`) | **4,541 req/s** | 5.2 ms | 24.7 ms | 32.0 MiB |
| `GET /api/bookmarks?q=systems` (ranked search, `c=32`) | **4,690 req/s** | 4.9 ms | 24.8 ms | 32.1 MiB |
| `GET /` (auth + 50-card SSR HTML, `c=32`) | **3,180 req/s** | 8.0 ms | 28.7 ms | 32.7 MiB |
| `POST /api/bookmarks` (CSRF + `write_once` + index, `c=16`) | **1,924 writes/s** | 3.4 ms | 24.3 ms | 33.3 MiB |

Idle RSS: **8.6 MiB** · Post-load RSS after 15,800 rows & 8 live WebSockets: **34.0 MiB** (**0 errors** across 405,000+ requests).

## Quickstart

Requires [Blood 0.0.25](https://github.com/anomalyco/blood) and [Rain v0.0.7](https://github.com/abradburne/rain):

```sh
blood pkg lock
rain test --brief --detail
rain audit
rain build

./rain-app migrate
./rain-app serve        # http://127.0.0.1:3000
./rain-app fetch-worker # background URL metadata & excerpt enricher
```

## Production Deploy

Systemd units and Caddy config live under `deploy/`:
- `deploy/rain-migrate.service`
- `deploy/rain-web.service`
- `deploy/rain-worker.service`
- `deploy/rain-fetch-worker.service`
- `deploy/app.env.example` & `deploy/Caddyfile.example`

See [BUILD_NOTES.md](BUILD_NOTES.md) for the honest build log and DX findings from building Shelf on Rain.
