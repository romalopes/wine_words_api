# Wine Words Newsletter — Provider-Independent Implementation Plan

**Repositories**
- Frontend: https://github.com/romalopes/wine_words_frontend
- API: https://github.com/romalopes/wine_words_api

**Purpose:** introduce a newsletter for Wine Words using the existing user-account system where useful, while allowing people without accounts to subscribe. The newsletter implementation must remain independent of Brevo, Resend, SMTP, or any other email provider.

**Status:** proposed implementation plan, not a command to implement every item literally.

---

## 1. Product and architecture decision

### 1.1 Recommended decision

Use:

1. The existing `User` and `Account` models for registered Wine Words users.
2. A separate newsletter subscription domain in the Rails API.
3. An optional relationship from a newsletter subscription to a `User`.
4. A provider-neutral newsletter delivery/integration boundary.
5. A newsletter audience managed by Wine Words, not by the email provider.

Do **not** create another login system or a second user database. Do **not** require an account to subscribe. Do **not** automatically subscribe existing users.

A registered user may subscribe, unsubscribe, or remain unsubscribed without changing their login, account, paid subscription, role, analytics settings, or platform notification preferences.

A visitor may subscribe with only an email address and complete the confirmation flow without creating a Wine Words account.

### 1.2 Keep these email categories separate

| Category | Examples | Controlled by |
|---|---|---|
| Transactional | Email verification, password reset, invoices, account/security messages | Existing application workflows |
| Platform notifications | Follow events, daily/weekly follow digests, push preferences | Existing `NotificationPreference` and push settings |
| Marketing/newsletter | Newsletter editions, wine articles/reviews roundups, promotions | New newsletter subscription domain |

The newsletter must not reuse or extend `NotificationPreference`. That model is specifically for follow-notification delivery (`follow_in_app`, `follow_email`, `digest_cadence`). Newsletter consent is a separate legal and product permission.

A newsletter unsubscribe must not disable password reset, account verification, invoices, or other essential transactional messages. Conversely, a user opting into follow email notifications must not be treated as having opted into marketing.

### 1.3 Provider independence is a hard requirement

The newsletter domain must not contain provider-specific concepts such as `brevo_list_id`, `resend_contact_id`, Brevo campaign IDs, provider-specific statuses, provider API payloads, or provider-specific unsubscribe rules.

The application should define its own internal contract. Provider-specific code belongs behind an adapter implementing that contract.

The first implementation may use a provider adapter selected by configuration, but a provider must be replaceable without changing:
- newsletter subscription business rules;
- the `NewsletterSubscription` model;
- public and authenticated API contracts;
- React components;
- consent records;
- unsubscribe tokens and unsubscribe behaviour;
- tests for domain behaviour.

Do not assume the provider is Brevo. Do not make Brevo the default in domain code. Do not add a new dependency on a particular marketing provider merely because transactional email currently uses one.

---

## 2. Repository audit — findings from the current `main` branches

The plan was prepared after re-inspecting both repositories' `main` trees and relevant source files on 9 December 2026. The implementation agent must repeat this audit against the actual checkout/branch before coding because the repositories may have changed.

### 2.1 Wine Words API

Relevant existing implementation:

| Area | Existing code / finding | Implication |
|---|---|---|
| Identity | `app/models/user.rb` | `User` is the canonical login identity; keep it canonical. |
| Account | `User` has one `Account`; names are delegated from it | Newsletter-only contacts should not require an `Account`. |
| Signup | `app/controllers/api/v1/registrations_controller.rb` | API signup permits first/last name, email, password, confirmation and Turnstile. An optional marketing opt-in can be added only after explicit consent design. |
| Email verification | `EmailVerificationService`, `EmailVerificationsMailer`, verification controllers | Do not confuse account email verification with newsletter double opt-in. They prove different things. |
| Platform preferences | `app/models/notification_preference.rb` | Existing follow-email/digest preferences are unrelated to marketing consent. |
| Account preferences | `app/controllers/api/v1/accounts_controller.rb` | Current user settings endpoints include analytics opt-out and follow notification preferences. A newsletter preference endpoint can be added without changing those semantics. |
| Existing delivery | `lib/mail_transport.rb`, `lib/dynamic_delivery.rb`, `lib/http_mail_delivery.rb`, `lib/brevo_delivery.rb`, `lib/resend_delivery.rb` | This is a transactional Action Mailer delivery abstraction. Do not couple bulk marketing campaigns to it. |
| Sender configuration | `lib/mail_sender.rb` | Existing sender defaults are for Action Mailer. Newsletter campaign sender identity should be configured separately or explicitly shared through a stable app-level interface. |
| Background jobs | `app/jobs` and Solid Queue migrations/configuration | Use the existing Active Job/Solid Queue infrastructure for confirmation and synchronization jobs after checking current queue configuration. |
| Account deletion | `AccountDeletionService` | Decide and test what happens to a newsletter subscription when a user account is deleted. Preserve unsubscribe/suppression evidence. |
| Tests | RSpec request/model/service/job/mail specs | Follow existing RSpec patterns and extend only where needed. |
| Configuration | `AppSetting` | Do not put provider-specific marketing API keys or provider-specific fields into newsletter domain models. Inspect the existing secrets/configuration approach before adding adapter credentials. |

Existing API signup route is Devise-based at `/api/v1/auth/sign_up`. The registration controller currently permits no newsletter parameter. Add a consent parameter only if the UI explicitly collects it and the server records the evidence. Never default it to true.

Existing account notification preference endpoints are:
- `GET /api/v1/account/notification_preferences`
- `PATCH /api/v1/account/notification_preferences`

These are not newsletter endpoints and should remain independent.

The current mail transport implementation explicitly supports Brevo, Resend, SMTP and file/test delivery for Action Mailer. That existing provider selection does **not** constitute a newsletter marketing-provider abstraction. Keep the two boundaries separate.

### 2.2 Wine Words frontend

Relevant existing implementation:

