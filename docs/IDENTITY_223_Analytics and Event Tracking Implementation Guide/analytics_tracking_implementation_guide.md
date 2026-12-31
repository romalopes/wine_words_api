# Analytics and Event Tracking Implementation Guide

## GA4, Google Tag Manager, Meta Pixel, PostHog and Microsoft Clarity

**Projects:** Wine Words and BeachVolleyballHub\
**Stack:** Rails API + React/Vite frontend\
**Deployment context:** Cloudflare Pages frontends, separate Rails API
services\
**Audience:** Project owner, developer and AI coding agents (Codex,
Cline, Cursor)

> This guide is an implementation blueprint, not legal advice. Confirm
> privacy, consent, retention and advertising requirements for each
> business and audience before enabling tracking in production.

------------------------------------------------------------------------

# 1. Goals and recommended architecture

Use the tools for distinct jobs:

  -----------------------------------------------------------------------
  Tool                    Responsibility          Recommended integration
  ----------------------- ----------------------- -----------------------
  Google Tag Manager      Deploy and manage       Install GTM container
  (GTM)                   third-party tags        once in each frontend

  Google Analytics 4      Website traffic,        Deploy Google tag and
  (GA4)                   acquisition and         GA4 events through GTM
                          conversion analytics    

  Meta Pixel              Meta advertising        Deploy through GTM,
                          attribution and         only when advertising
                          conversion measurement  use justifies it

  PostHog                 Product analytics,      Install official
                          feature adoption,       React/JS SDK directly
                          funnels, retention and  in frontend
                          optional session replay 

  Microsoft Clarity       Session recordings,     Install via GTM or
                          heatmaps and UX         official npm
                          friction                integration; choose one
                                                  method
  -----------------------------------------------------------------------

## 1.1 Architecture rules

1.  Create separate production analytics destinations for Wine Words and
    BeachVolleyballHub. Do not mix their users or events.
2.  Create separate staging/test destinations where practical. At
    minimum, make staging traffic clearly identifiable and exclude it
    from production reports.
3.  Install one GTM container per frontend website. Do not install the
    same container twice.
4.  Use GTM to deploy GA4 and Meta Pixel. Do not also hard-code those
    same tags in React.
5.  Use the PostHog SDK directly in React. This enables controlled user
    identification, custom events, feature flags and product analytics.
6.  Use one Clarity installation method only. If installed through GTM,
    do not also add the Clarity npm package or snippet.
7.  Build one typed/central event API in each frontend. Application
    features call that API; the API forwards approved events to the
    enabled destinations.
8.  Do not send passwords, message contents, email addresses, names,
    phone numbers, precise location, free-text input, tokens or other
    sensitive data to analytics.
9.  Do not treat analytics as an audit log. Important business/security
    actions must remain recorded in Rails using normal application
    records or audit logs.
10. Tracking must respect the user's consent choices and the applicable
    privacy requirements.

## 1.2 High-level flow

``` text
React / Vite application
        |
        +--> Consent manager
        |
        +--> Central analytics/event API
                 |
                 +--> dataLayer --> GTM
                 |                  +--> GA4
                 |                  +--> Meta Pixel (if enabled/consented)
                 |                  +--> Microsoft Clarity (if enabled/consented)
                 |
                 +--> PostHog React/JS SDK
                          +--> Product events
                          +--> Funnels and retention
                          +--> Optional session replay
```

The event API is the application integration boundary. It does not mean
every event must be sent to every destination. The implementation must
define an explicit destination policy for each event.

## 1.3 Domain and environment inventory

Confirm the current canonical production URLs before creating
properties. Known project domains from the current deployment context
include:

  ------------------------------------------------------------------------------------------------------------
  Product                 Frontend                           API
  ----------------------- ---------------------------------- -------------------------------------------------
  BeachVolleyballHub      `https://beachvolleyballhub.com`   `https://api.beachvolleyballhub.com`

  Wine Words              `https://wine-words.com`           `https://api.wine-words.beachvolleyballhub.com`
  ------------------------------------------------------------------------------------------------------------

Also list: - Cloudflare Pages preview URLs. - Any production
`workers.dev` or legacy domains still in use. - Local development
URLs. - Staging URLs, if configured.

Do not automatically track preview deployments as production. Do not
assume an old deployment URL is still canonical; verify DNS and current
Cloudflare Pages settings first.

------------------------------------------------------------------------

# 2. Before creating accounts

## 2.1 Prepare account ownership and access

Use business-controlled accounts rather than a developer's personal
account wherever possible.

-   Use a dedicated business Google account or a managed Google
    Workspace identity.
-   Use the business Meta Business Portfolio and assign appropriate
    people access.
-   Create PostHog organisation/projects under a business-controlled
    owner.
-   Create Microsoft Clarity projects under a business-controlled
    Microsoft identity.
-   Enable multi-factor authentication on all provider accounts.
-   Add at least one trusted backup administrator.
-   Give developers only the access they need.
-   Keep an inventory of owners, administrators, project IDs, billing
    status and recovery contacts.

Do not place passwords, recovery codes or private API credentials in
Git, prompts, issue comments or this document.

## 2.2 Decide naming conventions

Suggested names:

  -----------------------------------------------------------------------------------------------
  Provider                Wine Words production           BeachVolleyballHub production
  ----------------------- ------------------------------- ---------------------------------------
  GTM                     `Wine Words - Production Web`   `BeachVolleyballHub - Production Web`

  GA4                     `Wine Words - Production`       `BeachVolleyballHub - Production`

  Meta dataset/pixel      `Wine Words Website`            `BeachVolleyballHub Website`

  PostHog project         `wine-words-production`         `beachvolleyballhub-production`

  Clarity project         `Wine Words - Production`       `BeachVolleyballHub - Production`
  -----------------------------------------------------------------------------------------------

Use corresponding `- Staging` names for non-production environments.

## 2.3 Prepare a secure configuration inventory

Record IDs, not secrets:

  ----------------------------------------------------------------------------
  Setting                 Wine Words                   BeachVolleyballHub
  ----------------------- ---------------------------- -----------------------
  GTM container ID        `GTM-...`                    `GTM-...`

  GA4 Measurement ID      `G-...`                      `G-...`

  Meta Pixel ID           `...`                        `...`

  PostHog project key     `...`                        `...`

  PostHog host            `https://us.i.posthog.com`   Same or selected region
                          or selected region           

  Clarity project ID      `...`                        `...`
  ----------------------------------------------------------------------------

A browser-visible GTM ID, GA4 Measurement ID, Meta Pixel ID, PostHog
project key and Clarity project ID are not server secrets. Nevertheless,
configure them through environment variables so staging and production
can use different IDs.

Never expose a PostHog personal API key, Meta access token, Google
service-account credential or other server credential in a `VITE_`
variable.

------------------------------------------------------------------------

