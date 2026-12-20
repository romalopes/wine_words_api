# Phase 15 — Memory optimisation & report caching (2026-12-20)

Follow-up to the production restart of `wine_words_api` at **2026-12-20 10:52:15 UTC**
(instance `srv-danq8i6k1f9s739j1v00-mk2rv`).

## 1. What happened

The three dashboard report endpoints (`/analytics/summary`, `/analytics/top_content`,
`/analytics/timeseries`) were requested within 10 ms of each other (the dashboard's
`Promise.all`). The single Puma process (threads = 5, workers = 1) served all three
concurrently on a Render **starter** instance (0.5 CPU / 512 MB RAM).

The log shows the last thing `top_content` did before the instance was killed:

```
10:52:12.492  SELECT "articles".* FROM "articles" WHERE status='published' ORDER BY id ASC LIMIT 1000
10:52:12.692  14× User Load / Account Load          (per-row author lookup — N+1)
10:52:12.785  SELECT "reviews".*  FROM "reviews"  WHERE status='published' ORDER BY id ASC LIMIT 1000
10:52:15.112  ==> Instance ...-mk2rv restarted
```

No Rails exception, no 500, no graceful Puma shutdown: the process was terminated
externally mid-request. This is consistent with an OOM kill, though the Render
Events tab is the only place that can confirm it (see §7).

## 2. Root causes found

| # | Finding |
|---|---------|
| 1 | `Analytics::TopContent` loaded **every** authorised Article/Review/Wine as full ActiveRecord records (`SELECT *`, 1000-row batches) including the large HTML text columns (`articles.body`, `reviews.comment`) that the endpoint never returns, then did one `user` + `account` load per row. |
| 2 | Per-metric queries ran **once per content type** (×3), each preceded by an `ids.empty?` EXISTS probe: `summary` 34 SQL statements, `top_content` 28, `timeseries` 6 → **68 statements per dashboard load**. |
| 3 | `summary` and `top_content` recompute the same five metrics (views, unique viewers, likes, comments, replies) over the same scans. |
| 4 | No caching: every page/sort/filter interaction replayed the whole set. The dashboard's single `fetchAll` fired **all three** requests on every control change, even when `sort`/`page`/`include_zero_views`/`grouping` could only affect one of them. |
| 5 | `resolve_period` ran `SELECT MIN(viewed_at) FROM analytics_events WHERE accepted` on every analytics request (3× per dashboard load). |
| 6 | **`config/puma.rb` truthiness bug**: `plugin :solid_queue if ENV["SOLID_QUEUE_IN_PUMA"]` — the web service sets the *string* `"false"`, which is truthy in Ruby, so the plugin still loaded and forked a Solid Queue supervisor **inside the web instance** on top of the dedicated `wine-words-worker` service. |
| 7 | The analytics endpoints ignore `content_type` (summary/timeseries) and `grouping` (summary/top_content) but the frontend sent every param to every endpoint. |
| 8 | `include_zero_views=false` is sent by the frontend as the string `"false"`, and `TopContent` used `@params[:include_zero_views].present?` — `"false"` is present? → the "Include items with zero views" unchecked state had no effect. Fixed with an `ActiveModel::Type::Boolean` cast (mirrored in the cache key). |

## 3. Changes

### Backend