| Area | Existing code / finding | Implication |
|---|---|---|
| API client | `src/services/api.ts` | Extend the existing API composition pattern with a dedicated newsletter API module. |
| Auth API | `src/services/authApi.ts` | Signup payload currently has no newsletter consent field; extend its type and payload only when the signup UI is located and audited. |
| Account settings | `src/components/AccountSettings.tsx` | Natural place for authenticated users to manage newsletter status, but avoid overloading unrelated settings state. |
| Notification UI | `src/components/NotificationPreferences.tsx` | This is for follow notifications and push; do not add marketing consent here. |
| Follow API | `src/services/followsApi.ts` | Existing preference contract is specific to follow notifications. |
| Account tests | `src/components/AccountSettings.test.tsx` | Extend tests for a newsletter section without breaking existing profile, identity, producer and membership behaviour. |
| Notification tests | `src/components/NotificationPreferences.test.tsx` | Ensure the new newsletter controls do not change follow notification behaviour. |
| API test conventions | `src/services` and component test files | Follow existing typed API factory and Vitest/testing-library patterns. |

The exact current React signup page/component and route composition must be located during Phase 0. Do not assume a filename or create a second signup form. The Rails web registration route is separate from the React SPA flow and should be assessed for whether it is still used.

### 2.3 Existing functionality that must be preserved

- Devise authentication and JWT/session behaviour.
- Turnstile signup/abuse protection.
- Email verification and resend throttling.
- Social sign-in and account linking.
- Unclaimed/invited account flows.
- Existing `NotificationPreference` and `Notifications::DigestJob`.
- Transactional email delivery and its provider health diagnostics.
- Existing account settings, analytics opt-out, producer membership and billing sections.
- Account soft-delete/hard-delete policy and audit logging.

The agent must inspect current implementations and tests rather than assuming this table captures every dependency.

---

## 3. Proposed domain design

### 3.1 `NewsletterSubscription`

A dedicated model representing one email address's relationship with the Wine Words newsletter.

Suggested fields (the agent should validate exact names, constraints and normalization against the current schema):

| Field | Purpose |
|---|---|
| `id` | Primary key |
| `user_id` | Nullable FK to `users`; a newsletter-only subscriber has no user |
| `email` | Canonical normalized address used for newsletter delivery |
| `status` | Internal lifecycle state, e.g. `pending`, `subscribed`, `unsubscribed`, `suppressed` |
| `source` | Controlled internal value such as `public_form`, `signup`, `account_settings`, `admin_import` |
| `confirmation_token_digest` | Digest only; never persist raw confirmation token |
| `confirmation_sent_at` | Confirmation delivery timestamp |
| `confirmed_at` | Successful confirmation timestamp |
| `consented_at` | Timestamp of the explicit consent event |
| `unsubscribed_at` | Timestamp when consent was withdrawn |
| `last_subscribed_at` | Optional timestamp for the latest successful opt-in |
| `created_at`, `updated_at` | Standard timestamps |

Possible future fields such as locale, timezone, first/last name, content interests or categories should not be added speculatively. Add them only when a real product requirement exists.

**Email uniqueness:** normalize email consistently and enforce uniqueness at the database level. Prefer one subscription record per normalized email for the initial single-newsletter product. Do not allow duplicate rows merely because a person has both a User account and a public-form subscription.

The nullable `user_id` relationship must be unique only if product rules require one subscription per user. A user may have a different email address from the one they use for login, so do not silently equate the two.

### 3.2 Consent audit history

Prefer an append-only `NewsletterConsentEvent` (or equivalent) rather than relying only on mutable timestamps on the current subscription.

Suggested event attributes:
- subscription reference;
- event type (`subscribed`, `confirmed`, `unsubscribed`, `resubscribed`, `suppressed`, `admin_action`);
- event timestamp;
- source/channel;
- consent wording/version or consent-policy version;
- evidence metadata appropriate to the event (e.g. form/source and request metadata subject to privacy policy);
- actor reference for authorised administrative changes, if applicable.

Never store passwords, raw confirmation tokens, raw unsubscribe tokens, or unnecessary sensitive data in this event table.

The event history should let Wine Words explain when, where and how express consent was obtained, and when it was withdrawn. Do not overwrite the original consent event when someone unsubscribes or resubscribes.

If the agent finds a simpler existing audit/event pattern that meets the same requirements, it may reuse it rather than introducing redundant infrastructure.

### 3.3 Secure confirmation and unsubscribe tokens

- Generate cryptographically secure random tokens.
- Persist only a one-way digest.
- Use purpose-specific tokens; confirmation tokens must not also be unsubscribe tokens.
- Make tokens single-purpose and expire confirmation tokens.
- Confirmation must be idempotent.
- Unsubscribe must be possible without login and without asking for extra personal information.
- Avoid exposing whether an email address is registered as a Wine Words user.
- Do not put email addresses or other personal data in clear text in unsubscribe URLs.
- Consider a one-click unsubscribe endpoint suitable for email clients, with appropriate safeguards against link scanners accidentally changing state. A GET request should not blindly unsubscribe if automated link-preview systems may follow it; use a confirmation/action pattern compatible with one-click email unsubscribe standards and test it.
- An unsubscribe action must immediately suppress future marketing sends in the application, even if provider synchronization is delayed.

### 3.4 Linking newsletter-only subscribers to accounts

When a user registers or an existing user subscribes:
- normalize the submitted email;
- find the existing newsletter subscription by normalized email;
- associate it with the User only when the email matches and the association is safe;
- never create duplicate subscriptions;
- never assume account creation itself is consent;
- never change an `unsubscribed` or `suppressed` state to `subscribed` just because a user account is created.

If a subscriber changes their login email, do not silently change the newsletter address or transfer consent to the new address. Provide an explicit, verified email-change workflow if that capability is needed.

---

## 4. Provider-neutral integration boundary

### 4.1 Separate domain from delivery

Create an application-level boundary such as `Newsletter::Provider` / `Newsletter::ProviderAdapter` (exact naming is for the agent to decide).

The contract should cover only operations that Wine Words actually needs, for example:
- synchronize a contact's current marketing eligibility and basic supported attributes;
- suppress/remove a contact from marketing;
- optionally create or update a campaign/send a campaign if campaign authoring is part of the first release;
- process provider delivery/bounce/complaint/unsubscribe events;
- verify and normalize provider webhooks;
- expose provider capability information where capabilities differ.

