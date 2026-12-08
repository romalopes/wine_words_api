# Wine Words API — Render Restart Investigation and Zero-Additional-Server-Cost Remediation Plan

**Repository:** https://github.com/romalopes/wine_words_api  
**Deployment platform:** Render  
**Application:** Rails API — Rails 8.1.3, Ruby 3.4.2, Puma 8.0.2 (verify against the deployed commit)  
**Primary constraint:** **Do not add another paid server, Render service, or worker instance for the initial remediation.**  
**Goal:** Diagnose and reduce repeated Render restarts while keeping the existing single-instance deployment architecture wherever technically feasible.

> **This is a suggested investigation and implementation plan, not a fixed prescription.** The AI agent must inspect the current repository, deployed commit, Render configuration, logs, metrics, and actual job workload. It may identify inconsistencies, duplication, obsolete configuration, or a better solution. It should explain deviations and seek approval before material architectural or cost changes.

---

## 1. Non-negotiable constraints and working principles

The first implementation must preserve the current hosting footprint and must not require an additional paid Render service.

### Cost and architecture constraints

1. Keep the existing API Render service as the initial deployment target.
2. Do not create or require a separate paid background-worker service for the initial fix.
3. Keep Solid Queue available and functioning. The current intended approach is to run it within the existing Puma service, subject to the investigation confirming the live topology.
4. Do not disable background jobs, scheduled jobs, email delivery, notifications, or other existing asynchronous functionality as a workaround.
5. Do not recommend upgrading the Render plan as the first response. First investigate unnecessary concurrency, job memory usage, query inefficiencies, connection-pool configuration, and possible leaks.
6. If the current instance cannot safely support the real workload after reasonable optimisation, explain the measured limitation and present cost implications. Do not silently introduce a paid service or plan change.
7. A separate worker service may be described as a future alternative, but it is outside the initial implementation scope and requires explicit user approval.

### Engineering principles

- Inspect before editing. Begin with a read-only audit.
- Confirm the deployed branch and commit SHA.
- Treat repository configuration and live Render dashboard configuration as separate sources of truth until reconciled.
- Do not infer actual environment-variable values from `render.yaml`.
- Distinguish confirmed root causes from contributing factors and hypotheses.
- Do not claim an out-of-memory (OOM) event unless Render events, logs, or metrics support it.
- Make the smallest changes that address evidenced problems.
- Preserve existing application behaviour and API contracts.
- Run tests and report failures honestly.
- Do not deploy, change dashboard settings, alter databases, or incur costs without explicit approval.
- Do not commit or push unless explicitly asked.
- Never request or expose secrets. Redact database URLs, API keys, SMTP credentials, OAuth secrets, signing keys, and tokens.

---

## 2. Existing evidence to re-check

These observations came from an earlier inspection. Verify them against the current repository and deployed runtime before acting.

### 2.1 Solid Queue runs inside Puma

Earlier source inspection found this in `config/puma.rb`:

```ruby
plugin :solid_queue if ENV["SOLID_QUEUE_IN_PUMA"]
```

Earlier `render.yaml` contained duplicate declarations of `SOLID_QUEUE_IN_PUMA`, one set to `"true"` and another to `"false"`. Duplicate YAML keys are unsafe and parser-dependent. The effective value must be verified.

The supplied startup logs showed a Solid Queue supervisor starting in the same Render instance as Puma, followed by dispatcher, scheduler, and worker processes. This is evidence that Solid Queue was embedded in the web service when those logs were captured.

The `Procfile` previously contained:

```procfile
web: bin/rails server
worker: bin/jobs
release: bin/rails db:prepare
```

A worker command in the `Procfile` does not mean a separate worker service must be used. The initial cost-constrained solution is to keep the queue embedded in the existing service and make its resource use predictable and minimal.

**Important:** Do not disable the Puma Solid Queue plugin or change the deployment to require a separate worker as part of the initial remediation. First optimise the existing single-instance topology.

### 2.2 Solid Queue connection-pool warning

Earlier startup logs reported:

```text
Warning: Solid Queue needs at least 5 database
connections for the configured workers
but the database connection pool is 3.
Increase it in config/database.yml
```

The same logs showed Puma running with three threads and a database pool of three.

Earlier `config/database.yml` inspection found a pool default based on:

```ruby
ENV.fetch("RAILS_MAX_THREADS") { 5 }
```

This suggests the live runtime may have `RAILS_MAX_THREADS=3`, or that deployed configuration differs from the source inspected.