# 3. Create Google Tag Manager (GTM)

Official entry point: https://tagmanager.google.com/

Official setup guide:
https://support.google.com/tagmanager/answer/14842164

Create a separate web container for each frontend website.

## 3.1 Account and container creation

For each product:

1.  Open Google Tag Manager.
2.  Sign in with the business-controlled Google account.
3.  Select **Create Account**.
4.  Set the account name to the business/organisation name.
5.  Set the country to Australia.
6.  Configure data-sharing choices deliberately.
7.  Create a container named after the production website.
8.  Select **Web** as the container type.
9.  Accept the terms.
10. Save the container ID (`GTM-...`).
11. Repeat for the other product.
12. Create staging containers if you want complete isolation between
    staging and production.

A single GTM account can own multiple containers. The two products
should not share one web container because their tags, consent choices
and analytics destinations are different.

## 3.2 Install GTM in the React/Vite frontend

1.  Open the container's installation instructions.
2.  Copy the exact script and noscript snippets supplied by Google.
3.  Ask the coding agent to inspect the existing Vite HTML entry point,
    usually `index.html`.
4.  Install the snippets once, in the correct locations.
5.  Do not add GA4, Meta Pixel or Clarity snippets separately if those
    tags will be deployed by GTM.
6.  Use the correct container ID for each environment.
7.  Verify that the container is not duplicated by a layout, React
    component, tag manager plugin or another script.

For a Vite application, the HTML entry point is normally the appropriate
place for the GTM bootstrap code. The agent must inspect the repository
before editing it.

## 3.3 Configure GTM workspaces and tags

Create a workspace for the initial implementation. Use clear names and
descriptions.

Recommended tags:

-   Google tag / GA4 configuration.
-   GA4 custom event tags, if using dataLayer events.
-   Meta Pixel base tag.
-   Meta Pixel standard-event tags.
-   Microsoft Clarity tag, if choosing GTM installation.

Recommended variables:

-   `DLV - event`
-   `DLV - event_id`
-   `DLV - event_source`
-   `DLV - page_type`
-   `DLV - consent_analytics`
-   `DLV - consent_marketing`

Recommended triggers:

-   Consent initialisation / consent update.
-   All approved page views.
-   Custom event triggers based on the approved event names.
-   Marketing conversion triggers only when marketing consent permits
    them.

Avoid a catch-all trigger that sends every application event to every
vendor.

## 3.4 Preview, publish and rollback

1.  Select **Preview** in GTM.
2.  Enter the staging URL.
3.  Use Tag Assistant to inspect the container.
4.  Verify which tags fire and which do not.
5.  Test consent denied and consent granted states.
6.  Confirm each event fires once.
7.  Check that no sensitive values are included in the dataLayer.
8.  Publish with a descriptive version name and change description.
9.  Record the version number and date.
10. If a release breaks tracking, use GTM version history to restore the
    last known-good version.

Suggested version names: - `v1 - Initial analytics foundation` -
`v2 - Registration and onboarding events` -
`v3 - Marketing conversion events`

Official references: - Create account/container:
https://support.google.com/tagmanager/answer/14842164 - Install web
container: https://support.google.com/tagmanager/answer/14847097 -
Preview and debug:
https://support.google.com/tagmanager/answer/6107056 - Publish versions:
https://support.google.com/tagmanager/answer/6107163

------------------------------------------------------------------------

# 4. Create and configure Google Analytics 4 (GA4)

Official entry point: https://analytics.google.com/

Official setup guide:
https://support.google.com/analytics/answer/14183469

## 4.1 Create accounts/properties

For each product:

1.  Open Google Analytics.
2.  Create or select the business-controlled Analytics account.
3.  Create a GA4 property.
4.  Use a clear product/environment name.
5.  Set reporting time zone to the business reporting time zone (for
    these projects, consider Australia/Sydney).
6.  Set currency to AUD where revenue reporting is relevant.
7.  Create a **Web** data stream.
8.  Enter the canonical production domain.
9.  Name the stream clearly.
10. Save the Measurement ID (`G-...`).
11. Review Enhanced Measurement settings. Enable only the interactions
    you want to collect.
12. Repeat for staging, preferably with a separate property or stream
    and clear exclusion strategy.

Do not use one GA4 property for both products unless there is a
deliberate cross-product reporting requirement and a documented
identity/data-governance design.

## 4.2 Connect GA4 through GTM

Recommended implementation: GTM manages the Google tag.

1.  Open the correct GTM container.
2.  Create a Google tag.
3.  Enter the matching GA4 Measurement ID.
4.  Configure the intended initialisation trigger.
5.  Review consent settings and ensure the tag follows the consent
    design in Section 9.
6.  Save.
7.  Use Tag Assistant Preview.
8.  Confirm GA4 receives a page view.
9.  Publish the GTM container only after validation.

Do not also paste the standalone GA4 `gtag.js` snippet into
`index.html`. That can cause duplicate page views and duplicate events.

Official GTM-to-GA4 guide:
https://support.google.com/tagmanager/answer/9442095

## 4.3 Configure GA4 property settings

Review and configure:

-   Data retention settings.
-   Internal traffic definition and testing.
-   Unwanted referrals, where relevant.
-   Domain/cross-domain measurement if users genuinely navigate between
    domains that should be one measured journey.
-   Reporting identity and Google Signals settings in light of privacy
    choices.
-   Data filters for developer/internal traffic.
-   Event naming and custom dimensions.
-   Key events (formerly called conversions).
-   Links to Google Ads only if used.
-   Search Console linking if useful and available.

Do not automatically configure cross-domain measurement between Wine
Words and BeachVolleyballHub. They are separate products and should
generally remain separate measurement contexts.

If the frontend and API use different subdomains, do not assume API
calls need to be tracked as page views. Normally track user-facing
routes and approved application events in the frontend.

## 4.4 Recommended GA4 events

Use GA4 recommended event names when their meaning matches the
documented definition. Examples:

-   `sign_up`
-   `login`
-   `view_item` where appropriate
-   `generate_lead`
-   `purchase` only for a real completed purchase
-   `begin_checkout` only if a checkout flow exists

For product-specific actions, use consistent custom event names such as
`group_created` or `wine_review_published`.

Suggested parameters: - `event_id` (unique event identifier, if useful
for reconciliation) - `event_source` (`web`) - `app_environment`
(`production`, `staging`, `development`) - `feature_area` -
`content_type` - `subscription_tier` (only if approved and
non-sensitive) - `organisation_type` (only if useful and
non-identifying)

Do not send: - Email, full name, username or phone number. -
Message/comment/review body text. - Passwords or authentication
tokens. - Precise GPS coordinates or home address. - Raw URLs containing
tokens or personal data. - Unfiltered search terms if they may contain
personal data.

## 4.5 Verify GA4