Do not build a generic integration framework with dozens of unused methods. Define a small contract and explicit capability flags where necessary.

### 4.2 Internal source of truth

Wine Words database is the source of truth for:
- whether consent exists;
- current subscription status;
- consent evidence;
- unsubscribe status;
- whether a recipient is eligible for a campaign.

The provider is a delivery/integration system, not the legal source of consent.

Before any campaign send, the application must select only currently eligible subscribers. A stale provider audience must never override an unsubscribe in Wine Words.

Provider webhooks must be treated as untrusted input, authenticated/verified according to that provider's documented mechanism, idempotent, and mapped into internal events. A provider event must not reactivate an unsubscribed contact.

### 4.3 Adapter configuration

Keep provider-specific settings isolated from the domain:
- selected newsletter provider;
- credentials/secrets;
- provider-specific account/list identifiers if required;
- endpoint/webhook verification settings;
- operational timeouts and retry configuration.

Use the repository's current secure secrets/configuration pattern after auditing it. Do not commit credentials. Do not add `brevo_*` columns to `NewsletterSubscription`. Do not reuse the existing `MAIL_TRANSPORT` setting as the newsletter-provider selector.

It is acceptable to implement one adapter initially, but the contract, tests and domain must be provider-neutral. A local fake/test adapter should make the full workflow testable without external accounts or API calls.

### 4.4 Transactional email is not bulk newsletter delivery

The current `DynamicDelivery` / `MailTransport` / `BrevoDelivery` / `ResendDelivery` code is for Action Mailer messages. Keep it for existing transactional mail unless the repository audit identifies a separate reason to refactor it.

Do not send newsletter campaigns by looping through `deliver_later` transactional emails unless the agent demonstrates that this is appropriate for expected volume, deliverability, provider terms and unsubscribe handling. Prefer a campaign-capable adapter or an explicitly designed batch sender.

If the first release only collects and confirms subscribers, campaign sending can be a later phase. Do not introduce provider coupling simply to get an initial subscribe form working.

---

## 5. Product behaviour and user experience

### 5.1 Public subscription

Provide a small reusable newsletter signup component on suitable public pages (for example homepage, article pages and footer) plus a dedicated landing page if useful.

Minimum input:
- email address.

Optional name fields are not required for the first release. Do not collect more personal information than needed.

Suggested flow:
1. Visitor enters email and submits.
2. API returns a generic response that does not disclose whether the address already exists.
3. New/eligible subscription is stored as `pending`.
4. Confirmation message is sent using the configured newsletter confirmation delivery path.
5. Visitor confirms through a secure link/action.
6. Subscription becomes `subscribed`.
7. Provider synchronization is queued if a provider is configured.

If the address is already subscribed, show a neutral response. If it is already unsubscribed, do not silently resubscribe; require a fresh affirmative opt-in and confirmation. If suppressed because of a hard bounce or complaint, do not reactivate automatically.

### 5.2 New account registration

Add an optional, unchecked checkbox to the existing registration UI only after the signup UI and all signup paths have been audited.

Suggested wording:

> Subscribe to the Wine Words newsletter. Receive wine articles, reviews and occasional updates by email. You can unsubscribe at any time.

Requirements:
- unchecked by default;
- not required to create an account;
- no impact on authentication or account email verification;
- explicit consent event recorded only when checked;
- consent wording/version and source recorded;
- if unchecked, do not create an active subscription;
- if an existing subscription for the same normalized email is unsubscribed, account creation must not reactivate it.

The checkbox must be clearly separate from Terms of Service, privacy acknowledgement, and platform notification preferences.

Audit social signup, invitation acceptance, managed-user creation and any alternate signup flows. None may imply newsletter consent.

### 5.3 Existing users — Account Settings

Add a dedicated **Newsletter** section to `AccountSettings.tsx` or an appropriate child component.

It should:
- load newsletter status from a dedicated API;
- allow explicit subscribe/resubscribe;
- allow unsubscribe;
- display pending confirmation where applicable;
- provide a neutral success/error state;
- not mix with analytics opt-out or follow notification controls.

Do not assume every logged-in user is subscribed. Do not pre-check the control for existing accounts.

If the user has a newsletter-only subscription at the same normalized email, link it safely rather than creating a second record.

### 5.4 Unsubscribe page

Provide a public, mobile-friendly unsubscribe route that:
- works without login;
- uses a purpose-specific secure token;
- identifies Wine Words clearly;
- confirms the outcome;
- does not require a password or account;
- is usable from email clients and remains functional for the required period;
- immediately updates Wine Words eligibility.

Offer an optional feedback reason only if it does not obstruct or delay unsubscribe. Do not require a reason.

### 5.5 Admin management (scope to decide)

At minimum, administrators need a safe way to inspect subscription counts and operational errors. Decide whether a full subscriber-management UI belongs in the first release or a later phase.

If an admin list is implemented:
- restrict it to authorised roles using existing policies/authorization conventions;
- mask email addresses in aggregate views where possible;
- support search, status filters and pagination;
- audit manual subscribe/unsubscribe actions;
- never expose raw tokens;
- avoid arbitrary bulk import until consent evidence and deduplication rules are specified.

Do not create an admin interface solely to display provider-specific contact records.

---

## 6. API outline — proposed, not fixed

The agent must inspect current routes, namespace conventions, authentication rules, serializers and error response patterns before finalising endpoints.

Possible endpoints:

| Method | Endpoint | Access | Purpose |
|---|---|---|---|
| `POST` | `/api/v1/newsletter/subscriptions` | Public + abuse protection | Request a subscription/confirmation |
| `GET` or `POST` | `/api/v1/newsletter/confirm` | Public, token-based | Confirm email and consent |
| `GET` | `/api/v1/account/newsletter_subscription` | Authenticated | Read current user's newsletter status |
| `POST` | `/api/v1/account/newsletter_subscription` | Authenticated | Explicitly subscribe/resubscribe |
| `DELETE` or `POST` | `/api/v1/newsletter/unsubscribe` | Public, token-based | Unsubscribe without login |
| `POST` | `/api/v1/newsletter/provider_webhooks/:provider` | Public webhook, signature verified | Receive provider events |
| `GET` | `/api/v1/admin/newsletter/subscriptions` | Admin-only, if admin UI included | List/manage subscriptions |