Do not blindly increase the pool. Determine how many connections Puma and Solid Queue actually need with the chosen low concurrency, and consider the database's total connection limit. A pool that is too small can cause checkout waits or queue warnings; a pool that is unnecessarily large can consume database connections without improving throughput.

### 2.3 Regions endpoint query count

An earlier log for `GET /api/v1/regions` showed approximately:

- 362 SQL queries;
- 2.49 seconds total request duration;
- 1.35 seconds Active Record query time;
- 206 cached queries.

Earlier source inspection found:

```ruby
def index
  regions = Region.includes(:country).order(:name)
  render json: regions.map { |r| region_json(r) }
end
```

The serializer also reads the parent association:

```ruby
parent_name: region.parent_id ? region.parent&.name : nil
```

The `parent` association was not included in the eager load. A candidate fix is:

```ruby
def index
  regions = Region.includes(:country, :parent).order(:name)
  render json: regions.map { |r| region_json(r) }
end
```

Verify model associations and serializer behaviour before changing it. This is a likely N+1 issue and should be tested.

**Important distinction:** A high query count can increase database load and request duration. It does not, on its own, prove that the Render process is restarting due to memory exhaustion.

### 2.4 Production adapters

Earlier inspection found production uses:

- `:solid_cache_store` for Rails caching;
- `:solid_queue` as the Active Job queue adapter.

Solid Cache and Solid Queue sharing PostgreSQL is not inherently the issue. Do not remove either adapter as a speculative memory fix. Inspect cache usage, queue configuration, and process behaviour.

### 2.5 Render service declarations

Earlier `render.yaml` declarations appeared to use `type: pserv` for services described in comments as API and worker. Compare the file with the actual Render dashboard. Do not change service types automatically. Service-type migration may require creating a replacement service and could change costs; that is outside the initial scope unless the user explicitly approves it.

---

## 3. Phase 1 — Read-only repository and deployment audit

### AI prompt

> Act as a senior Rails, Puma, PostgreSQL, Solid Queue, and Render engineer.
>
> Investigate the Wine Words API repository for causes of repeated Render restarts. This phase is strictly read-only: do not edit files, deploy, or change external settings.
>
> Confirm the active deployment branch and identify the deployed commit if that information is available. Inspect:
>
> - `render.yaml` and all deployment configuration;
> - `Procfile`, `config/puma.rb`, and `bin/jobs`;
> - `config/database.yml`;
> - `config/environments/production.rb`;
> - Solid Queue and Solid Cache configuration;
> - Active Job configuration;
> - recurring job definitions and scheduled jobs;
> - job classes, retry policies, concurrency controls, and long-running jobs;
> - initializers that affect memory, logging, database connections, or boot;
> - Ruby, Rails, Puma, Solid Queue, and Solid Cache versions;
> - health-check and startup configuration.
>
> Search the repository for:
>
> - `SOLID_QUEUE_IN_PUMA`;
> - `SOLID_QUEUE`;
> - `SOLID_CACHE`;
> - `RAILS_MAX_THREADS`;
> - `WEB_CONCURRENCY`;
> - `DB_POOL`;
> - `DATABASE_URL`;
> - `queue_adapter`;
> - `cache_store`;
> - `plugin :solid_queue`;
> - `bin/jobs`;
> - `perform_later`, `perform_now`, recurring schedules, and retry declarations.
>
> Produce a configuration inventory with each setting, source file, default/value, and the process it affects.
>
> Find duplicate YAML keys, conflicting settings, and differences between the intended configuration and actual source. Validate the YAML without assuming how duplicate keys are resolved.
>
> Keep the existing single-Render-instance architecture as a hard constraint for the initial remediation. Do not propose a separate paid worker as the default fix.
>
> Report:
>
> 1. confirmed repository findings;
> 2. likely causes ranked by likelihood and impact;
> 3. information that must be checked in Render;
> 4. the smallest cost-neutral remediation candidates;
> 5. any issue that cannot be solved safely within the existing instance, with evidence.
>
> Do not edit files or make changes.

### Expected output

- Configuration inventory.
- Current process topology.
- Duplicate and conflicting settings.
- Job inventory, including recurring jobs.
- Ranked hypotheses with evidence and confidence.
- Dashboard information still required.
- Cost-neutral remediation candidates.

---

## 4. Phase 2 — Runtime logs and metrics diagnosis

### AI prompt