- **`app/services/analytics/top_content.rb`**
  - Row projections only (`id`, `title`/`name`, `published_at`/`created_at`, `user_id`) — no `body`/`comment` text blobs, no wide-record AR objects.
  - `include_zero_views` is cast as a real boolean, so `"false"` excludes zero-view items (previously every non-blank value meant "include").
  - One batched author query (`User.where(id: …).includes(:account)`) instead of one per row.
  - One grouped query per metric across all three content types (branches OR'ed, each semi-joining its role-scoped id subquery), keyed by `[type, id]` so per-item values are unchanged; dropped the `ids.empty?` probes and the id `pluck`.
  - 28 → **10** SQL statements.
- **`app/services/analytics/summary.rb`**
  - One query per metric via the same OR-merged branches: 15 counts + 15 EXISTS probes + 3 `content_count` counts → **5 + 3**.
  - Unique viewers keep their existing definition (distinct identities per content type, summed) by grouping the distinct count on `viewable_type` and summing the groups.
  - 34 → **9** SQL statements (30d; 8 for other ranges).
- **`app/services/analytics/timeseries.rb`**
  - Dropped the three `ids.empty?` EXISTS probes (an empty id subquery simply matches no rows). 6 → **3** SQL statements. Bucketing logic untouched.
- **`app/controllers/api/v1/analytics/reports_controller.rb`**
  - 60-second `Rails.cache` (Solid Cache in production) for `summary`, `top_content` and `timeseries`. Cache key = endpoint + user id + scope label + resolved period window (`token`, `start_at`, `end_at` truncated to seconds) + only the params the endpoint actually reads (`sort`, `direction`, `page`, `per_page`, `include_zero_views` for top_content; `grouping` for timeseries). Results never cross users/roles.
  - 5-minute cache (with `skip_nil`) for `MIN(viewed_at)` used by `resolve_period`.
- **`config/puma.rb`**
  - `plugin :solid_queue if ENV["SOLID_QUEUE_IN_PUMA"].to_s.strip.casecmp("true").zero?` — only an explicit `"true"` enables in-Puma jobs; the web instance stops forking a Solid Queue supervisor. Jobs keep running in the dedicated `wine-words-worker` service (`bin/jobs`).

### Frontend

- **`src/components/analytics/AnalyticsDashboard.tsx`**: one `fetchAll` (`Promise.all`) replaced by three independent fetches with narrow dependencies — `summary` (period), `timeseries` (period + grouping), `top_content` (period + content type + sort + direction + page + per_page + zero-view filter). Paging/sorting/filtering the table no longer re-requests `summary`/`timeseries`.
- **`src/components/analytics/AnalyticsDashboard.test.tsx`**: updated expectations + asserts `summary`/`timeseries` are **not** re-requested on content-type/zero-view changes.

## 4. Measured results (dev data, deterministic in-transaction seed)

| Operation | Queries before | Queries after | Output |
|---|---|---|---|
| `Summary` (30d) | 34 | **9** | byte-identical |
| `Summary` (7d / custom range) | 33 | **8** | byte-identical |
| `TopContent` (include zero) | 28 | **10** | byte-identical |
| `TopContent` (no zero / sorted / 7d) | 28 | **10** | byte-identical |
| `Timeseries` (day / week) | 6 | **3** | byte-identical (apart from `bucket_end` = `now`) |
| `ContentDetail` | 12 | 12 | untouched |
| **Dashboard load total** | **68** | **22** (–68 %) | |

## 5. Verification performed

- **Byte-identical outputs** — a verification script seeded deterministic data inside a
  rolled-back transaction, ran all services before and after the change, and diffed the
  JSON payloads (identical apart from `period.end_at` / last `bucket_end`, which track
  "now").
- **Concurrency** — three threads calling `summary` + `top_content` + `timeseries`
  simultaneously (own DB connection, own `Scope`), 3 rounds; every round matched the
  sequential baseline.
- **New specs**
  - `spec/services/analytics/reporting_services_spec.rb` (14 examples): Summary totals,
    rejected / out-of-window / deleted-comment exclusions, 7d token, custom date range,
    zero-denominator flag, per-type unique-viewer semantics, TopContent ranking and
    per-item metrics, include-zero filtering (including the string `"false"` case),
    deterministic pagination, engagement sorting, reviewer scoping, Timeseries
    day/week bucketing, and **query budgets** (`<= 10 / <= 12 / <= 4`).
  - `spec/requests/api/v1/analytics/reports_caching_spec.rb` (6 examples): repeated
    requests served from cache; cache isolation per user, pagination, zero-view filter
    and period.
- **Full backend suite**: 1963 examples, 52 failures — the same 52 pre-existing failures as
  on `HEAD` (mail sender, log model, ingestion timing/ActiveJob, misc), none in the
  analytics reporting code.
- `rails zeitwerk:check` OK; RuboCop clean on touched files; frontend
  `AnalyticsDashboard` + `useAnalyticsBeacon` tests (11) and `npm run build` OK.

## 6. Remaining memory risks

| Risk | Status / mitigation |
|---|---|
| `TopContent` still loads **all** authorised rows (projected columns) into Ruby and sorts/paginates in Ruby. O(n log n) on ~5 narrow columns per row — negligible at the current content volume, but grows linearly with content. | Acceptable for now; if the catalogue grows 10×, move sort + pagination into SQL (`ORDER BY` + `LIMIT/OFFSET` over a UNION of id/metric subqueries). |
| `Timeseries` plucks every accepted event `(viewed_at, identity)` in the window and buckets in Ruby (O(buckets × events)). | Bounded by event volume (2 columns per event); revisit if a period holds > ~100k events (SQL `GROUP BY` bucketing would then be warranted). |
| `ContentDetail` and `wine_insights` are **not** cached (only the three dashboard reports are). | Fine today (single-item / small result sets); add the same `cached_report` wrapper if they show up hot. |
| Analytics cache TTL is 60 s: dashboards can be up to a minute stale. | Deliberate trade-off; the metric dictionary does not promise real-time. |
| Web instance is still a **512 MB** starter tier running Rails + Puma(5 threads) + Thruster + Sentry. The analytics fixes remove the big spikes, but any future feature that loads wide records on request threads can trigger the same failure. | Keep projections (`select`) for list endpoints; consider `standard` (1c-2g) if restarts recur. |
| Solid Queue still runs in the *worker* service with `JOB_CONCURRENCY=3` (3 processes × 3 threads + dispatcher). | Separate 512 MB service, not affecting the web instance; could be reduced to 1 process for low-volume mail jobs. |

## 7. Render configuration

- **Confirmed by docs**: Render's legacy web plan `starter` = **0.5 CPU / 512 MB RAM** —
  the tightest paid tier, which is why the analytics spikes killed the instance.
- **Verified in code**: with `SOLID_QUEUE_IN_PUMA="false"` (web env var) the Puma plugin
  previously still loaded (truthy string). Fixed in `config/puma.rb`; the web service now
  only serves HTTP.
- **Recommended (`render.yaml`, no paid upgrade needed)**:
  - Web service: `WEB_CONCURRENCY: "1"` (already), `RAILS_MAX_THREADS: "5"` (already),
    `SOLID_QUEUE_IN_PUMA: "false"` (already, now effective), health check path `/up`
    (already in `render.yaml` — **confirm the dashboard service actually uses it**, the
    10:52 boot log shows the platform probing `/` and getting a 502 while Puma was still
    starting).
  - Worker service: unchanged (`bin/jobs`, starter).
  - Optional if restarts recur after this deploy: move the web service to the next tier
    (`standard`, 1 CPU / 2 GB) — the only paid change that would be needed.

## 8. Deployment & monitoring checklist

1. Deploy (`git push` → Render auto-deploy) — migrations: none required.
2. Confirm in the deploy log: `==> Booting Puma` then **no** `SolidQueue-… Started supervisor`
   lines in the web service anymore (they should only appear in `wine-words-worker`).
3. Open the analytics dashboard as Admin; watch the Render log for one dashboard load and
   confirm:
   - `top_content` executes `SELECT … id, title, published_at, user_id FROM "articles"`
     (no `SELECT "articles".*`, no `LIMIT 1000` batches);
   - request total drops to roughly 9 / 10 / 3 SQL statements for summary / top_content /
     timeseries;
   - reloading within 60 s returns the cached payload (no analytics queries at all).
4. Watch Render → service → **Events** and **Metrics** (memory) for 24 h:
   - Events: confirm the 2026-12-20 10:52:15 UTC restart reason (Out of memory vs Health
     check failed) — record it in this doc.
   - Memory graph: should stay flat during dashboard usage; note the peak.
5. If another restart occurs: check the Events tab reason first, then `wine_words_api`
   logs for the last request before the kill, and capture instance memory before changing
   plan/tier.
6. If further headroom is needed (in order, no new paid service): extend caching to
   `wine_insights`/`content_detail`, reduce `wine-words-worker` `JOB_CONCURRENCY` to 1,
   then consider `standard` for the web service.