Endpoint names and verbs are suggestions. Use the repository's established route style and avoid duplicate public/authenticated implementations where one service can support both.

API rules:
- Strong parameters and strict input validation.
- Email normalization in one shared domain service.
- Generic public responses to prevent account/email enumeration.
- Rate limiting and Turnstile/abuse controls appropriate to the public signup surface.
- No raw token in logs, analytics, audit descriptions or error messages.
- Idempotent confirmation, unsubscribe and webhook handling.
- Appropriate CORS/CSRF/authentication treatment consistent with existing API patterns.

---

## 7. Background jobs and reliability

Use Active Job/Solid Queue if the current deployment configuration supports it. Re-audit queue configuration before adding recurring jobs or workers.

Potential jobs:
- `Newsletter::SendConfirmationJob`
- `Newsletter::SyncSubscriptionJob`
- `Newsletter::ProcessProviderEventJob`
- later: `Newsletter::SendCampaignJob` / batch jobs

Reliability requirements:
- enqueue after database commit;
- idempotent jobs;
- bounded retries with backoff for transient provider failures;
- permanent failures recorded without infinite retries;
- no duplicate confirmation sends due to concurrent requests;
- provider outages must not roll back a valid local consent event;
- unsubscribe must be effective locally immediately, not wait for a job;
- sync jobs must re-read current subscription state before applying provider changes;
- avoid a stale subscribe job re-adding someone after a later unsubscribe;
- record last sync state, timestamp and safe error category separately from consent state;
- provide operational visibility for failed/pending syncs.

Do not store full provider responses if they contain personal data or secrets. Store only necessary identifiers and safe diagnostics.

---

## 8. Legal, privacy and deliverability requirements

Wine Words operates in Australia. Treat the newsletter as commercial email marketing where content promotes Wine Words, products, services or offers.

The implementation should be reviewed against current Australian requirements before release. This plan is engineering guidance, not legal advice.

Core requirements:
- obtain express, informed consent as the default;
- checkbox unchecked by default;
- make the sender and purpose clear at the point of consent;
- record evidence of when/how consent was obtained and the wording/version;
- include accurate sender identification and contact details in marketing emails;
- provide a clear, easy unsubscribe mechanism;
- do not require login or account creation to unsubscribe;
- process unsubscribe promptly; Australian guidance says within five working days;
- keep unsubscribe links functional for at least 30 days after sending;
- keep marketing content separate from transactional email;
- ensure a provider sending on Wine Words' behalf follows the same requirements;
- retain suppression evidence so a deleted or re-imported contact is not accidentally mailed again;
- publish/update the Privacy Policy to explain newsletter data use, processors/providers, retention and withdrawal.

Official guidance to review:
- ACMA — Avoid sending spam: https://www.acma.gov.au/avoid-sending-spam
- ACMA — Email and SMS unsubscribe rules: https://www.acma.gov.au/sites/default/files/2024-05/Fact%20sheet%20-%20email%20and%20SMS%20unsubscribe%20rules.pdf
- business.gov.au — Promoting your business by email or text messages: https://business.gov.au/marketing-and-advertising/promoting-your-business-by-email-or-text-messages

Important operational point: if a marketing email contains promotional material or links to promotional content, do not assume it is transactional merely because it is sent to an existing user.

---

# 9. Phased implementation plan and AI-agent prompts

## Phase 0 — Fresh repository audit and architecture validation

**Goal:** inspect both complete repositories and validate this plan against the actual implementation before changing code.

### Tasks
1. Confirm current branch, commit, working-tree status and repository remotes for both repositories.
2. Inspect the full API and frontend structure, not only the files named in this plan.
3. Trace every signup path:
   - React signup UI and route;
   - API Devise registration;
   - social signup;
   - invitation acceptance;
   - admin-created/unclaimed users;
   - any legacy Rails web signup path still in use.
4. Trace account settings composition and navigation.
5. Inspect all existing email paths and classify transactional, notification and marketing messages.
6. Inspect `MailTransport`, `DynamicDelivery`, Action Mailer configuration, sender configuration, health diagnostics, credentials storage and provider adapters.
7. Inspect Solid Queue configuration, recurring jobs, job retry conventions and deployment topology.
8. Inspect user deletion, email changes, soft deletion, hard deletion and audit logging.
9. Search for existing newsletter/list/campaign/subscriber models, migrations, branches, TODOs, feature flags or partially implemented work.
10. Review existing request/model/service/job/frontend test coverage and identify duplication.
11. Produce a findings report: what exists, what is missing, proposed reuse, conflicts, risks and revised phase plan.

### AI-agent prompt

> You are working on Wine Words, split across `wine_words_api` (Rails API) and `wine_words_frontend` (React/Vite).
>
> Perform a read-only audit before implementation. Inspect the complete relevant repository structures and trace all signup, account-settings, email-delivery, notification-preference, account-deletion, provider-configuration, background-job and testing flows.
>
> The goal is a provider-independent newsletter. The existing transactional email infrastructure currently contains Brevo and Resend adapters, but do not assume either provider will be used for newsletter campaigns. The newsletter domain must not depend on Brevo, Resend, SMTP or any vendor-specific contact/list identifiers.
>
> Confirm whether any newsletter implementation already exists. Identify the actual React signup component and all signup paths; do not guess filenames. Confirm the current API routes and account settings composition. Inspect all relevant tests before proposing new ones.
>
> Do not modify files. Return:
> 1. repository/branch/commit summary;
> 2. relevant architecture and exact file paths;
> 3. existing behaviour and test coverage;
> 4. gaps and duplication;
> 5. risks, edge cases and security concerns;
> 6. recommended domain/API/frontend/provider boundaries;
> 7. a revised phase-by-phase implementation plan.
>
> Treat this plan as a proposal, not an unquestionable specification. If you find a simpler, safer or more consistent existing pattern, explain it and recommend the change. Do not implement anything in this phase.

**Exit criteria**
- The signup UI and every signup path are identified.
- The current provider/transactional mail architecture is understood.
- Existing notification preferences are clearly separated from marketing.
- No code changes have been made.
- A revised design is agreed before Phase 1.