> Analyse the supplied Render logs, events, and metrics for the Wine Words API.
>
> Determine whether restarts are caused by:
>
> - out-of-memory termination;
> - CPU saturation or request overload;
> - application exception or boot failure;
> - failed health checks;
> - database connection exhaustion or connection checkout waits;
> - deployment or platform-initiated restart;
> - a job or scheduled task causing a resource spike;
> - gradual memory growth or a memory leak.
>
> Correlate timestamps across startup, shutdown, deploy, health-check, Puma, Solid Queue, and database events. Produce a timeline.
>
> Pay particular attention to:
>
> - Solid Queue supervisor, dispatcher, scheduler, and worker startup;
> - the warning that the queue required at least five connections while the pool was three;
> - Puma thread and worker configuration;
> - process shutdown messages, exit codes, signals, and Render restart reasons;
> - memory and CPU immediately before each restart;
> - job execution times and recurring schedules;
> - slow endpoints and high query counts.
>
> If memory graphs are available, distinguish a high but stable baseline from gradual growth and short-lived spikes. Correlate spikes with traffic, queue activity, and individual jobs where possible.
>
> Do not label a restart as OOM without supporting evidence. If the available information is insufficient, list the exact missing evidence and explain how to obtain it from Render.
>
> Do not recommend another server or paid service. The initial objective is to make the current instance stable through configuration and workload optimisation.

### Evidence to collect from Render

- API service Metrics for at least 24 hours, preferably 7 days:
  - memory;
  - CPU;
  - restart/deploy events.
- Render Events or log entries identifying restart reasons.
- Current instance type/plan and region.
- Current start command and health-check path.
- Non-secret values for relevant environment variables, including `SOLID_QUEUE_IN_PUMA`, `RAILS_MAX_THREADS`, and `WEB_CONCURRENCY`.
- Whether memory spikes correlate with queue activity or specific jobs.

Never share secret values or full connection URLs.

---

## 5. Phase 3 — Optimise the single-instance process topology

### AI prompt

> The initial remediation must retain the existing single Render service and must not add another paid instance.
>
> Inspect how the current Puma plugin starts Solid Queue and identify every process/thread created within the instance. Recommend the lightest safe configuration that preserves all existing background and scheduled job functionality.
>
> Evaluate:
>
> - Puma single mode versus multiple Puma workers;
> - Puma min/max threads;
> - Solid Queue worker process count;
> - Solid Queue worker thread count;
> - dispatcher and scheduler configuration;
> - polling/dispatch intervals;
> - queue priorities and queue selection;
> - job concurrency limits;
> - whether any job is unnecessarily concurrent with another job;
> - whether recurring jobs can overlap;
> - whether retry behaviour can create bursts.
>
> Start by evaluating a conservative configuration such as:
>
> - Puma single mode (no extra Puma worker processes);
> - a small Puma thread count appropriate to the actual traffic;
> - one Solid Queue worker process;
> - one Solid Queue worker thread initially;
> - only the dispatcher/scheduler components required by the application's actual queue configuration.
>
> These are investigation starting points, not mandatory final values. Verify the installed Solid Queue version and its supported configuration keys before proposing YAML changes. Do not invent configuration keys.
>
> Keep `SOLID_QUEUE_IN_PUMA` enabled for the current single-instance architecture if the existing plugin is the supported way this app starts Solid Queue. Remove duplicate declarations and make the intended value unambiguous in the repository and Render dashboard.
>
> Explain the memory and throughput trade-offs of each proposed setting. Consider whether the resulting queue throughput is sufficient for Wine Words' actual job volume and latency requirements.
>
> Do not disable jobs or schedules. Do not create a separate worker service. Do not upgrade the plan as the first option.
>
> Produce a proposed configuration and explain how each setting reduces resource pressure. Do not edit files until the user approves the proposed values.

### Target architecture for the initial fix

```text
              Existing Render instance
       +-----------------------------------+
       |                                   |
       |  Puma                             |
       |  - Rails API                      |
       |  - conservative thread count      |
       |                                   |
       |  Solid Queue (embedded)           |
       |  - minimal worker concurrency     |
       |  - one scheduler/dispatcher set   |
       |  - bounded job workload           |
       |                                   |
       +-----------------+-----------------+
                         |
                         v
                    PostgreSQL
              (application, queue, cache)
```

This keeps the existing hosting footprint. It does not provide process-level memory isolation: Puma and Solid Queue still share the instance's memory and CPU. The purpose is to reduce unnecessary concurrency and avoidable resource spikes.

---

## 6. Phase 4 — Database connection pool and concurrency budget