1.  Open GTM Preview and connect to staging.
2.  Navigate through the application.
3.  Open GA4 Realtime and DebugView.
4.  Confirm page views and custom events arrive.
5.  Confirm route changes in the React single-page app are counted once.
6.  Confirm events are not duplicated by both Enhanced Measurement and
    custom code.
7.  Check event parameters.
8.  Verify internal/staging traffic handling.
9.  After production deployment, check Realtime and standard reports
    over the following days.

Official references: - GA4 setup:
https://support.google.com/analytics/answer/14183469 - Cross-domain
measurement: https://support.google.com/analytics/answer/10071811 -
Unwanted referrals: https://support.google.com/analytics/answer/10327750

------------------------------------------------------------------------

# 5. Create Meta Business assets and Meta Pixel

Official entry point: https://business.facebook.com/ Events Manager:
https://business.facebook.com/events_manager/

Meta Pixel overview: https://www.facebook.com/business/tools/meta-pixel

## 5.1 Decide whether a Pixel is needed

Create a Pixel only if the business intends to use Meta advertising,
conversion attribution or permitted audience measurement.

Do not install Meta Pixel merely because it is available. It is an
advertising technology and requires careful consent and
data-minimisation controls.

Create separate website datasets/pixels for Wine Words and
BeachVolleyballHub unless the business has a documented reason to
combine them.

## 5.2 Create business assets

For each product:

1.  Sign in to the correct Meta Business Portfolio.
2.  Confirm that the business owns or controls the relevant Facebook
    Page and ad account, if applicable.
3.  Open Events Manager.
4.  Select **Connect Data**.
5.  Select **Web**.
6.  Choose **Meta Pixel** or the currently presented website dataset
    option.
7.  Give it a clear name.
8.  Enter the canonical website domain.
9.  Complete the setup flow.
10. Record the Pixel/dataset ID.
11. Assign access to the correct business people and ad account.
12. Do not share personal access tokens with developers.

Meta's interface may change labels as it evolves its dataset and Pixel
tooling. Follow the current Events Manager workflow.

## 5.3 Install through GTM

1.  Open the matching GTM container.
2.  Add a Meta Pixel tag using a trusted supported template or the
    official code/instructions.
3.  Configure the base Pixel initialisation.
4.  Ensure it fires only when the applicable marketing consent is
    granted.
5.  Add approved standard-event tags.
6.  Avoid installing a second Pixel through a React library or
    hard-coded snippet.
7.  Test in GTM Preview and Meta Events Manager Test Events.
8.  Use the Meta Pixel Helper browser extension as an additional
    diagnostic.
9.  Publish only after confirming correct consent behaviour and no
    duplicate events.

## 5.4 Map application events to Meta standard events

Only map an event if the semantics match Meta's documented standard
event.

Examples: - Account registration completed: `CompleteRegistration`. - A
genuine lead/contact enquiry: `Lead`. - A genuine paid subscription
transaction: `Purchase`, with accurate value and currency, only if the
transaction is completed and the implementation meets Meta's
requirements. - A meaningful content view: `ViewContent`, if useful for
the advertising objective.

Do not map every button click to a conversion. Do not report a
subscription purchase when a user merely opens a subscription page.

## 5.5 Pixel and Conversions API

Meta may recommend the Conversions API (CAPI) to improve event coverage.
Treat this as a separate, later project.

If CAPI is added: - Send events from a trusted Rails backend, not with a
secret in the browser. - Follow Meta's current hashing, consent,
data-processing and event-matching requirements. - Use the same
`event_name` and `event_id` for corresponding browser/server copies so
Meta can deduplicate them. - Do not send server events that bypass a
user's consent choice. - Do not send sensitive or unnecessary personal
data. - Keep access tokens in server-side secrets/environment
configuration. - Test deduplication and event match quality before
relying on reports.

Official references: - Meta Pixel:
https://developers.facebook.com/docs/meta-pixel/ - Events Manager:
https://www.facebook.com/business/tools/meta-pixel

------------------------------------------------------------------------

# 6. Create PostHog organisation and projects

Official entry point: https://app.posthog.com/ Documentation:
https://posthog.com/docs

PostHog is the primary product-analytics tool in this proposed
architecture.

## 6.1 Create organisation and projects

1.  Open PostHog.
2.  Create an account using a business-controlled email identity.
3.  Create or select the organisation.
4.  Select the data-hosting region deliberately. Consider data
    residency, contractual terms, latency and applicable privacy
    requirements.
5.  Create a project for Wine Words production.
6.  Create a project for BeachVolleyballHub production.
7.  Create separate staging projects if possible.
8.  Record each project's public project key and ingestion host.
9.  Invite team members with role-appropriate access.
10. Review project privacy, retention and session replay settings.

Do not put a personal API key in the frontend. The frontend uses the
project's public client key, not an administrative key.

## 6.2 Install the React SDK

Follow the current official React guide:
https://posthog.com/docs/libraries/react

For a standard React/Vite app, PostHog currently documents installing
`posthog-js` and `@posthog/react`. Verify current package versions and
the current recommended setup before changing dependencies.

Typical environment variables:

``` env
VITE_POSTHOG_PROJECT_TOKEN=your_public_project_key
VITE_POSTHOG_HOST=https://us.i.posthog.com
```

Use the host displayed in the project's settings; do not assume the US
host if the project is in another region.

Add the variables to: - Local `.env`/`.env.local` (not committed). -
Cloudflare Pages environment variables for the relevant deployment
environment. - CI/deployment configuration where required.

Initialise PostHog once near the React application root. Do not
initialise it inside a component that can mount repeatedly.

## 6.3 Configure identity correctly

After a user successfully authenticates:

-   Call `identify` with a stable, non-PII internal account ID.
-   Avoid email addresses, names or usernames as the primary distinct
    ID.
-   Send only approved, useful person properties.
-   On logout, call `reset` so another person using the same browser
    does not inherit the prior identity.
-   Ensure account switching updates identity correctly.
-   Do not identify a user before authentication succeeds.
-   Do not use a shared ID such as `anonymous` for all visitors.

If an account can have multiple profiles or roles, decide whether
analytics identity represents the Account or a specific profile. For
these products, Account-level identity is likely the most stable
starting point. Do not send profile details that could expose sensitive
attributes.

## 6.4 Configure PostHog features deliberately

Start with: - Product analytics. - Explicit custom events. - Funnels. -
Retention. - Cohorts. - Feature flags only when there is a real
rollout/testing requirement.

Enable session replay only after privacy review: - Mask sensitive inputs
and application areas. - Exclude messaging content and private account
details. - Exclude review/comment text where appropriate. - Avoid
recording pages that expose personal or sensitive information. - Verify
masking by watching a test recording. - Respect consent and opt-out.

Autocapture can create large volumes of low-value events. Prefer
explicit events for important business actions. If autocapture is
enabled, review its privacy configuration and volume regularly.

## 6.5 Build useful insights