---

## Phase 1 — Domain model, migrations and consent history ✅ **COMPLETE**

**Goal:** establish a provider-neutral source of truth for newsletter subscriptions and consent.

### Tasks
- [x] 1. Finalise lifecycle states and transitions.
- [x] 2. Implement `NewsletterSubscription` with nullable User association.
- [x] 3. Implement robust email normalization and database uniqueness.
- [x] 4. Implement consent-event history (append-only `NewsletterConsentEvent` model).
- [x] 5. Add indexes and database constraints for valid states, uniqueness and token digests.
- [x] 6. Add model/service validations and state-transition methods.
- [x] 7. Define safe handling for duplicate email, already-subscribed, pending, unsubscribed and suppressed states.
- [x] 8. Decide account deletion behaviour:
   - [x] do not delete the consent/suppression evidence needed to prevent future marketing;
   - [x] detach `user_id` where required (via `User.soft_delete!` → `NewsletterSubscription.detach_from_user`);
   - [x] minimise retained personal data according to the privacy policy and retention rules.
- [x] 9. Add model and migration tests, including concurrent duplicate creation where practical.

### Implementation Summary

**Files Created:**
- `db/migrate/20261209064839_create_newsletter_subscriptions.rb` - Core subscriptions table
- `db/migrate/20261209064901_create_newsletter_consent_events.rb` - Append-only consent audit trail
- `db/migrate/20261209065017_add_unsubscribe_token_to_newsletter_subscriptions.rb` - Unsubscribe token digest
- `db/migrate/20261209071139_add_admin_action_to_newsletter_consent_events_source.rb` - Updated check constraint
- `app/models/newsletter_subscription.rb` - Full state machine
- `app/models/newsletter_consent_event.rb` - Append-only audit model
- `app/services/newsletter/email_normalizer.rb` - Shared email normalization
- `app/services/newsletter/token_generator.rb` - Secure token generation/verification
- `spec/models/newsletter_subscription_spec.rb` - 33 examples
- `spec/models/newsletter_consent_event_spec.rb` - 9 examples

**Files Modified:**
- `app/models/user.rb` - Added `NewsletterSubscription.detach_from_user(self)` to `soft_delete!`
- `spec/rails_helper.rb` - Added `:skip_transaction` metadata support

**Test Results:** 42 examples, 0 failures

**Documentation:** See `PHASE_1_DOMAIN_MODEL.md` for detailed implementation notes and deviations.

**Exit criteria** ✅ **ALL MET**
- Subscription and consent history persist correctly.
- Anonymous subscribers are supported.
- Unique email and state invariants are enforced.
- Unsubscribe/suppression cannot be overwritten by account creation.
- Model and migration tests pass.

---

### AI-agent prompt

> Implement Phase 1 only in `wine_words_api`.
>
> First re-check the Phase 0 findings and current schema. Create a provider-neutral newsletter subscription domain. The subscription must support contacts without a User account and an optional association to an existing User.
>
> Design `NewsletterSubscription` and consent history using the repository's Rails conventions. Keep the internal status vocabulary independent of any email provider. Store normalized email safely, enforce uniqueness at the database level, and store only digests of confirmation/unsubscribe tokens.
>
> Explicitly distinguish `pending`, `subscribed`, `unsubscribed` and any justified suppression state. Define safe transitions; account creation must never imply consent, and a previous unsubscribe must not be silently reversed.
>
> Inspect `AccountDeletionService` and define how subscription/suppression evidence survives account deletion without retaining unnecessary personal information. Do not modify `NotificationPreference` for newsletter use.
>
> Add migrations, models, validations, constraints, indexes and focused tests. Do not implement controllers, React UI, provider adapters or campaign sending yet.
>
> Before coding, explain any material design adjustment from this plan. After coding, report files changed, migration details, state-transition rules, tests run and unresolved decisions.

**Exit criteria** ✅ **ALL MET**
- Subscription and consent history persist correctly.
- Anonymous subscribers are supported.
- Unique email and state invariants are enforced.
- Unsubscribe/suppression cannot be overwritten by account creation.
- Model and migration tests pass.

---

## Phase 2 — Domain services, secure tokens and public API ✅ **COMPLETE**

**Goal:** implement the core subscription, confirmation and unsubscribe workflows without an external provider dependency.

### Tasks
- [x] 1. Implement services for request subscription, confirm, subscribe/resubscribe and unsubscribe.
- [x] 2. Generate secure purpose-specific tokens; persist digests only.
- [x] 3. Add token expiry and one-time confirmation semantics.
- [x] 4. Add public API endpoints with generic responses.
- [x] 5. Add authenticated account status/subscribe endpoints.
- [x] 6. Add rate limiting and Turnstile/abuse protection consistent with existing public forms.
- [x] 7. Ensure public responses do not disclose whether an email belongs to a User.
- [x] 8. Make unsubscribe work without authentication and immediately update internal eligibility.
- [x] 9. Add request/service tests for duplicate submissions, expired/invalid tokens, replay, enumeration and races.

### Implementation Summary

**Services Created:**
- `Newsletter::SubscribeService` — Public subscription handling with proper new vs. existing detection
- `Newsletter::ConfirmService` — Token confirmation with 24-hour expiry
- `Newsletter::UnsubscribeService` — Token-based and authenticated unsubscribe (immediate local effect)
- `Newsletter::ResubscribeService` — Explicit resubscribe for previously unsubscribed users

**Controllers Created:**
- `Api::V1::NewsletterSubscriptionsController` — POST /api/v1/newsletter/subscriptions (public, Turnstile-protected)
- `Api::V1::NewsletterConfirmationsController` — GET /api/v1/newsletter/confirm (public, token-based)
- `Api::V1::NewsletterUnsubscribesController` — POST /api/v1/newsletter/unsubscribe (public, token-based)
- `Api::V1::AccountNewsletterSubscriptionsController` — GET/POST /api/v1/account/newsletter_subscription (authenticated)

**Jobs Created:**
- `Newsletter::SendConfirmationJob` — Async confirmation email delivery
- `Newsletter::SyncSubscriptionJob` — Provider sync with exponential backoff retry
- `Newsletter::ProcessProviderEventJob` — Webhook event processing