### AI prompt

> Resolve the earlier Solid Queue warning that at least five database connections were required while the configured pool was three.
>
> Inspect the exact Solid Queue version and its worker configuration. Calculate the connection requirements for the actual single-instance topology after reducing concurrency.
>
> Review:
>
> - Puma thread count and worker mode;
> - `RAILS_MAX_THREADS`;
> - database pool configuration;
> - Solid Queue worker process/thread count;
> - dispatcher and scheduler connection usage;
> - other database-using threads and processes;
> - PostgreSQL connection limits and other applications sharing the database.
>
> Explain the relationship between Puma threads, Solid Queue worker threads, Active Record connection pools, and PostgreSQL connection limits.
>
> Recommend the smallest safe pool size that avoids connection starvation while leaving database headroom. Do not simply set a large pool or copy the same value to every process.
>
> Determine whether the previous warning was caused by queue concurrency being too high for the pool, an environment mismatch, or another configuration issue.
>
> Verify how `RAILS_MAX_THREADS` is used in the current application and whether a separate pool variable is more appropriate. Do not add a new environment variable unless it materially improves clarity and is consistent with project conventions.
>
> Provide the calculation and assumptions. Do not edit until the proposed values are approved.

### Expected output

| Resource | Current verified setting | Proposed setting | Reason |
|---|---:|---:|---|
| Puma mode/workers | Inspect | Recommend | Keep process overhead low |
| Puma threads | Inspect | Recommend | Match API concurrency and pool |
| Solid Queue worker processes | Inspect | Recommend | Minimise worker overhead |
| Solid Queue worker threads | Inspect | Recommend | Bound concurrent jobs |
| Active Record pool | Inspect | Calculate | Avoid starvation without excess |
| PostgreSQL connection budget | Inspect | Calculate | Respect DB limits |

---

## 7. Phase 5 — Job memory, CPU, retries, and scheduling audit

### AI prompt

> Inspect all Active Job and Solid Queue jobs for resource usage that could cause memory or CPU spikes in the existing Render instance.
>
> For each job, identify:
>
> - what records and associations it loads;
> - whether it loads an unbounded collection;
> - whether it processes data in batches;
> - whether it makes external network/API calls;
> - whether it holds database connections or transactions for too long;
> - whether it performs expensive rendering, image processing, or calculations;
> - expected execution duration and frequency;
> - retry policy and risk of repeated failure loops;
> - whether duplicate or overlapping executions are possible;
> - whether the job can be safely made idempotent.
>
> Pay special attention to email, notification, subscription, wine-package, and other recurring jobs. Preserve all their existing business behaviour.
>
> Recommend bounded batch processing, sensible retry/backoff behaviour, and concurrency limits where supported and appropriate. Avoid holding large Active Record collections in memory. Prefer streaming or `find_each`/batch APIs where they fit the data and ordering requirements.
>
> Identify jobs that could create a burst when several schedules fire together. Recommend staggering schedules if it reduces peak load without violating business requirements.
>
> Do not remove jobs, silently reduce required delivery frequency, or change user-visible behaviour. Clearly identify any proposed timing or retry change that needs product-owner approval.
>
> Do not add another server. The objective is to make the existing instance handle the workload predictably.

### Expected output

A job risk table ranked by memory/CPU risk, execution frequency, and business importance, plus a minimal list of recommended changes.

---

## 8. Phase 6 — Request performance and memory hotspots

### AI prompt

> Review API request logs and Rails code for N+1 queries, excessive allocations, unbounded responses, and unnecessary object loading.
>
> Start with `GET /api/v1/regions`, previously observed at approximately 362 SQL queries and 2.49 seconds total duration. Verify whether the issue remains.
>
> Inspect Region associations and serialization. If the serializer accesses `country` and `parent`, ensure the associations are efficiently loaded. Evaluate:
>
> ```ruby
> Region.includes(:country, :parent).order(:name)
> ```
>
> Verify association names and actual query behaviour before changing code.
>
> Also inspect high-traffic and expensive endpoints, including wine search, for:
>
> - N+1 queries;
> - missing pagination or limits;
> - large response serialization;
> - unnecessary eager loading that increases memory;
> - repeated calculations;
> - large Active Storage/image metadata loads;
> - expensive callbacks and serializers.
>
> Evaluate caching for static reference data only where safe and provide a cache invalidation strategy. Do not add caching simply to hide an inefficient query.
>
> Add focused tests or query assertions where practical. Avoid brittle tests that depend on an exact query count unless that is an existing project convention.
>
> Explain which findings affect database load, request latency, memory allocation, or all three. Do not claim a performance issue caused the restarts unless metrics support that conclusion.

