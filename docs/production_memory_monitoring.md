# Production memory monitoring

Free, in-process monitoring of Puma and Solid Queue memory on the existing Render
services (issue [#222](https://github.com/romalopes/wine_words_api/issues/222)).
No extra Render service, no paid monitoring provider, no new gem.

Everything is written to the normal Rails log (stdout on Render), one JSON object
per line, so it can be grepped in the Render **Logs** tab.

## What runs where

| Service | Process (kind) | What it logs |
| --- | --- | --- |
| `wine-words-api` (web) | `thruster`, `puma` | Puma's own `process_memory`; the container's `container_memory` |
| `wine-words-worker` | `solid_queue_supervisor` (async supervisor mode) | the supervisor's own `process_memory`; the container's `container_memory`; one `job_memory` per job |

Processes are identified dynamically on every sample — no PID is ever hardcoded
(they change on each restart). A process is classified from `/proc/<pid>/cmdline`
(`$0`, which Puma and Solid Queue rewrite to `puma 8.x (tcp://…)` and
`solid-queue-worker(1.7.0): waiting for jobs in *`) and, for the admin endpoint,
from the `solid_queue_processes` registry.

Kinds: `puma`, `thruster`, `solid_queue_supervisor`, `solid_queue_dispatcher`,
`solid_queue_worker`, `solid_queue_scheduler`, `ruby_other` (any other process
running this app's Ruby — `bin/rails db:prepare`, `rails runner`, a console).

## Required Render environment variables

Set on **both** services (`render.yaml` already does this):

| Variable | Value | Meaning |
| --- | --- | --- |
| `MEMORY_MONITORING_ENABLED` | `true` | `true`/`1`/`yes`/`on` turns it on. `false`, `0` or blank turns it off completely (no thread, no log lines). |
| `MEMORY_MONITORING_INTERVAL` | `60` | Seconds between samples. Floored at 5 so a typo cannot become a busy loop. |

Worker only:

| Variable | Value | Meaning |
| --- | --- | --- |
| `MEMORY_MONITORING_JOB_LOG_MS` | `1000` | Jobs slower than this write a `job_memory` line. `0` = every job, `off` = no job lines. |

Backward compatibility (no action needed, but do not be surprised by it):

* `RSS_SAMPLER_INTERVAL` (pre-#222) still turns the sampler on when
  `MEMORY_MONITORING_ENABLED` is **unset**. It is ignored once
  `MEMORY_MONITORING_ENABLED` is present, so `MEMORY_MONITORING_ENABLED=false`
  always disables monitoring — even on a dashboard that still carries the old
  variable.
* `SLOW_JOB_LOG_MS` (pre-#222 `slow_job` line) is used as the fallback threshold
  for `MEMORY_MONITORING_JOB_LOG_MS`, and still enables job lines on its own when
  `MEMORY_MONITORING_ENABLED` is unset. The `slow_job` event itself was replaced
  by `job_memory`, which carries the same duration plus the before/after
  snapshot.

Nothing here changes Puma, Solid Queue or `config/queue.yml`: these variables only
decide what gets logged.

## The three log lines

### `process_memory` — one per Ruby process per interval

Each process reports **its own** RSS, thread count and GC counters (`GC.stat` is
per process by construction and cannot be read from outside). Puma also adds its
request counters; the Solid Queue processes report `"puma":null`.

```json
{"event":"process_memory","ts":"2026-12-31T12:00:00Z","pid":36,"kind":"puma","rss_mb":182.4,"threads":7,
 "puma":{"running":1,"backlog":0,"pool_capacity":2,"max_threads":3,"requests_count":41},
 "gc":{"count":31,"minor_gc_count":22,"major_gc_count":9,"heap_live_slots":412000,"heap_free_slots":3900,
       "heap_allocated_pages":448,"old_objects":249518,"old_objects_limit":499036,
       "total_allocated_objects":924029,"total_freed_objects":455659,"malloc_increase_bytes":3630120,"time_ms":1320}}
```

`puma` — `running` busy threads, `backlog` queued requests, `pool_capacity`
available thread capacity, `max_threads` the configured maximum
(`RAILS_MAX_THREADS`), `requests_count` since boot. `null` in every process that
is not Puma.

### `container_memory` — one per container per interval

Every process visible in the service's namespace, the total (the number a
512 MB Render instance limit is actually enforced against) and the Solid Queue
depth. Written by the **lowest-PID Ruby process** in the container only, so a
forked Solid Queue worker never repeats the same table.

```json
{"event":"container_memory","ts":"2026-12-31T12:00:00Z","pid":36,"kind":"puma",
 "processes":[{"pid":29,"ppid":1,"kind":"thruster","name":null,"rss_mb":9.2,"threads":2,"uptime_s":5410},
              {"pid":36,"ppid":29,"kind":"puma","name":"ruby","rss_mb":182.4,"threads":7,"uptime_s":5400}],
 "totals":{"process_count":2,"rss_mb":191.6},
 "queue":{"ready":3,"claimed":1,"failed":2,"scheduled":5,"blocked":0}}
```

`queue` — `ready` waiting for a worker, `claimed` being executed right now,
`failed` in the retry/discard queue, `scheduled` waiting for a future time,
`blocked` waiting on a concurrency key. `null` when the database cannot be read.
Only the small Solid Queue bookkeeping tables are counted (never
`solid_queue_jobs`), in a single query per interval per service.

### `job_memory` — one per job (worker service)

RSS, heap live slots and GC count before and after the job, with its duration
and whether it raised. Arguments, credentials and personal data are **never**
logged: class name, queue, job id and numbers only.

```json
{"event":"job_memory","ts":"2026-12-31T12:00:00Z","job_class":"Notifications::DigestJob","queue":"background",
 "job_id":"4d0f…","pid":41,"kind":"solid_queue_supervisor","duration_ms":1842.3,"success":true,"error_class":null,
 "rss_mb_before":402.1,"rss_mb_after":412.7,"rss_delta_mb":10.6,
 "heap_live_slots_before":412000,"heap_live_slots_after":418250,"gc_count_before":31,"gc_count_after":38,"threads":6}
```

A failing job logs the same line with `"success":false` and the exception
**class** in `error_class` (never its message). The exception is re-raised
untouched, so `retry_on` / `discard_on` / `rescue_from` behave exactly as before.

## Reading it in the Render log tab

The Rails logger prefixes each line with its own timestamp and severity; the
payload is the JSON from the first `{`. Search for the event name:

* everything the monitor writes: `"event":"` — or `process_memory`,
  `container_memory`, `job_memory`
* Puma only: `"kind":"puma"`
* Solid Queue only: `"kind":"solid_queue`
* the container total: `container_memory` then read `totals.rss_mb`
* jobs that failed: `"success":false`
* the queue depth: `container_memory` then read `queue`

From a local shell you can also turn a copied log into a trend, every container
total in order:

```bash
grep '"event":"container_memory"' render.log \
  | sed 's/.*\({"event".*\)/\1/' \
  | ruby -rjson -ne 'l = JSON.parse($_); puts "#{l["ts"]} #{l["totals"]["rss_mb"]} MB (#{l["totals"]["process_count"]} procs) queue=#{l["queue"]}"'
```

## Telling Puma from Solid Queue (and spotting a duplicate supervisor)

* The **web** service should show exactly two processes: `thruster` and `puma`
  (`WEB_CONCURRENCY=1` is mapped to `workers 0` in `config/puma.rb`, so Puma runs
  single-process). Its `process_memory` line has `"puma":{…}` filled in.
* If the web container's `container_memory` ever lists a `solid_queue_*`
  process, the web service is running Solid Queue inside Puma — the Render
  dashboard's `SOLID_QUEUE_IN_PUMA` is `true` (dashboard values override
  `render.yaml`). That forks a second supervisor next to the dedicated worker,
  duplicating job execution and adding a whole Rails heap to the 512 MB web
  instance. Set it to `false`.
* The **worker** service in async supervisor mode (what `render.yaml` deploys)
  is **one** Ruby process: a single `solid_queue_supervisor` entry whose
  `process_memory` line is the whole container. In fork mode (the Solid Queue
  default) you would see the supervisor plus one `solid_queue_dispatcher`,
  `solid_queue_worker` and `solid_queue_scheduler` — four Rails heaps in 512 MB.

## Diagnosing a restart

Read the `container_memory` line (or the per-process `process_memory` lines)
from the minutes before the restart:

| What the log shows | What it means |
| --- | --- |
| `totals.rss_mb` climbing towards ~512 MB and the process restarting right after | **OOM** — memory pressure. Look at which process grew (`processes[].rss_mb`), then at its `gc.heap_live_slots` / `old_objects`. |
| `gc.heap_live_slots` flat but `old_objects` and `rss_mb` growing | Promotion pressure / native memory, not Ruby object retention — `malloc_increase_bytes` says whether the growth is attributed to malloc. |
| `rss_mb` jumping on specific `job_memory` lines (large `rss_delta_mb`) | One job class is the spike. Compare `rss_mb_after` with the container limit. |
| `queue.ready` growing while `queue.claimed` stays 0 | The dispatcher/worker is not keeping up (or is not running at all). |
| `queue.failed` growing | A retry storm — jobs fail and are retried over and over. |
| RSS flat, restart still happening | Not memory: a deploy, a crash (check Sentry) or a Render health-check failure. |
| `processes[]` shows a second `solid_queue_*` in the web service | The duplicate-supervisor misconfiguration above. |

## Admin endpoint

`GET /api/v1/health/processes` (admin-only) is unchanged and remains the
interactive counterpart of `container_memory`: it adds the Solid Queue registry
names and the calling process's GC counters. It is produced by
`Diagnostics::Processes.report`. There is deliberately **no** public monitoring
endpoint.

## Limitations

* `GC.stat` can only be read by the process that owns the heap, so a process
  reports only its own GC numbers; there is no cross-process heap report.
* RSS is read from `/proc` (Linux, what Render runs). On macOS development the
  `ps` fallback supplies RSS and uptime without thread counts.
* A service's `/proc` only contains that service's namespace: the web and worker
  containers are reported separately, never together.
* `container_memory` is emitted by one process per container (lowest PID among
  the Ruby processes). With no readable `/proc` and no `ps` it falls back to
  emitting from whichever process is sampling.
* The queue counters are counts, not history: meant to be read next to the RSS
  line, not alerted on. Failed jobs are counted until they are retried or
  discarded.
* `MEMORY_MONITORING_JOB_LOG_MS=0` logs every job — accurate but noisy, since the
  analytics beacon enqueues an `Analytics::IngestJob` per event.
* Monitoring never raises into the application: every read is rescued and
  returns `nil`/`{}` instead.

## Overhead

* Per job: two `/proc/self/status` reads and two `GC.stat` calls — roughly 0.1 ms,
  no database query.
* Per interval per process: one `/proc` scan of the container's processes. The
  container line adds one Solid Queue registry query and one queue-depth query.
* One extra thread per Ruby process, named `process-sampler`. It is re-armed
  after `fork` through `ActiveSupport::ForkTracker`, and duplicate execution is
  prevented by the live-thread check `Diagnostics::ProcessSampler.running?`.

## Tests

```bash
bundle exec rspec spec/services/diagnostics spec/jobs/concerns/diagnostics spec/requests/api/v1/health_spec.rb
bundle exec rubocop app/services/diagnostics app/jobs config/initializers/process_sampler.rb
```

The sampler thread is never started by the test suite (`Rails.env.test?` guard in
`config/initializers/process_sampler.rb`); the specs drive the classes directly.

## Turning it off

Set `MEMORY_MONITORING_ENABLED=false` on both services (and remove
`RSS_SAMPLER_INTERVAL` from the dashboard if it is still there). With it off no
thread starts, no `process_memory`/`container_memory` lines are written, and
`job_memory` is a no-op on the job hot path.