Create dashboards for each product.

Suggested dashboard sections: - Acquisition and activation. -
Registration funnel. - Onboarding completion. - Weekly/monthly active
users. - Feature adoption. - Retention cohorts. - Subscription
conversion. - Errors or failed workflows, if instrumented without
sensitive data.

Do not assume PostHog's event counts will equal GA4 or Meta counts. They
have different identity, consent, attribution, filtering and
event-processing rules.

Official references: - React integration:
https://posthog.com/docs/libraries/react - Installation:
https://posthog.com/docs/getting-started/install - SDK selection:
https://posthog.com/docs/libraries

------------------------------------------------------------------------

# 7. Create Microsoft Clarity projects

Official entry point: https://clarity.microsoft.com/ Setup
documentation:
https://learn.microsoft.com/en-us/clarity/setup-and-installation/clarity-setup

## 7.1 Create projects

For each product:

1.  Sign in to Microsoft Clarity.
2.  Create a new project.
3.  Enter the website name.
4.  Enter the canonical production URL.
5.  Select the appropriate website category.
6.  Add team members who need access.
7.  Record the Clarity project ID.
8.  Create a separate staging project if staging recordings are
    required.
9.  Review Clarity settings and privacy controls.

Important: Microsoft's documentation says Clarity should not be used on
websites/apps targeting users under 18 globally. Check the actual
audience and intended use of each product before enabling it.

## 7.2 Install Clarity

Choose exactly one method:

**Option A --- GTM:** Add the Clarity tag to the matching GTM container.
This is operationally convenient because the tag can be governed with
the same consent and release process.

**Option B --- npm/React:** Use the official Clarity package and
initialise it once in the frontend. This gives code-level control but
creates another SDK integration to maintain.

For this architecture, prefer Option A if the current Clarity tag
template and consent behaviour meet requirements. Otherwise use the
official npm approach. Never do both.

## 7.3 Privacy and masking

Clarity masks sensitive content by default, but do not rely on defaults
alone.

-   Review the current masking behaviour.
-   Add explicit masking to sensitive containers and elements.
-   Exclude private account areas where appropriate.
-   Mask profile-editing screens.
-   Mask messaging interfaces and message content.
-   Mask wine review/comment text if it may contain personal
    information.
-   Check forms, search boxes and any free-text fields.
-   Review actual recordings using test accounts before production
    rollout.
-   Respect the user's consent and opt-out choices.

Clarity custom events can mark meaningful interactions, but do not use
them to transmit sensitive values.

Example conceptual custom event:

``` js
window.clarity?.("event", "group_created");
```

Call it only after the action succeeds, and only if the consent policy
permits Clarity tracking.

Official references: - Install Clarity:
https://learn.microsoft.com/en-us/clarity/setup-and-installation/clarity-setup -
Clarity API and masking:
https://learn.microsoft.com/en-us/clarity/setup-and-installation/clarity-api

------------------------------------------------------------------------

# 8. Define one event taxonomy for both applications

Use a central event catalogue. Keep event names stable, lowercase and
`snake_case`.

Every event should have: - A precise business meaning. - A single point
in the application where it is emitted. - A definition of when it is
considered successful. - Approved parameters. - Destination rules. - A
test.

## 8.1 Shared events

  --------------------------------------------------------------------------
  Event                      Trigger                 Notes
  -------------------------- ----------------------- -----------------------
  `sign_up`                  Account successfully    GA4 recommended event
                             created                 where applicable

  `login`                    Login succeeds          Never emit on failed
                                                     login

  `logout`                   Logout succeeds         Avoid unnecessary user
                                                     data

  `profile_completed`        Required profile        Define criteria
                             completion criteria met 

  `subscription_viewed`      Subscription/pricing    Not a purchase
                             page viewed             

  `subscription_started`     Subscription becomes    Define whether trial or
                             active                  paid

  `subscription_cancelled`   Cancellation is         Avoid reason text
                             confirmed               

  `contact_submitted`        Contact form            Do not send form
                             successfully accepted   contents

  `search_performed`         Search completes        Do not send raw query
                                                     if it can contain
                                                     personal data
  --------------------------------------------------------------------------

## 8.2 BeachVolleyballHub events

  -----------------------------------------------------------------------
  Event                               Trigger
  ----------------------------------- -----------------------------------
  `organisation_created`              Organisation creation succeeds

  `organisation_joined`               Membership is accepted/created

  `group_created`                     Group creation succeeds

  `group_joined`                      User successfully joins a group

  `group_left`                        User leaves a group

  `event_created`                     Event creation succeeds

  `event_registered`                  Registration succeeds

  `availability_submitted`            Playing availability is saved

  `message_sent`                      Message is successfully sent; never
                                      send message content

  `friend_request_sent`               Request is successfully created

  `friend_request_accepted`           Request is accepted

  `follow_started`                    Follow relationship is created
  -----------------------------------------------------------------------

## 8.3 Wine Words events

  Event                     Trigger
  ------------------------- ------------------------------------------
  `wine_viewed`             Wine detail page viewed
  `wine_review_started`     Review creation begins
  `wine_review_published`   Review is successfully published
  `article_viewed`          Article detail page viewed
  `comment_created`         Comment successfully created
  `newsletter_subscribed`   Subscription is confirmed, if applicable
  `subscription_started`    Subscription is activated

## 8.4 Event parameter rules

Example approved event payload:

``` js
{
  event: "group_created",
  event_id: "unique-event-id",
  event_source: "web",
  app_environment: "production",
  feature_area: "groups",
  group_type: "social"
}
```

Do not include: - `email` - `full_name` - `message_body` -
`review_body` - `comment_body` - `password` - `auth_token` - `latitude`
/ `longitude` - `home_address` - Any unrestricted form input

Use an allowlist for parameters. Do not forward arbitrary API response
objects to analytics.

## 8.5 Event destination matrix

Decide explicitly which events go to each platform.

  ----------------------------------------------------------------------------------
  Event class               GA4        PostHog             Meta Pixel        Clarity
  -------------- -------------- -------------- ---------------------- --------------
  Page view                 Yes            Yes  PageView if consented   Session/page

  Sign up                   Yes            Yes   CompleteRegistration    Optional UX
                                                         if consented          event

  Login          Yes, if useful            Yes             Usually no     Usually no

  Feature use          Selected            Yes             Usually no       Optional

  Message sent       Usually no      Aggregate                     No     No content
                                 event only if                        
                                        useful                        

  Subscription    Yes, accurate            Yes            Purchase if             No
  purchase                value                    eligible/consented 

  Form error           Selected        Yes, no                     No   UX recording
                                 entered value                               if safe
  ----------------------------------------------------------------------------------

This matrix is a starting point. Confirm the final event list and
consent policy before implementation.

------------------------------------------------------------------------

# 9. Consent, privacy and Australian considerations