**Provider Abstraction:**
- `Newsletter::Provider` contract with `sync_subscription`, `suppress_contact`, `process_webhook`
- `Newsletter::FakeProvider` for testing without external dependencies

**Mailer:**
- `NewsletterConfirmationsMailer` with text and HTML templates

**Routes Added:**
- `POST /api/v1/newsletter/subscriptions`
- `GET /api/v1/newsletter/confirm`
- `POST /api/v1/newsletter/unsubscribe`
- `GET /api/v1/account/newsletter_subscription`
- `POST /api/v1/account/newsletter_subscription`
- `POST /api/v1/newsletter/provider_webhooks/:provider`

**Test Results:**
- 24 service examples, 0 failures
- 42 model examples, 0 failures
- All existing tests still pass

**Documentation:** See `PHASE_2_DOMAIN_SERVICES_API.md` for detailed implementation notes and deviations.

**Exit criteria** ✅ **ALL MET**
- Public and authenticated subscription flows work without an external provider.
- Unsubscribe is immediate and login-free.
- Token handling and enumeration protections are tested.
- API responses are stable and documented.

---

## Phase 3 — Confirmation email and provider-neutral delivery boundary

**Goal:** deliver confirmation messages while keeping newsletter logic independent from transactional provider implementations.

### Tasks
1. Decide whether confirmation email uses the existing Action Mailer path or a separate newsletter notification adapter.
2. Prefer reuse of existing Action Mailer rendering/delivery for a simple one-to-one confirmation message if appropriate; keep the newsletter domain independent of which transport Action Mailer uses.
3. Add a dedicated newsletter confirmation mailer/template if that matches current conventions.
4. Enqueue confirmation after commit through Active Job.
5. Add a provider-neutral newsletter integration interface for contact sync/suppression and future campaign operations.
6. Add a fake/test adapter and contract tests.
7. Keep bulk campaigns out of the transactional mail path.
8. Record delivery/sync status separately from consent status.
9. Ensure provider outages do not undo a local consent record.

### AI-agent prompt

> Implement Phase 3 in `wine_words_api`.
>
> Review the current Action Mailer architecture (`MailTransport`, `DynamicDelivery`, `MailSender`, provider adapters, jobs and mailer templates). Reuse it for a low-volume confirmation email only if that is consistent with the existing architecture. Do not make the newsletter domain depend on Brevo, Resend or a specific Action Mailer transport.
>
> Create the confirmation mailer/template and enqueue delivery after the subscription transaction commits. Ensure retry behaviour does not generate duplicate consent events or create invalid tokens.
>
> Define a small provider-neutral newsletter adapter contract for the operations actually needed by the product (at minimum contact synchronization and suppression; campaign operations may be deferred). Keep provider-specific payloads, IDs, webhooks and credentials inside adapter implementations.
>
> Implement a fake/test adapter and contract tests. Do not create a Brevo-specific subscription model, migration, API route or frontend type. Do not use the transactional mail transport as a bulk campaign sender.
>
> Record delivery/synchronization state separately from consent. A provider outage must not erase a valid local subscription or delay an unsubscribe from taking effect locally.
>
> Add focused mailer, job, service and adapter contract tests. Explain which parts are shared with existing transactional email and which remain independent.

**Exit criteria**
- Confirmation email works through the current configured mail delivery without hard-coding a provider.
- Newsletter domain tests pass with a fake adapter.
- Provider-specific code is isolated.
- No bulk marketing campaigns are sent through transactional mail.

---

## Phase 4 — Frontend public signup, confirmation and unsubscribe

**Goal:** provide a complete anonymous subscriber journey.

### Tasks
1. Locate and inspect the actual public page/layout components.
2. Build a reusable newsletter signup component.
3. Add it to agreed public locations and/or a dedicated page.
4. Add typed newsletter API client module and types.
5. Build confirmation outcome UI.
6. Build public unsubscribe UI that works without login.
7. Handle pending, already subscribed, invalid/expired token and generic response states.
8. Ensure keyboard accessibility, mobile layout, loading states and error messaging.
9. Add component/API tests.

### AI-agent prompt

> Implement Phase 4 in `wine_words_frontend`.
>
> Re-check the current frontend routing, public layouts, API service factories, form components, styling conventions and test patterns. Locate the real public pages where a newsletter signup is appropriate; do not invent duplicate page structures.
>
> Add a reusable, accessible signup component requiring only an email address. Add it to the agreed public locations. Use a dedicated typed newsletter API module rather than placing newsletter requests inside the follow-notification API.
>
> Implement confirmation and unsubscribe outcome pages/routes. Unsubscribe must work without login. The UI must not require account creation or additional personal information. Do not put email addresses or raw tokens into analytics events or console logs.
>
> Support loading, generic submitted, pending confirmation, confirmed, already subscribed, unsubscribed, invalid/expired token and recoverable error states. Avoid revealing whether an email is registered in Wine Words.
>
> Add tests for public signup, confirmation, unsubscribe, accessibility-relevant labels and error handling. Do not add account registration checkbox or Account Settings controls in this phase.

**Exit criteria**
- Anonymous users can subscribe and confirm.
- Anonymous users can unsubscribe.
- UI uses typed API contracts and does not depend on a provider.
- Component and route tests pass.

---

## Phase 5 — Registration and Account Settings integration

**Goal:** connect the independent newsletter subscription to existing users without changing account semantics.

### Tasks
1. Add an optional unchecked consent checkbox to the real React signup UI.
2. Extend `SignUpPayload`, API request and Rails strong parameters.
3. Record consent only when explicitly checked.
4. Add a Newsletter section to Account Settings, preferably as a focused child component.
5. Add current-user newsletter status and explicit subscribe/unsubscribe/resubscribe controls.
6. Link an anonymous subscription to a User only when normalized emails match and the association is safe.
7. Audit social signup, invitation acceptance and admin-created accounts; do not implicitly opt them in.
8. Ensure changing login email does not silently transfer marketing consent.
9. Add frontend and API integration tests.

### AI-agent prompt

