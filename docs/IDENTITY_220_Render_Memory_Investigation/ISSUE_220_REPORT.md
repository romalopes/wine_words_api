# Issue #220 — Wine Words: Render memory consumption investigation and fixes

**Repository:** https://github.com/romalopes/wine_words_api
**Issue:** https://github.com/romalopes/wine_words_api/issues/220
**Branch/commit investigated:** `main` @ `21ca192` (all findings re-verified against the
deployed configuration, not the issue's description).
**Constraint honoured:** no new Render service, no plan upgrade, no removed jobs/recurring tasks,
no API contract changes.

---

## 1. Verified runtime topology (the issue's premise was stale)

The issue states "Puma and Solid Queue currently run within the same Render Web Service".
That was true when the earlier investigation (issue #219) started; it is **no longer the case**:

| Fact | Evidence |
| --- | --- |
| The web service runs **Thruster + one Puma process**. `WEB_CONCURRENCY=1` is mapped by `config/puma.rb` to `workers 0` (single mode) — a `WEB_CONCURRENCY=1` cluster of one master + one worker is explicitly avoided | `config/puma.rb:52-60`, `render.yaml:62-65` |
| The Puma Solid Queue plugin only loads on an **exact** `"true"`; the blueprint sets `"false"` | `config/puma.rb:44`, `render.yaml` (single occurrence — the duplicate-key problem from #219 is gone) |
| Jobs run in the dedicated `wine-words-worker` service via `bin/jobs` | `render.yaml` worker service block |
| **YJIT is not enabled anywhere** — no `RUBY_YJIT_ENABLE`, no `--yjit` in `Dockerfile`, `render.yaml`, `.env.production` or any config. Ruby 3.4 is opt-in for YJIT, so YJIT contributes **zero** memory overhead (and zero benefit) today | repo-wide grep |

### OS processes and threads (verified against solid_queue 1.7.0 source)

*Worker service (fork supervisor, `SOLID_QUEUE_SUPERVISOR_MODE` default `:fork` in
`SolidQueue::Configuration#default_options`; `ForkSupervisor` forks one child per configured process):*

| Process | Threads | Baseline heap |
| --- | --- | --- |
| Supervisor | 1–2 | full Rails 8.1 app, eager-loaded |
| Dispatcher (`polling_interval: 1`, `batch_size: 500`) | 1 + heartbeat | own heap growth from dispatch work |
| Worker (`threads: 2`, `processes: 1`) | 2 execution + poller + heartbeat | own heap growth from job payloads |
| Scheduler (1, because `recurring.yml` defines tasks) | 1 + poller | own heap growth; runs `clear_solid_queue_finished_jobs` hourly |

**4 Rails processes on a 512 MB (Render starter) instance** — each boot ~200–300 MB class, with
copy-on-write sharing that decays as each child dirties its own pages. This is the most plausible
cause of repeated worker-service restarts.

*Web service:* Thruster (small Rust proxy) + Puma single process, 5 request threads. No Solid Queue.
Restart pressure here comes from **request peaks**, not process count (finding F2).

### Process duplication?

Not duplicated in code. Residual risk: the Render dashboard's env vars override the blueprint, so
`SOLID_QUEUE_IN_PUMA=true` left over in the dashboard would re-fork a supervisor into Puma.
`Diagnostics::ProcessSampler` / `GET /api/v1/health/processes` make this visible at runtime.

---

## 2. Findings, ranked by severity × confidence

| # | Severity | Confidence | Finding |
| --- | --- | --- | --- |
| F1 | High | High | **Reviews list N+1**: `ReviewListSerializer` reads `wine.grapes` / `wine.regions`, but no caller preloaded them → **2 queries per card** (40 extra per 20-row page; matches the "51 queries" production log). Affected `#index`, `#grouped`, `#my_reviews`, and the `q=` search path. |
| F2 | High | High | **Unpaginated `/api/v1/reviews`**: without `page` the whole legacy array is serialized. The React `LinkReviewDialog` sent `per_page=8` **without `page`** on every debounced keystroke → the server returned every matching review (~18k rows in production data) serialized with F1's N+1 inside. Peak-RSS OOM trigger on the 512 MB web service. |
| F3 | High | Medium-High | **Worker service = 4 Rails processes in 512 MB** (fork supervisor). Confirmed process model from the gem; magnitude needs the RSS sampler history (only deployed 2026-12-31). |
| F4 | Medium | High | **`#my_reviews` wine-image probe**: `wine_image_url` called `wine.images.any?` on an unloaded association → an EXISTS query per card. |
| F5 | Medium | High | **Looser concurrency than needed**: Puma 5 threads; dispatcher polling every 1 s with 500-row batches; 2 worker execution threads. All valid keys in solid_queue 1.7 (`DISPATCHER_DEFAULTS` / `WORKER_DEFAULTS` / `SCHEDULER_DEFAULTS` verified). |
| F6 | Low | High | Bounded per-process caches already fixed in #219 (rack-attack 16 MB `MemoryStore`; `ImageAttributes::SIGNED_URL_CACHE` 16 MB). No unbounded growth found: jobs use `find_each`/`in_batches`, roles are association-cached, `SolidQueue::Job.clear_finished_in_batches` deletes in batches. |
| F7 | — | High | **Observations, deliberately not fixed here** (AGENTS.md rule 8 — unrelated cleanup): `#index`'s `search_with_similarities` / `Review.advanced_search` rebuild the relation and silently drop filters applied earlier (`category_id`, `uncategorised`, `source`, `deadline`, `@vintage`). Functional, not memory. Worth a separate issue. |

**Monitoring (issue item 5)** — already largely in place from #219 and extended here:
`Diagnostics::ProcessSampler` (per-process RSS + GC every 60 s), `GET /api/v1/health/processes`
(process table). Added in this change: Puma request-concurrency counters in the sample line, and a
slow-job log line with duration + RSS + GC (`SLOW_JOB_LOG_MS`). No new dependencies.

---

## 3. Changes made

### Code

1. **`app/controllers/api/v1/reviews_controller.rb`**
   * New `REVIEW_LIST_PRELOADS` — one nested preload (`categories`, review images,
     `vintage -> wine -> [grapes, regions, wine images]`) applied to `#index`, `#grouped_payload`,
     `#my_reviews` and `#search_with_similarities`. The parents are already eager-loaded, so the
     Preloader skips them and each request costs **exactly two extra statements** (grapes, regions)
     regardless of page size — fixes F1, F4.
   * `page_params` override: `per_page` without `page` implies `page: 1` (capped at
     `Api::Paginatable::MAX_PER_PAGE`). No `page` **and** no `per_page` keeps the legacy full-array
     contract for form pickers — fixes F2, scoped to this controller so no other endpoint changes
     shape.
2. **`app/serializers/review_list_serializer.rb`** — memoised `wine` (mirrors `ReviewSerializer`):
   `as_json` reads the wine five times and `wine_image_url` a sixth — F1/F4 support, no payload
   change.
3. **`app/services/diagnostics/process_sampler.rb`** — `puma:` key in the sample
   (`running` / `backlog` / `pool_capacity` / `max_threads` / `requests_count`), `nil` outside Puma.
4. **`config/initializers/slow_job_logger.rb`** (new) — one JSON line per Active Job over
   `SLOW_JOB_LOG_MS` (default 1000, 0 disables): class, queue, id, duration, RSS, GC counters.
   Fires via `perform.active_job`, so it works under `bin/jobs` and the in-Puma plugin alike.

### Configuration

5. **`config/queue.yml`** (the issue's conservative start): dispatcher `batch_size: 100`,
   `polling_interval: 5`; worker `threads: 1`; scheduler untouched (one scheduler, 5 s default).
   Validated with `bin/jobs check` → *"Solid Queue configuration is valid."*
   Accepted trade-off: an enqueued job can wait up to ~5 s before dispatch.
6. **`render.yaml`**
   * Web: `RAILS_MAX_THREADS` 5 → 3 (DB pool stays 5 via the `database.yml` floor). Fewer
     simultaneous large payloads at peak; corrected the stale `# keep at 2` comment.
   * Worker: `SOLID_QUEUE_SUPERVISOR_MODE=async` — **the big one**: dispatcher/worker/scheduler run
     as threads inside **one** Ruby process instead of forking four Rails heaps into 512 MB.
     Documented Solid Queue 1.7 feature (`bin/jobs --mode async`); `processes`/`JOB_CONCURRENCY`
     are ignored in this mode. Accepted trade-off: no process isolation between queue roles — a
     hard-crashing job takes the supervisor down and Render restarts the container; claimed jobs of
     dead processes are released on heartbeat prune, so nothing is lost.
   * Worker: `SLOW_JOB_LOG_MS=1000`.

### Frontend (`wine_words`)

7. **`src/components/LinkReviewDialog.tsx`** — search now sends `page: 1` alongside `per_page: 8`
   (belt-and-braces with the API-side guard).

### Expected impact

| Endpoint | Before | After |
| --- | --- | --- |
| `GET /api/v1/reviews?page=1&per_page=20` | ~45+ queries (2 per card + per-row probes) | ~8 queries total |
| `GET /api/v1/reviews?query=x&per_page=8` (no page) | **entire matching table**, 2 queries per row | 8 rows, ~8 queries |
| `GET /api/v1/reviews/grouped` | 2 queries per card | +2 queries per request |
| `GET /api/v1/reviews/my_reviews` | 2 queries per card + 1 EXISTS per card | +2 queries per request |
| Worker service memory | 4 × Rails heap on 512 MB | 1 × Rails heap |

---

## 4. Tests

* New `spec/requests/api/v1/reviews_index_spec.rb` — paginated envelope, contract keys
  (grapes/regions/wine context), **query-count assertions** (`grapes`/`regions` once per request,
  no per-row `users`/`accounts`/`vintages`/`wines` SELECTs — same
  `ActiveSupport::Notifications.subscribed(…, "sql.active_record")` convention as
  `reviews_grouped_spec`), `per_page`-without-`page`, per_page cap, legacy-array contract, and the
  `q=` search path preload.
* New `spec/serializers/review_list_serializer_spec.rb` — payload contract, liked-set handling,
  50-char comment preview, imageless-wine fallback.
* Extended `spec/services/diagnostics/process_sampler_spec.rb` — `puma:` nil outside Puma, Puma
  counters when a launcher is registered.
* Pre-existing, unrelated failure (reproduced 3/3 on a clean tree at `HEAD` via `git stash`):
  `spec/requests/api/v1/articles_show_reviews_spec.rb:44` — two presigned disk URLs signed across a
  1-second boundary compare unequal (time-flake; that path serializes reviews inline in
  `ArticleSerializer` and touches none of this change's code).

## 5. RuboCop

Changed files: `7 files inspected, 0 offenses` after safe autocorrection
(3 × `Layout/TrailingEmptyLines` on the new files, fixed with `rubocop -a`).

## 6. Deployment and rollback plan

1. **Deploy order**: one deploy ships both services (same commit, `autoDeploy: true`). The worker's
   env changes (`SOLID_QUEUE_SUPERVISOR_MODE`, `SLOW_JOB_LOG_MS`) and `config/queue.yml` take effect
   when the worker restarts; the web changes when Puma restarts. No migrations;
   `releaseCommand: bin/rails db:prepare` is a no-op.
2. **First minutes after deploy**: watch for
   * worker logs: a single `solid-queue-supervisor` procline (no separate dispatcher/worker/scheduler
     processes) and `process_memory` lines with `puma: null`,
   * `GET /api/v1/health/processes`: `totals.process_count` should drop from 4 to 1 on the worker,
   * web logs: `process_memory` with `puma: {"max_threads":3,...}`.
3. **Rollback** (all reversible by config revert, no data changes):
   * remove `SOLID_QUEUE_SUPERVISOR_MODE` → worker returns to fork mode (4 processes);
   * `config/queue.yml` → previous values (`batch_size: 500`, `polling_interval: 1`, `threads: 2`);
   * `render.yaml` `RAILS_MAX_THREADS` back to `5`;
   * `slow_job_logger.rb` ships enabled; set `SLOW_JOB_LOG_MS=0` or delete the file to remove it;
   * the controller/serializer changes are behaviour-preserving except the documented
     `per_page`-without-`page` pagination change — revert the `page_params` override and
     `LinkReviewDialog.tsx` if any other consumer depended on the legacy behaviour.
4. **Success criteria** (compare with the pre-deploy `process_memory` lines):
   * worker RSS well below the 512 MB limit at steady state, no OOM restarts over a full week;
   * `GET /api/v1/reviews` ActiveRecord time drops materially (fewer round trips);
   * no `"event":"slow_job"` line with `rss_mb` climbing across samples.

## 7. What still needs production evidence

* Render **events/metrics** identifying *which* service restarted and whether the restarts were OOM
  or deploys (the RSS sampler only started logging 2026-12-31).
* Confirmation that the Render dashboard env for the web service has `SOLID_QUEUE_IN_PUMA=false`
  (dashboard values override `render.yaml`).
* If the web service still restarts after F2's fix, the sampler + slow-job lines are the evidence
  needed to separate a leak (RSS monotonic growth) from a spike (RSS jumps on specific requests).