This section is a release blocker, not an optional polish item.

Australian privacy obligations depend on the organisation, information
collected, purpose, user population and applicable law. The OAIC's
tracking-pixel guidance explains that organisations should perform due
diligence and minimise personal information collected by third-party
pixels.

Reference:
https://www.oaic.gov.au/privacy/privacy-guidance-for-organisations-and-government-agencies/organisations/tracking-pixels-and-privacy-obligations

## 9.1 Consent categories

A consent design may include:

  -----------------------------------------------------------------------
  Category                Example                 Typical destinations
  ----------------------- ----------------------- -----------------------
  Necessary               Authentication,         Essential application
                          security and essential  services
                          operation               

  Analytics               Usage measurement       GA4, PostHog, subject
                                                  to policy

  Marketing               Advertising and         Meta Pixel and relevant
                          conversion measurement  advertising tags

  Experience recording    Session replay and      Clarity and PostHog
                          heatmaps                replay
  -----------------------------------------------------------------------

Do not assume that one consent category automatically authorises every
vendor. Confirm purposes, vendor settings and legal requirements.

## 9.2 Consent implementation

1.  Review the privacy policy and cookie/tracking disclosures.
2.  Decide which regions require a consent banner or opt-in.
3.  Choose and configure a consent-management approach. A CMP may be
    appropriate; assess vendors, costs, regional behaviour and
    integration support before selecting one.
4.  Ensure non-essential tags do not fire before the required consent.
5.  Provide clear accept, reject and preference controls where required.
6.  Allow users to change or withdraw choices.
7.  Persist consent choices safely and version the consent notice.
8.  Propagate consent changes to GTM/Google Consent Mode, Meta, PostHog
    and Clarity.
9.  Test first visit, rejected consent, accepted consent, changed
    consent and withdrawn consent.
10. Ensure the backend does not send server-side marketing events that
    bypass the same policy.

Google Consent Mode documentation:
https://developers.google.com/tag-platform/security/guides/consent

## 9.3 Google Consent Mode

If Google tags are deployed, configure default consent states before
Google tags run, then update them when the user makes a choice. Do not
improvise the consent defaults. Choose the correct region-specific
behaviour with legal/privacy advice.

Google's documentation distinguishes consent states such as: -
`analytics_storage` - `ad_storage` - `ad_user_data` -
`ad_personalization`

Ensure consent updates occur before subsequent navigation/events where
possible.

## 9.4 Data minimisation and user rights

-   Keep analytics payloads minimal.
-   Never track authentication secrets.
-   Define retention periods.
-   Restrict dashboard access.
-   Review provider data processing terms and international data
    transfers.
-   Document how a user can exercise applicable privacy rights.
-   Understand how deletion requests are handled in each provider.
-   Keep application audit records separate from third-party analytics.

------------------------------------------------------------------------

# 10. React/Vite implementation design

The coding agent must inspect the existing codebase before choosing file
names or changing architecture.

## 10.1 Suggested module structure

Use the existing conventions if they already provide a suitable
structure. One possible structure:

``` text
src/
  analytics/
    index.ts
    config.ts
    eventCatalog.ts
    track.ts
    destinations/
      dataLayer.ts
      posthog.ts
    consent/
      consentTypes.ts
      consentManager.ts
      consentSync.ts
```

The exact structure is a proposal, not a mandate.

## 10.2 Responsibilities

-   `config`: read environment IDs and enable/disable flags.
-   `eventCatalog`: define event names, allowed parameters and
    destination policy.
-   `track`: validate and dispatch events.
-   `dataLayer`: push safe events to GTM.
-   `posthog`: initialise PostHog, identify/reset users and capture
    approved events.
-   `consent`: maintain consent state and update destination behaviour.

Do not create a generic tracking function that accepts arbitrary objects
without validation.

## 10.3 SPA route tracking

React/Vite is a single-page application. A route change may not reload
the HTML document.

Implement page-view tracking using the existing router's location-change
mechanism: 1. Inspect the router and current route architecture. 2.
Track the initial route after application initialisation. 3. Track each
meaningful route change exactly once. 4. Avoid sending the same page
view from both GTM History Change and custom React code. 5. Decide
whether GTM or the central analytics module owns page views; document
the choice. 6. Avoid tracking transient UI state changes as page views.
7. Strip query parameters that may contain tokens or personal data
before sending page location.

## 10.4 Authentication identity

When login succeeds: 1. Obtain the stable internal account identifier
already used by the application. 2. Identify the PostHog user with that
stable ID only after consent/policy permits. 3. Do not send email or
display name by default. 4. Ensure the same browser identity is not
incorrectly shared between accounts. 5. Reset analytics identity on
logout. 6. Test account switching and multiple users on one device.

## 10.5 Backend events

Most browser interactions should be tracked in the frontend after the
API confirms success.

For events that must be recorded reliably, consider a Rails-side
event/outbox design in a later phase. This requires: - A clear event
schema. - Idempotency/event IDs. - Server-side secrets stored
securely. - Consent checks. - Retry handling. - No duplicate
browser/server conversions. - No sensitive payloads.

Do not add server-side event forwarding just to make analytics appear
more complete. It increases complexity and privacy obligations.

------------------------------------------------------------------------

# 11. Environment configuration and deployment

## 11.1 Suggested Vite variables

Use different values for each product and environment:

``` env
VITE_GTM_ID=GTM-XXXXXXX
VITE_POSTHOG_PROJECT_TOKEN=public-project-key
VITE_POSTHOG_HOST=https://us.i.posthog.com
VITE_ANALYTICS_ENVIRONMENT=development
VITE_ANALYTICS_ENABLED=false
```

GA4, Meta and Clarity IDs may be configured in GTM rather than in the
React application. If so, do not duplicate them in frontend variables.

Never commit `.env` files containing environment-specific configuration
unless the file is a safe example with placeholders.

## 11.2 Cloudflare Pages

For each frontend: 1. Open the correct Cloudflare Pages project. 2. Open
environment variables/settings. 3. Configure preview and production
variables separately. 4. Use staging IDs for preview deployments if
preview tracking is enabled. 5. Use production IDs only for production.
6. Redeploy after changing build-time Vite variables. 7. Verify the
generated deployment uses the intended IDs. 8. Check Content Security
Policy headers if SDKs or tags are blocked. 9. Avoid allowing broad
script/connect domains without reviewing the security impact.

PostHog's SDK may require additional Content Security Policy allowances
for scripts, network connections and session replay workers. Follow its
current documentation and allow only what the chosen integration
requires.

## 11.3 Deployment checklist

-   [ ] Correct IDs for the product.
-   [ ] Correct environment.
-   [ ] GTM installed once.
-   [ ] No hard-coded duplicate GA4 tag.
-   [ ] No duplicate Meta Pixel.
-   [ ] No duplicate Clarity installation.
-   [ ] PostHog initialised once.
-   [ ] Consent defaults applied before tags.
-   [ ] Production build succeeds.
-   [ ] CSP permits approved integrations.
-   [ ] Preview tests pass.
-   [ ] Production smoke test passes.