> Implement Phase 5 across `wine_words_api` and `wine_words_frontend`.
>
> Add an optional, unchecked newsletter consent checkbox to the actual existing signup flow. Update TypeScript payload types and Rails strong parameters. Record a consent event only when the user affirmatively checks the box. Account creation must succeed when the box is unchecked, and marketing consent must never be a required condition of registration.
>
> Add a dedicated Newsletter section in Account Settings. It must load and update newsletter state through the new newsletter API, not through `NotificationPreference`. Clearly distinguish newsletter marketing from follow email notifications and analytics opt-out.
>
> When an anonymous subscriber later creates an account with the same normalized email, link the existing subscription safely without duplicating it or changing an unsubscribed/suppressed state. Do not transfer consent when a user's account email changes unless a separate verified workflow is implemented.
>
> Audit social signup, invitation acceptance, managed-user creation and any alternate registration path. None may implicitly subscribe a person.
>
> Add API request tests and frontend tests covering checked/unchecked registration, existing subscribed/unsubscribed contacts, anonymous-to-user linking, duplicate prevention and separation from notification preferences. Preserve existing account settings behaviour and tests.

**Exit criteria**
- Signup checkbox is optional and unchecked by default.
- Existing users can independently manage newsletter status.
- No alternate signup flow implies consent.
- Existing notification and analytics preferences remain unchanged.

---

## Phase 6 — First marketing-provider adapter and synchronization

**Goal:** connect the provider-neutral system to one selected provider without contaminating the domain.

### Tasks
1. Select the initial provider only after comparing operational needs, costs, audience management, unsubscribe handling, webhooks, API access and deliverability.
2. Implement the adapter against the Phase 3 contract.
3. Isolate credentials and provider configuration.
4. Implement idempotent contact sync and suppression.
5. Implement provider webhook authentication/signature validation.
6. Map bounce, complaint, unsubscribe and relevant provider events into internal events.
7. Prevent stale provider events/jobs from reactivating a contact.
8. Add adapter contract tests and provider-specific tests with mocked HTTP.
9. Document setup and replacement procedure.

### AI-agent prompt

> Implement Phase 6 using the marketing provider selected by the project owner. Do not assume Brevo; do not select a provider without documenting the trade-offs and receiving approval if the choice has not already been made.
>
> Implement the provider as an adapter behind the existing provider-neutral newsletter contract. Keep provider-specific API payloads, credentials, contact identifiers, list/audience identifiers, webhook formats and error mapping inside that adapter. Do not add provider-specific columns to `NewsletterSubscription` or expose provider concepts in public API/React types.
>
> Wine Words remains the source of truth for consent and eligibility. Synchronize only confirmed, currently subscribed contacts. Unsubscribes and suppressions must take priority over stale provider data. A provider webhook or retrying job must never reactivate an unsubscribed contact.
>
> Verify webhook signatures using the provider's documented mechanism, make event processing idempotent, and safely map bounces/complaints/unsubscribes into internal state. Do not trust arbitrary webhook payloads.
>
> Add mocked HTTP tests, adapter contract tests, retry/failure tests and documentation for credentials, webhooks, monitoring and switching providers. Do not build campaign authoring unless it is explicitly included in the approved scope.

**Exit criteria**
- One provider adapter works end to end.
- Domain/API/frontend remain provider-neutral.
- Provider webhooks are verified and idempotent.
- Unsubscribe/suppression cannot be undone by synchronization.

---

## Phase 7 — Admin operations and campaign workflow (scope decision)

**Goal:** give Wine Words staff the minimum safe operational controls and decide how campaigns will be authored/sent.

### Tasks
1. Decide whether campaign creation belongs inside Wine Words or in the selected provider's campaign UI.
2. If campaigns remain provider-managed, define a safe audience-sync/export process and preserve Wine Words as eligibility source of truth.
3. If campaigns are managed in Wine Words, design campaign records, content editor, preview, test-send, approval, scheduling, batch delivery, cancellation and audit trail as a separate scope.
4. Provide admin visibility into subscriber counts by status and synchronization failures.
5. Add authorised search/list/status operations only if needed.
6. Add explicit consent-evidence handling for any imports.
7. Prevent campaigns to pending, unsubscribed or suppressed contacts.
8. Ensure each campaign has sender identity, contact details and a working unsubscribe facility.
9. Add tests for authorisation, audience eligibility and campaign send safety.

### AI-agent prompt

> Assess and implement Phase 7 only after the owner decides whether campaign authoring is managed inside Wine Words or in the selected provider.
>
> First compare the simplest operational options. Do not build a full email marketing platform inside Wine Words unless there is a clear requirement. If the provider's campaign editor is used, ensure the synced audience is derived from Wine Words' current eligible subscriptions and that provider-side unsubscribe events flow back.
>
> If an admin interface is required, follow existing role/policy conventions. Show aggregate counts and sync health; protect subscriber personal data; paginate and audit manual changes. Any manual import must require documented consent evidence and deduplicate normalized addresses.
>
> If in-app campaigns are approved, implement a separate campaign domain with draft/preview/test-send/approval/schedule/send/cancel states, idempotent batches and audit history. Re-check eligibility immediately before each send batch. Exclude pending, unsubscribed and suppressed contacts.
>
> Add tests proving that no campaign can target an ineligible contact and that permissions prevent unauthorised access or sending. Keep provider-specific campaign payloads inside the adapter.

**Exit criteria**
- The chosen campaign operating model is documented.
- Admin functions are minimal, authorised and audited.
- No campaign can target a pending, unsubscribed or suppressed contact.

---

## Phase 8 — Security, compliance, privacy and deliverability review

**Goal:** verify the full system is safe and compliant before production.

### Tasks
1. Review consent wording and evidence retention with current Australian requirements.
2. Verify sender identity/contact details and unsubscribe in every marketing message.
3. Verify unsubscribe works without login, within required timelines, and remains functional after campaign delivery.
4. Test token entropy, hashing, expiry, replay, leakage and scanner behaviour.
5. Test public signup rate limiting, Turnstile, enumeration resistance and abuse handling.
6. Review logs, analytics, audit events and error monitoring for personal data/token leakage.
7. Review privacy policy, retention, deletion and provider processor disclosures.
8. Test hard bounce/complaint suppression and provider outage/recovery.
9. Test sender domain authentication (SPF, DKIM, DMARC) and deliverability configuration for whichever provider is selected.
10. Confirm transactional email remains unaffected.
11. Run backend/frontend full test suites and relevant security/static checks.