---

## 9. Phase 7 — Implement approved cost-neutral changes

### AI prompt

> Implement only the minimal changes that the investigation supports and the user has approved. The initial remediation must not add a paid Render service or require a separate worker instance.
>
> Likely candidates, subject to verification:
>
> 1. Remove duplicate `SOLID_QUEUE_IN_PUMA` declarations and ensure the intended single-instance configuration is unambiguous.
> 2. Keep the Solid Queue Puma plugin enabled if it is the current supported topology.
> 3. Reduce Solid Queue worker concurrency/process count to the smallest safe values for the actual workload.
> 4. Keep Puma in single mode and use a conservative thread count, unless measured traffic requires otherwise.
> 5. Correct the Active Record pool/queue concurrency mismatch with a calculated value.
> 6. Bound job workloads, batch large record processing, and avoid overlapping scheduled tasks where appropriate.
> 7. Correct verified N+1 queries, beginning with the regions endpoint.
> 8. Improve retry/backoff behaviour only where current behaviour risks repeated resource spikes and the business impact is understood.
>
> Before editing, list each file to be changed and explain the change. Keep changes minimal and consistent with repository conventions.
>
> Preserve:
>
> - all asynchronous email and notification jobs;
> - all recurring jobs and schedules;
> - Solid Queue functionality;
> - Solid Cache functionality;
> - retry and failure semantics unless a change is explicitly approved;
> - database migration and release behaviour;
> - API response contracts and user-visible behaviour.
>
> Do not:
>
> - create a separate paid worker service;
> - disable Solid Queue;
> - disable scheduled or asynchronous jobs;
> - remove Solid Cache;
> - change Render plan or instance size;
> - change production secrets or database contents;
> - deploy, commit, or push without explicit approval.
>
> After implementation, provide a diff summary and explain any deviation from the approved plan.

---

## 10. Phase 8 — Tests and local verification

### AI prompt

> Verify all changes before recommending deployment. Inspect the repository's scripts, CI configuration, and documentation to identify the correct test and quality commands.
>
> Where supported:
>
> - run focused tests for changed controllers, serializers, models, and jobs;
> - run the full test suite;
> - run the configured linter/RuboCop;
> - validate `render.yaml` syntax;
> - detect duplicate YAML keys using a parser/check that actually reports duplicates;
> - verify there is only one intended `SOLID_QUEUE_IN_PUMA` declaration;
> - verify the Puma plugin remains enabled for the single-instance design;
> - verify Solid Queue starts successfully within the existing service;
> - verify the configured worker concurrency and database pool are compatible;
> - verify recurring jobs remain registered;
> - verify the scheduler is not duplicated within the current topology;
> - verify production configuration boots.
>
> If practical, boot the application in a production-like local environment and inspect startup logs. Confirm that Puma and Solid Queue start as expected and that the previous pool-size warning is resolved.
>
> Report each command, result, and any failure. Distinguish pre-existing failures from regressions. Do not conceal tests that could not be run.

---

## 11. Phase 9 — Deployment and post-deployment monitoring

### AI prompt

> Prepare a deployment and monitoring plan for the approved cost-neutral changes. Do not deploy or modify Render dashboard settings unless explicitly authorised.
>
> The plan must preserve the existing Render service and avoid adding a paid service.
>
> Include:
>
> 1. Confirm the target branch and commit.
> 2. Confirm the existing service type, instance size, region, build command, start command, and health check.
> 3. Review the actual dashboard value of `SOLID_QUEUE_IN_PUMA`; ensure it matches the repository's single intended declaration.
> 4. Review actual `RAILS_MAX_THREADS`, `WEB_CONCURRENCY`, and any queue-related settings. Do not expose secrets.
> 5. Confirm the queue concurrency and Active Record pool settings.
> 6. Deploy the change to the existing service.
> 7. Check Puma and Solid Queue startup logs.
> 8. Confirm the previous database pool warning is gone.
> 9. Confirm API health checks and representative endpoints pass.
> 10. Confirm representative background jobs complete.
> 11. Confirm recurring jobs run and are not duplicated.
> 12. Monitor memory, CPU, request latency, database connections, queue backlog, job duration, and restart events for at least 24 hours; preferably 7 days.
>
> Define measurable success criteria and rollback steps. Do not suggest upgrading the plan or creating another service unless the measured evidence shows the existing instance cannot safely handle the workload after optimisation. If that happens, present it as a separate decision with explicit cost implications and wait for approval.