------------------------------------------------------------------------

# 12. Testing and acceptance criteria

Run the following tests for both products, in staging first.

## 12.1 Installation tests

-   [ ] GTM container loads once.
-   [ ] Correct GTM container ID is used.
-   [ ] GA4 receives a test page view.
-   [ ] PostHog receives a test page view/event.
-   [ ] Clarity project receives a test session, if enabled.
-   [ ] Meta receives a test PageView only when permitted.
-   [ ] No provider receives duplicate page views.
-   [ ] No provider is initialised twice during React Strict Mode
    development behaviour.

## 12.2 Event tests

For every event in the event catalogue: - \[ \] Trigger the user
action. - \[ \] Confirm the backend action succeeds. - \[ \] Confirm
exactly one event is emitted. - \[ \] Confirm event name and
parameters. - \[ \] Confirm the event goes only to approved
destinations. - \[ \] Confirm failed actions do not emit success
events. - \[ \] Confirm no personal/sensitive information is present.

## 12.3 Consent tests

Test at least these cases: 1. First visit, no choice made. 2. Reject
optional analytics/marketing. 3. Accept analytics only. 4. Accept
marketing where offered and permitted. 5. Change preferences. 6.
Withdraw consent. 7. Reload the page. 8. Navigate between SPA routes. 9.
Log in and log out. 10. Open the application in a new browser session.

Expected behaviour must match the approved consent policy. A rejected
category must not continue sending events or recording sessions in a way
that violates that policy.

## 12.4 User identity tests

-   [ ] Anonymous visitor remains anonymous.
-   [ ] Login identifies the correct stable account ID in PostHog.
-   [ ] Logout resets identity.
-   [ ] Account switching does not merge users.
-   [ ] No email or personal profile fields are sent accidentally.
-   [ ] Two different accounts on one browser are kept separate.

## 12.5 SPA navigation tests

-   [ ] Initial route sends one page view.
-   [ ] Each route transition sends one page view.
-   [ ] Browser back/forward works.
-   [ ] Query parameters do not leak tokens.
-   [ ] A component re-render does not create another event.
-   [ ] A page refresh behaves consistently.

## 12.6 Recording and masking tests

-   [ ] Clarity masks sensitive fields.
-   [ ] PostHog replay masks sensitive fields.
-   [ ] Message content is not visible.
-   [ ] Review/comment text is not visible if considered sensitive.
-   [ ] Profile-editing values are masked.
-   [ ] No authentication or billing secrets appear in recordings.

## 12.7 Acceptance criteria

Do not consider the integration complete until: - Each product has its
own production destinations. - Staging and production are separated or
reliably filtered. - The event catalogue is documented. - Consent
behaviour has been tested. - No duplicate tags/events remain. -
Sensitive data checks pass. - GTM versions and deployment changes are
documented. - A maintenance owner is assigned.

------------------------------------------------------------------------

# 13. Maintenance and monitoring

## After every release

-   Check that GTM loads.
-   Check GA4 Realtime.
-   Check PostHog Live Events.
-   Check Clarity for incoming sessions, if enabled.
-   Check Meta Test Events/Diagnostics when advertising tags are active.
-   Confirm no duplicate route events.
-   Review browser console and network errors.
-   Confirm consent controls still work.

## Weekly during initial rollout

-   Review event volume and unexpected spikes.
-   Review missing or malformed events.
-   Check registration and activation funnels.
-   Review a small sample of session recordings only where permitted.
-   Check that staging traffic is not polluting production.
-   Check provider warnings and diagnostics.

## Monthly

-   Review analytics dashboards and business KPIs.
-   Review team member access.
-   Review GTM changes and published versions.
-   Review consent and privacy settings.
-   Review event catalogue against actual product features.
-   Check provider pricing/usage limits.
-   Review retention and data minimisation.
-   Remove obsolete tags and unused events.

## Quarterly

-   Audit every tag and destination.
-   Review account owners and MFA.
-   Review data processing terms and region settings.
-   Review session replay masking.
-   Review whether Meta Pixel is still needed.
-   Review CSP permissions.
-   Test privacy/consent withdrawal flows.
-   Review analytics event definitions after product changes.

## Troubleshooting

  -----------------------------------------------------------------------
  Symptom                             Likely checks
  ----------------------------------- -----------------------------------
  No GA4 events                       Measurement ID, GTM publish status,
                                      consent, blockers, CSP, DebugView

  Double page views                   Direct GA4 snippet plus GTM,
                                      Enhanced Measurement, SPA route
                                      trigger duplication

  No Meta events                      Marketing consent, Pixel ID, GTM
                                      trigger, Events Manager Test
                                      Events, blockers

  No PostHog events                   Project key/host, initialisation,
                                      CSP, network errors, consent

  No Clarity recordings               Project ID, GTM tag status,
                                      consent, CSP, audience eligibility

  Staging pollutes production         Environment IDs, host/domain
                                      filters, GTM container selection

  Users merged incorrectly            PostHog identify/reset logic and
                                      distinct ID selection

  Sensitive content in replay         Masking rules, excluded routes,
                                      replay disabled until corrected

  Events fire on failed action        Move event dispatch to successful
                                      API response path

  Events fire twice                   React effects, Strict Mode,
                                      duplicate handlers, retries, route
                                      tracking
  -----------------------------------------------------------------------

------------------------------------------------------------------------

# 14. AI implementation prompts

Use these prompts with Codex, Cline or another coding agent. Run them
one at a time. Give the agent access to the relevant repository and
require it to inspect before editing.

Do not paste account passwords, private API keys or recovery codes into
an AI prompt. Supply only the public IDs through local environment
configuration.

## Prompt 1 --- Audit the frontend before implementation

``` text
You are working on the [WINE WORDS / BEACHVOLLEYBALLHUB] React + Vite frontend.

Repository: [REPOSITORY URL]

Task: Perform a read-only audit for implementing GA4, Google Tag Manager,
Meta Pixel, PostHog and Microsoft Clarity.

Inspect:
- Vite entry point and index.html
- React root and StrictMode configuration
- Router and SPA navigation
- Authentication/login/logout flow
- Account identity and stable internal account ID
- Existing analytics, tracking scripts and dataLayer usage
- Consent/cookie components and privacy policy
- Cloudflare Pages environment configuration
- Content Security Policy configuration
- Forms and screens containing sensitive user information

Identify:
1. Existing tracking integrations and duplicates.
2. Best integration points.
3. How route changes are detected.
4. How successful login/logout is detected.
5. Which screens must be excluded from or masked in session replay.
6. Which environment variables are needed.
7. Any risks to performance, privacy or security.

Do not modify files.

Return:
- Repository findings with exact file paths.
- Proposed architecture.
- Proposed file changes.
- Risks and unresolved questions.
- A staged implementation plan.

Do not assume file paths or existing architecture. Verify them.
```