### AI-agent prompt

> Perform Phase 8 as a security/compliance and operational audit. Do not assume passing unit tests is sufficient.
>
> Review the full signup-to-confirmation-to-campaign-to-unsubscribe lifecycle against current Australian Spam Act/ACMA guidance. Confirm that express consent is recorded, marketing messages identify Wine Words and provide contact details, unsubscribe is easy and does not require login, and requests are processed within the applicable timeframe. Keep transactional and marketing messages separate.
>
> Test token handling, account enumeration, public endpoint abuse, Turnstile/rate limiting, webhook verification, idempotency, stale jobs, provider outage/recovery, bounce/complaint suppression, account deletion and email changes.
>
> Search logs, audit records, analytics and error reporting for raw tokens, unnecessary email exposure, secrets or provider payload leakage. Review data retention and Privacy Policy implications.
>
> Verify sender-domain authentication and the selected provider's unsubscribe behaviour. Confirm that a provider-side unsubscribe is reflected locally and that local unsubscribe immediately prevents future campaign sends.
>
> Run relevant Rails and React tests, lint/type checks and security checks. Produce a release-blocker list and do not deploy if critical consent, unsubscribe, authentication or data-leakage issues remain.

**Exit criteria**
- Compliance and security checklist passes.
- Provider and local suppression are consistent.
- Transactional email and account workflows remain intact.
- No critical/high release blockers remain.

---

## Phase 9 — Production rollout, monitoring and maintenance

**Goal:** release safely and monitor the newsletter lifecycle.

### Tasks
1. Deploy migrations using the repository's normal migration process.
2. Deploy API and frontend in a backwards-compatible order.
3. Configure the selected provider adapter and webhook endpoint securely.
4. Start with public signup and confirmation; verify delivery with controlled test addresses.
5. Enable signup checkbox and Account Settings controls after API readiness.
6. Do not bulk-subscribe existing users.
7. If importing any existing list, require evidence of consent and run a dry-run deduplication/suppression report first.
8. Monitor confirmation delivery, queue failures, sync lag, bounce/complaint rates, unsubscribes and provider errors.
9. Provide operational runbooks for provider outage, webhook failure, accidental campaign, and provider migration.
10. Document how to replace the provider without changing newsletter domain data.

### AI-agent prompt

> Prepare and execute Phase 9 only with explicit production-release approval.
>
> Review deployment configuration, migrations, queue processing, secrets, webhook routing, health checks and rollback strategy. Deploy in a backwards-compatible order. Do not import or subscribe existing Wine Words users automatically.
>
> Use controlled test addresses to verify public signup, confirmation, account settings, provider sync, unsubscribe, provider webhook and suppression. Verify that a local unsubscribe blocks a send even if the provider has stale data.
>
> Add operational monitoring for pending confirmations, failed jobs, provider sync lag, webhook failures, bounces, complaints and unsubscribe processing. Do not log raw tokens or secrets.
>
> Produce a release report with deployment revisions, migration result, test evidence, monitoring status, rollback steps and unresolved risks. Do not send a real marketing campaign without explicit approval.

**Exit criteria**
- Production signup and unsubscribe journeys are verified.
- No existing users were automatically subscribed.
- Monitoring and recovery procedures are documented.
- Provider replacement remains an adapter/configuration task, not a domain rewrite.

---

# 10. Suggested initial release scope

To keep the first release manageable, I recommend:

**Include**
- independent `NewsletterSubscription` domain;
- anonymous public signup;
- double opt-in confirmation;
- anonymous unsubscribe;
- optional unchecked signup checkbox;
- Account Settings newsletter controls;
- consent history;
- provider-neutral adapter contract;
- fake/test adapter;
- one real provider adapter after provider selection;
- basic admin visibility or operational reporting;
- compliance/security tests.

**Defer unless needed**
- multiple newsletter categories;
- subscriber interest profiling;
- complex segmentation;
- in-app campaign editor;
- marketing automation journeys;
- A/B testing;
- advanced campaign analytics dashboards;
- automated personalised recommendations;
- imports of historic contacts without strong consent evidence.

Start with one Wine Words newsletter. Design the internal domain so categories can be introduced later without prematurely building a generic marketing platform.

---

# 11. Definition of done

The feature is complete when:

- A visitor can subscribe without a Wine Words account.
- A visitor must confirm before becoming an eligible subscriber.
- A registered user can independently opt in or out.
- The registration checkbox is optional and unchecked by default.
- Existing users are not automatically subscribed.
- Consent evidence is retained and auditable.
- Unsubscribe works without login and takes effect locally immediately.
- Transactional mail and follow-notification preferences are unaffected.
- A provider outage does not corrupt local consent.
- The selected provider is isolated behind an adapter.
- Replacing the provider does not require changes to newsletter domain models, public APIs or frontend components.
- Provider webhooks cannot reactivate an unsubscribed/suppressed contact.
- No campaign can target pending, unsubscribed or suppressed contacts.
- Relevant backend/frontend tests and security checks pass.
- Privacy, sender identification, unsubscribe and operational documentation are updated.

---

# 12. Final instruction to the implementation agent

This document is a **suggested implementation plan**, not an inflexible specification. The agent must inspect the complete current repositories and understand existing architecture before making changes. It is explicitly encouraged to identify inconsistencies, duplicated code, unnecessary abstractions, missing safeguards and better reuse opportunities.

Do not implement every phase in one large change. Work phase by phase, report findings and decisions, keep API and frontend contracts aligned, and run the relevant tests after each phase.

If the current repository already provides a simpler or more robust solution, prefer that solution and explain why. Do not introduce a second abstraction where an existing one is appropriate; equally, do not force newsletter marketing into transactional email or notification preferences just to reuse code.

**Provider independence is non-negotiable:** no Brevo assumptions in the newsletter domain, no provider-specific fields in core subscription records, and no frontend dependency on a provider. The email marketing provider is an implementation detail behind a replaceable adapter.