### Suggested success criteria

- No unexplained Render restarts during the monitoring period.
- Memory remains below the instance limit with reasonable headroom.
- No sustained CPU saturation.
- Puma and Solid Queue both start successfully in the existing service.
- The Solid Queue connection-pool warning is resolved.
- Queue backlog remains acceptable and jobs complete within business requirements.
- No duplicate recurring schedule execution.
- Email, notification, subscription, and other critical jobs continue working.
- API health checks pass.
- Regions endpoint query count and latency improve materially after the verified eager-loading fix.
- No additional paid service or plan upgrade was introduced.

---

## 12. Decision gate — What if the existing instance is still insufficient?

### AI prompt

> After implementing and monitoring the approved cost-neutral optimisations, assess whether the existing Render instance can safely support the combined Puma and Solid Queue workload.
>
> Use actual memory/CPU graphs, restart events, queue backlog, job durations, and request traffic. Do not infer capacity from assumptions.
>
> If the service still exceeds its resource limit:
>
> 1. Identify whether the remaining pressure comes from Puma, Solid Queue, a particular job, request traffic, or a memory leak.
> 2. Determine whether further safe reductions in concurrency or job batching are possible without violating product requirements.
> 3. Explain the impact of those reductions on API responsiveness and job completion times.
> 4. Only then present alternatives that may increase cost, such as a larger instance or a separate worker.
> 5. Estimate the incremental cost using current Render pricing only if the user asks for that comparison or authorises current-price research.
> 6. Do not implement or enable a paid alternative without explicit user approval.
>
> Make clear if the workload cannot reliably fit within the current instance's memory limit. Do not promise that configuration tuning can overcome a hard resource limit.

### Important trade-off

Keeping Puma and Solid Queue in one instance means they share CPU and memory. Reducing concurrency lowers peak resource use, but it can also increase request waiting time or job completion time. If the workload genuinely exceeds the instance capacity, there may be no fully reliable zero-cost configuration that preserves the same throughput. Present that limitation honestly rather than silently adding infrastructure.

---

## 13. Final report required from the AI agent

At completion, provide:

1. **Root cause:** Confirmed cause of restarts, or exact evidence still missing.
2. **Evidence:** Relevant log events, metrics, source files, and runtime settings.
3. **Confidence:** High, medium, or low, with reasons.
4. **Repository vs Render differences:** All relevant mismatches.
5. **Single-instance topology:** Final Puma and Solid Queue process/thread configuration.
6. **Database pool calculation:** Values, assumptions, and database connection budget.
7. **Job audit:** High-risk jobs and changes made or deferred.
8. **Performance fixes:** Query and memory improvements, with test evidence.
9. **Files changed:** Diff summary and rationale.
10. **Tests:** Commands, results, and known failures.
11. **Render dashboard actions:** Exact non-secret settings the user should verify or change.
12. **Monitoring results:** Memory, CPU, queue backlog, latency, and restart behaviour.
13. **Cost impact:** Confirm that no additional paid service or plan upgrade was introduced.
14. **Remaining risks:** Any unresolved capacity or reliability concern.
15. **Future options:** Any paid alternative, clearly separated from the implemented solution and requiring approval.

The final report must distinguish confirmed root causes from contributing factors and unverified hypotheses.

---

## 14. Human operator checklist

Before implementation, verify:

- [ ] Correct repository and deployment branch.
- [ ] Current deployed commit SHA.
- [ ] Existing Render API service name and service type.
- [ ] Existing instance size and region.
- [ ] Current start command and health check.
- [ ] Actual `SOLID_QUEUE_IN_PUMA` value in the dashboard.
- [ ] Actual `RAILS_MAX_THREADS` and `WEB_CONCURRENCY` values.
- [ ] Render memory and CPU graphs for at least 24 hours.
- [ ] Render Events/restart reason around each shutdown.
- [ ] Solid Queue worker concurrency and recurring schedule configuration.
- [ ] Database connection limit and current connection usage.
- [ ] Whether memory spikes correlate with a particular job or request.

**Cost constraint:** No additional paid Render service, worker instance, or plan upgrade may be introduced without explicit approval.

**Security reminder:** Never paste `DATABASE_URL`, API keys, SMTP credentials, OAuth secrets, signing keys, or other secret values into an AI prompt or report. Redact them from logs before sharing.