## Prompt 2 --- Create the event taxonomy

``` text
Using the repository findings, design the analytics event taxonomy for
[WINE WORDS / BEACHVOLLEYBALLHUB].

Requirements:
- Use stable lowercase snake_case event names.
- Define exact success conditions.
- Reuse GA4 recommended events where semantics match.
- Define custom events for product-specific actions.
- Define allowed parameters using an explicit allowlist.
- Define which destinations receive each event:
  GA4, PostHog, Meta Pixel and Clarity.
- Do not send passwords, email addresses, names, message contents,
  review/comment contents, tokens, precise locations or arbitrary form values.
- Do not emit success events when an API operation fails.
- Do not use analytics as an audit log.

Include:
- Event name
- Description
- Trigger
- Approved parameters
- Destination policy
- Consent category
- Test scenario

Create or propose an event catalogue that developers can maintain.
Do not implement integrations yet.
```

## Prompt 3 --- Implement the central analytics layer

``` text
Implement a maintainable analytics layer in this React/Vite repository.

Before editing, inspect the existing architecture and follow its conventions.

Requirements:
1. Create a central tracking API and event catalogue.
2. Validate event names and parameters against an allowlist.
3. Support GTM dataLayer events.
4. Support the official PostHog React/JS SDK.
5. Keep vendor integrations isolated behind adapters.
6. Read public IDs/hosts from environment variables.
7. Support development, staging and production configuration.
8. Never expose private credentials.
9. Do not initialise a provider more than once.
10. Handle provider absence or blocked network requests gracefully.
11. Do not break application behaviour if analytics fails.
12. Add unit tests for event validation and dispatch.
13. Document how developers add a new event.

Do not install duplicate GA4, Meta Pixel or Clarity snippets.
Do not implement consent assumptions; integrate with the approved consent
interface or report what is missing.
```

## Prompt 4 --- Implement SPA page-view tracking

``` text
Implement page-view tracking for this React single-page application.

Inspect the actual router first.

Requirements:
- Track initial route once.
- Track meaningful route changes once.
- Support browser back/forward.
- Do not track component re-renders as page views.
- Avoid duplicate page views between GTM, GA4 Enhanced Measurement and
  custom React tracking.
- Choose one owner for page-view dispatch and document it.
- Strip sensitive query parameters and tokens from page URLs.
- Respect consent.
- Add tests for initial load, route transition, back/forward and refresh.

Do not assume React Router or any specific router until verified.
```

## Prompt 5 --- Integrate PostHog

``` text
Integrate PostHog into this React/Vite frontend using the current official
PostHog React documentation.

Documentation:
https://posthog.com/docs/libraries/react

Requirements:
- Use the official supported SDK and current compatible package versions.
- Initialise once at the application root.
- Read the public project key and host from environment variables.
- Use the correct project and region for this environment.
- Identify only after successful authentication and only when permitted
  by the consent policy.
- Use the stable internal account ID, not email or display name.
- Reset identity on logout and handle account switching.
- Capture only approved events from the central analytics API.
- Configure autocapture and session replay conservatively.
- Mask/exclude private account, profile, message, review and form content.
- Respect analytics/replay consent and opt-out.
- Check CSP requirements.
- Add tests and setup documentation.

Do not add a PostHog personal API key to frontend code.
Do not send sensitive data.
Report any configuration that must be completed manually in PostHog.
```

## Prompt 6 --- Integrate GTM and GA4

``` text
Implement Google Tag Manager and Google Analytics 4 for this React/Vite app.

Official documentation:
https://support.google.com/tagmanager/answer/14842164
https://support.google.com/analytics/answer/14183469
https://support.google.com/tagmanager/answer/9442095

Requirements:
- Install the correct GTM container once in the Vite HTML entry point.
- Use the environment-specific GTM ID.
- Do not hard-code a second GA4 gtag snippet.
- Configure the documented dataLayer event contract.
- Configure SPA page views without duplication.
- Ensure consent defaults are established before tags execute.
- Do not send sensitive parameters.
- Support staging and production IDs.
- Add tests or a manual verification checklist.
- Check CSP and deployment configuration.
- Document the GTM tags/triggers/variables that must be configured
  manually in the GTM web interface.

Do not invent IDs or publish GTM changes. The owner will create and
publish the container configuration.
```

## Prompt 7 --- Integrate Meta Pixel

``` text
Prepare Meta Pixel integration using the approved GTM-based architecture.

Official documentation:
https://developers.facebook.com/docs/meta-pixel/

Requirements:
- Do not add a second hard-coded Pixel if GTM is responsible for it.
- Define the safe dataLayer event contract for Meta.
- Map only semantically correct events to Meta standard events.
- Gate all marketing tags on the approved marketing consent.
- Do not transmit PII or sensitive application data.
- Do not report a purchase until a real purchase is confirmed.
- Avoid duplicate events.
- Document how to configure the Pixel ID and tags in GTM.
- Document testing with Events Manager Test Events and Meta Pixel Helper.
- Treat Conversions API as a separate future task.

Do not add a Meta access token to frontend code.
Do not enable advanced matching without an explicit privacy review.
```

## Prompt 8 --- Integrate Microsoft Clarity

``` text
Prepare Microsoft Clarity integration for this React/Vite application.

Official documentation:
https://learn.microsoft.com/en-us/clarity/setup-and-installation/clarity-setup
https://learn.microsoft.com/en-us/clarity/setup-and-installation/clarity-api

Use GTM as the installation method unless the repository or current
Clarity integration makes that unsuitable. Never install Clarity twice.

Requirements:
- Respect the approved consent policy.
- Mask sensitive forms and account/profile areas.
- Exclude or mask message content, review/comment content and private data.
- Do not send form values as custom events.
- Add only safe custom event markers where useful.
- Check whether the product/audience is eligible for Clarity use.
- Document the project ID and GTM configuration steps.
- Test actual recordings before production rollout.

Do not assume default masking is sufficient. Report all areas requiring
manual verification.
```

## Prompt 9 --- Implement consent management

``` text
Audit and implement the consent integration for analytics and marketing.

Use the approved privacy requirements and consent-management product.
Do not invent legal requirements or assume that all vendors share one
consent category.

Requirements:
- Provide clear consent categories and user controls.
- Ensure required defaults are set before non-essential tags execute.
- Synchronise consent changes with Google Consent Mode where applicable.
- Gate Meta Pixel on the approved marketing category.
- Gate PostHog analytics and replay according to the approved policy.
- Gate Clarity according to the approved policy.
- Support changing and withdrawing consent.
- Persist consent safely and version the notice.
- Ensure a rejected category does not continue tracking.
- Test first visit, accept, reject, change, withdraw and reload.
- Document manual provider settings and unresolved legal questions.

Do not claim the implementation is legally compliant. Identify items
requiring review by the business/privacy adviser.
```

## Prompt 10 --- Test and audit the full implementation

``` text
Perform a comprehensive analytics integration audit for this application.

Test:
- GTM installation and duplicate detection.
- GA4 Realtime and DebugView.
- PostHog events and identity.
- Meta Pixel Test Events, if enabled.
- Clarity recordings and masking, if enabled.
- Initial and SPA route page views.
- Consent denied/granted/withdrawn states.
- Login/logout/account switching.
- Failed versus successful API actions.
- Staging versus production separation.
- CSP and blocked requests.
- Sensitive data leakage.
- Duplicate events.

Inspect code, browser console, network requests and provider dashboards
where access is available.

Do not claim provider-side verification if you cannot access the provider
dashboard.

Produce:
1. Pass/fail checklist.
2. Exact defects and file paths.
3. Duplicate event/tag findings.
4. Privacy and masking findings.
5. Manual dashboard steps still required.
6. Recommended fixes, ordered by severity.

Do not silently change provider settings or publish GTM.
```

## Prompt 11 --- Apply the implementation to the second product

``` text
We have an analytics architecture implemented in the other product:
[REFERENCE PROJECT].

Now audit and adapt the same architecture for [TARGET PRODUCT].

Repositories are separate. Do not copy code blindly.

Compare:
- Authentication and identity model
- Router and SPA navigation
- Event catalogue and business semantics
- Consent implementation
- Sensitive screens and data
- Environment configuration
- GTM/GA4/Meta/Clarity destinations
- PostHog identity and project configuration

Reuse architectural principles, not product-specific event names or
assumptions.

Keep analytics destinations separate between the two products.
Do not mix users, properties, pixels or production projects.

Return a mapping of reused concepts, differences and required changes
before implementing.
```

## Prompt 12 --- Ongoing maintenance review

``` text
Perform a monthly analytics maintenance review.

Inspect the analytics implementation and available provider dashboards.

Check:
- Broken or missing events.
- Duplicate events.
- Unexpected volume changes.
- Staging traffic in production.
- Deprecated tags and unused events.
- Consent behaviour.
- Session replay masking.
- Team access and permissions.
- SDK/package updates and security advisories.
- CSP changes.
- Provider usage limits and billing.
- Event catalogue drift.

Do not modify production tags or provider settings without approval.

Produce a concise report with:
- Health status by provider.
- Issues ranked by severity.
- Recommended actions.
- Exact files/settings involved.
- Tests needed after changes.
```

------------------------------------------------------------------------

# 15. Recommended implementation order

Do not ask an agent to implement all five tools in one large change. Use
staged pull requests/commits.

  -----------------------------------------------------------------------
  Phase                   Work                    Exit condition
  ----------------------- ----------------------- -----------------------
  0                       Account ownership, IDs  Accounts and
                          and privacy decisions   destinations ready

  1                       Read-only repository    Architecture and risks
                          audit                   documented

  2                       Event taxonomy          Events and destination
                                                  matrix approved

  3                       Consent design          Consent rules and CMP
                                                  decision approved

  4                       Central event layer     Unit tests pass

  5                       GTM + GA4               Preview and DebugView
                                                  verified

  6                       PostHog                 Identity, events and
                                                  dashboards verified

  7                       Clarity                 Recordings and masking
                                                  verified

  8                       Meta Pixel              Marketing consent and
                                                  Test Events verified

  9                       Production rollout      Smoke tests pass

  10                      Maintenance             Owner and recurring
                                                  review established
  -----------------------------------------------------------------------

Recommended order for the two products: 1. Complete the read-only audit
of both frontends. 2. Agree on shared event naming and consent
principles. 3. Implement and test Wine Words in staging. 4. Implement
and test BeachVolleyballHub in staging. 5. Review differences and
correct the shared design. 6. Deploy each product independently. 7.
Enable Meta Pixel only when its advertising use is ready.

------------------------------------------------------------------------

# 16. Final operational checklist

## Accounts

-   [ ] Business-controlled owner for all providers.
-   [ ] MFA enabled.
-   [ ] Backup administrator.
-   [ ] Correct access roles.
-   [ ] IDs recorded securely.

## Product separation

-   [ ] Separate Wine Words destinations.
-   [ ] Separate BeachVolleyballHub destinations.
-   [ ] Separate staging/production configuration.
-   [ ] No cross-product user identity leakage.

## Implementation

-   [ ] GTM installed once.
-   [ ] GA4 connected through GTM.
-   [ ] Meta Pixel connected through GTM only if needed.
-   [ ] PostHog SDK installed once.
-   [ ] Clarity installed by exactly one method.
-   [ ] Central event API and event catalogue.
-   [ ] SPA route tracking verified.
-   [ ] Identity and logout behaviour verified.

## Privacy

-   [ ] Consent policy reviewed.
-   [ ] Consent defaults configured.
-   [ ] Consent withdrawal tested.
-   [ ] Sensitive event parameters blocked.
-   [ ] Session replay masking verified.
-   [ ] Privacy policy updated.
-   [ ] Retention and access reviewed.

## Release and maintenance

-   [ ] Staging tests pass.
-   [ ] Production smoke tests pass.
-   [ ] GTM version documented.
-   [ ] Rollback process documented.
-   [ ] Monthly maintenance owner assigned.

------------------------------------------------------------------------

# 17. Official documentation index

-   Google Tag Manager account/container:
    https://support.google.com/tagmanager/answer/14842164
-   GTM installation:
    https://support.google.com/tagmanager/answer/14847097
-   GTM preview/debug:
    https://support.google.com/tagmanager/answer/6107056
-   GTM publishing/version history:
    https://support.google.com/tagmanager/answer/6107163
-   GA4 setup: https://support.google.com/analytics/answer/14183469
-   GA4 via GTM: https://support.google.com/tagmanager/answer/9442095
-   GA4 cross-domain measurement:
    https://support.google.com/analytics/answer/10071811
-   Google Consent Mode:
    https://developers.google.com/tag-platform/security/guides/consent
-   Meta Pixel: https://developers.facebook.com/docs/meta-pixel/
-   PostHog React: https://posthog.com/docs/libraries/react
-   PostHog installation:
    https://posthog.com/docs/getting-started/install
-   Microsoft Clarity setup:
    https://learn.microsoft.com/en-us/clarity/setup-and-installation/clarity-setup
-   Microsoft Clarity API and masking:
    https://learn.microsoft.com/en-us/clarity/setup-and-installation/clarity-api
-   OAIC tracking pixels and privacy:
    https://www.oaic.gov.au/privacy/privacy-guidance-for-organisations-and-government-agencies/organisations/tracking-pixels-and-privacy-obligations
