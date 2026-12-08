# Wine Words — Comprehensive Testing Audit and Implementation Plan

**Purpose:** Audit, improve and expand automated testing across the Wine Words frontend and backend, including unit, integration, functional, end-to-end, security, accessibility and performance testing.

**Repositories**

- Frontend: `https://github.com/romalopes/wine_words_frontend`
- Backend: `https://github.com/romalopes/wine_words_api`

**Technology context**

- Backend: Ruby on Rails API.
- Frontend: React and Vite.
- Backend testing: RSpec is present in the project dependencies and existing test structure.
- Frontend testing: Vitest, React Testing Library and Playwright are present in the project configuration or test structure.
- Browser testing: Playwright.
- Performance testing: Grafana k6.

> **Important implementation principle**
>
> This document is a suggested plan, not a rigid specification. The AI implementation agent must inspect both repositories before making changes. It should identify existing functionality, tests, duplicated infrastructure, inconsistencies and opportunities to simplify the proposal.
>
> Reuse and improve existing solutions wherever possible. Do not introduce a second testing framework or duplicate test infrastructure without a clear technical reason.

---

# 1. Objectives

The objective is to establish a reliable testing strategy that answers these questions:

1. Does the backend behave correctly?
2. Does the frontend behave correctly?
3. Do the frontend and backend work correctly together?
4. Do the main user workflows work from beginning to end?
5. Are permissions and access restrictions correctly enforced?
6. Does the application behave correctly when users submit invalid or unexpected data?
7. Does the application remain stable under normal and high traffic?
8. Can regressions be detected automatically before deployment?

The final result should provide confidence in both individual components and the complete application.

## 1.1 Testing categories

The implementation should cover the following categories.

| Category                | What it verifies                                                        |
| ----------------------- | ----------------------------------------------------------------------- |
| Unit tests              | Individual methods, functions, models and services                      |
| Integration tests       | Multiple backend components working together                            |
| API/request tests       | HTTP endpoints, authentication, authorization, validation and responses |
| Component tests         | React components and their interactions                                 |
| Functional tests        | Features behaving correctly from a user's perspective                   |
| End-to-end tests        | Complete workflows through the browser and backend                      |
| Security tests          | Authentication, permissions, data exposure and common vulnerabilities   |
| Accessibility tests     | Keyboard navigation, semantics and accessibility                        |
| Visual regression tests | Unexpected changes to the interface                                     |
| Performance tests       | Response times, throughput and resource behaviour                       |
| Stress tests            | Behaviour beyond expected traffic levels                                |

Do not treat these categories as interchangeable. For example, a successful API request test does not prove that the complete browser workflow works.

# 2. Phase 0 — Complete repository audit

**Do not modify application code during this phase.**

The first task is to understand the current testing infrastructure and identify what is already covered.

## 2.1 Backend audit

Inspect the Wine Words API repository.

Identify:

- Rails and Ruby versions.
- Testing frameworks and dependencies.
- RSpec configuration.
- Any Minitest configuration or existing Minitest tests.
- Existing model specs.
- Existing service specs.
- Existing request specs.
- Controller and routing structure.
- Authentication and authorization implementation.
- Background jobs.
- Mailers and email delivery.
- Database configuration and test database preparation.
- Factories, fixtures and test helpers.
- Coverage tools such as SimpleCov.
- CI workflows and which test commands they actually execute.

Produce a complete inventory of existing tests.

For each test, record:

- File path.
- Test type.
- Feature or class covered.
- Important scenarios covered.
- Missing scenarios.
- Whether it is executed in CI.

## 2.2 Frontend audit

Inspect the Wine Words frontend repository.

Identify:

- Vitest configuration.
- React Testing Library configuration.
- Playwright configuration.
- Existing component tests.
- Existing hook and utility tests.
- Existing accessibility tests.
- Existing visual regression tests.
- Existing browser smoke tests.
- API mocking strategy, including MSW if present.
- Test setup and reusable helpers.
- Coverage configuration.
- CI workflows and executed commands.

Produce a complete inventory of existing tests.

## 2.3 Functional coverage matrix

Create a matrix that compares application functionality with existing automated tests.

At minimum, investigate these areas:

| Feature                | Backend unit | API integration | Frontend | E2E |
| ---------------------- | ------------ | --------------- | -------- | --- |
| Authentication         |              |                 |          |     |
| Registration           |              |                 |          |     |
| Login/logout           |              |                 |          |     |
| Password recovery      |              |                 |          |     |
| User roles             |              |                 |          |     |
| Subscriptions          |              |                 |          |     |
| Wine records           |              |                 |          |     |
| Wine reviews           |              |                 |          |     |
| Articles               |              |                 |          |     |
| Comments               |              |                 |          |     |
| Wine packages          |              |                 |          |     |
| Producer relationships |              |                 |          |     |
| Staff workflows        |              |                 |          |     |
| Email notifications    |              |                 |          |     |
| Search and filtering   |              |                 |          |     |
| User profile/account   |              |                 |          |     |

Add any other functionality discovered in the repositories.

Use the following status values:

- **Covered:** Meaningful automated tests exist.
- **Partial:** Some scenarios are covered, but important cases are missing.
- **Missing:** No meaningful automated tests found.
- **Not applicable:** The feature does not exist.

Do not mark a feature as covered merely because a test file exists. Inspect the assertions and scenarios.

## 2.4 Deliverables

Create:

`docs/testing/TESTING_AUDIT.md`

The audit should include:

1. Current testing architecture.
2. Inventory of existing test files.
3. Test commands currently available.
4. CI execution status.
5. Functional coverage matrix.
6. Missing tests and risks.
7. Duplicated or obsolete test infrastructure.
8. Recommended implementation priorities.

## AI prompt — Phase 0

```text
Perform a complete testing audit of both Wine Words repositories:

Frontend:
https://github.com/romalopes/wine_words_frontend

Backend:
https://github.com/romalopes/wine_words_api

Do not modify application code or tests yet.

Inspect the complete repositories, including:
- Testing dependencies and configuration
- Existing test files
- CI workflows
- Backend models, services, requests and routes
- Frontend pages, components and hooks
- Authentication and authorization
- Main business workflows
- Background jobs and email delivery
- Existing E2E tests

Create a detailed inventory of the current tests.

For each test, identify what it actually verifies. Do not assume that
a test file provides meaningful coverage simply because it exists.

Create a functional coverage matrix covering all important Wine Words
features and identify missing, partial and duplicated tests.

Verify which test commands are actually executed by CI. In particular,
check whether RSpec is explicitly executed if the backend uses RSpec.
Do not assume that a generic Rails test command runs RSpec.

Create:
docs/testing/TESTING_AUDIT.md

The audit must distinguish verified findings from assumptions.

Do not implement changes during this phase.

The proposed testing architecture must be adapted to the actual
repositories. Identify inconsistencies, duplication and opportunities
to reuse existing infrastructure.
```

# 3. Phase 1 — Establish the testing architecture

After the audit, agree on a consistent testing strategy.

## 3.1 Backend testing

Use the existing RSpec setup if it is correctly configured and appropriate.

Recommended test structure:

```text
spec/
  models/
  services/
  requests/
  jobs/
  mailers/
  policies/
  support/
  factories/
```

This is a suggested structure. Keep the existing structure if it is already clear and consistent.

If the project has meaningful Minitest tests, inspect whether they should remain. Do not migrate or duplicate tests automatically.

## 3.2 Frontend testing

Use the existing Vitest and React Testing Library setup.

Suggested responsibilities:

- Vitest: test runner.
- React Testing Library: component behaviour.
- MSW: API request mocking, if useful and not already replaced by a better approach.
- Playwright: browser-based end-to-end tests.
- axe-core: automated accessibility checks.

Do not use component tests to duplicate every Playwright scenario.

## 3.3 Test environments

Maintain clear separation between:

- Development.
- Automated test.
- Local performance test.
- Staging/performance test.
- Production.

Performance testing must never run against production unless a separate, explicitly approved, low-impact monitoring test is being used.

## 3.4 Coverage reporting

Use SimpleCov for Ruby coverage if it is not already configured.

Use Vitest's V8 coverage provider if that is already supported by the frontend setup.

Coverage reports should be generated separately for backend and frontend.

Coverage percentage is a diagnostic metric, not proof that a feature works.

## AI prompt — Phase 1

```text
Based on the completed testing audit, propose and implement a consistent
testing architecture for both Wine Words repositories.

Before changing anything:
1. Review the audit.
2. Confirm the existing frameworks and dependencies.
3. Identify duplicated or unnecessary infrastructure.
4. Explain any proposed architectural changes.

Backend:
- Prefer the existing RSpec setup where appropriate.
- Configure reliable test database preparation.
- Configure coverage reporting using SimpleCov if appropriate.
- Organize specs consistently.
- Ensure factories and shared helpers are reusable.

Frontend:
- Use the existing Vitest and React Testing Library setup.
- Review the Playwright setup.
- Review API mocking and test data strategies.
- Configure frontend coverage reporting if missing.

CI:
- Verify that the backend test command explicitly executes the
  framework actually used by the project.
- Verify that frontend tests execute in CI.
- Make test failures fail the workflow.
- Publish or retain useful test and coverage reports.

Do not introduce duplicate frameworks.
Do not remove working infrastructure without a reason.
Update documentation with the actual commands.

Run the relevant tests and report the results.
```

# 4. Phase 2 — Backend unit and model testing

The backend must have meaningful tests for business rules and individual components.

## 4.1 Model tests

Review all important Rails models.

Test:

- Valid and invalid records.
- Required attributes.
- Data formats and constraints.
- Associations.
- Uniqueness.
- Scopes.
- Callbacks.
- Enum behaviour.
- Business rules.
- Edge cases.

Pay particular attention to relationships between users, wines, reviews, articles, comments, producers and wine packages.

Do not test Rails behaviour unnecessarily. Focus on application-specific rules.

## 4.2 Service tests

Review all service objects.

Test:

- Successful execution.
- Invalid input.
- Missing records.
- Unexpected states.
- External service failures.
- Transaction rollback where applicable.
- Correct return values.
- Side effects.

Services that implement important business workflows should have particularly strong coverage.

## 4.3 Authentication and authorization

Test all user roles and permission boundaries.

Wine Words roles include:

- Guest.
- Reader.
- Reviewer.
- Editor.
- Admin.

Subscription levels include:

- FREE.
- Consumer.
- Trade.
- Distributor.
- Retail.

Check that role permissions and subscription entitlements are not confused with one another.

Examples:

- A guest cannot access authenticated functionality.
- A reader cannot perform reviewer-only actions.
- A reviewer cannot perform editor-only actions unless explicitly permitted.
- An editor cannot perform admin-only actions unless explicitly permitted.
- A user cannot access another user's restricted records.
- Subscription restrictions are correctly enforced.
- Changing a frontend role or request parameter cannot bypass backend authorization.

The backend must remain the authority for access decisions.

## 4.4 Background jobs and mailers

Test:

- Jobs enqueue correctly.
- Jobs execute correctly.
- Jobs handle missing records.
- Jobs handle failures.
- Jobs do not send duplicate notifications unexpectedly.
- Mailers use the correct recipient and content.
- Email delivery failures are handled appropriately.

Use test adapters and mocks. Do not send real emails during automated tests.

## 4.5 Database integrity

Test:

- Foreign key relationships.
- Required associations.
- Unique constraints.
- Deletion behaviour.
- Transaction handling.
- Data consistency after failed operations.

Where possible, enforce important data integrity rules in the database as well as in Rails validations.

## AI prompt — Phase 2

```text
Implement comprehensive backend unit and model tests for Wine Words.

Use the Phase 0 audit and Phase 1 architecture.

Inspect the actual models and services before writing tests.

Prioritize:
- User and authentication models
- Role and permission logic
- Subscription and entitlement logic
- Wine-related models
- Reviews
- Articles
- Comments
- Producers
- Wine packages
- Notifications
- Background jobs
- Email-related services

For each important model, test:
- Valid and invalid records
- Validations
- Associations
- Scopes
- Callbacks
- Business rules
- Edge cases

For services, test:
- Successful execution
- Invalid input
- Missing records
- Unexpected states
- Failure handling
- Side effects
- Transaction behaviour

Test authorization separately from UI visibility.
The backend must enforce all permissions.

Use factories or existing fixtures consistently.
Avoid brittle tests that depend on implementation details.

Do not duplicate existing meaningful tests.
Improve existing tests where appropriate.

Run the complete backend test suite after implementation.

Report:
- Tests added
- Tests improved
- Important business rules covered
- Remaining gaps
- Coverage results
- Any failures or technical debt
```

# 5. Phase 3 — Backend API integration and request testing

This phase verifies that the Rails API behaves correctly through HTTP requests.

Unit tests cannot replace request and integration tests.

## 5.1 API endpoint inventory

Inspect all API routes and group them by feature.

For each endpoint, test:

- HTTP method.
- Successful response.
- Correct status code.
- Response structure.
- Required parameters.
- Invalid parameters.
- Missing records.
- Authentication requirements.
- Authorization requirements.
- Data persistence.
- Data isolation.
- Error responses.

## 5.2 Authentication scenarios

Test:

- Guest access to public endpoints.
- Guest access to protected endpoints.
- Successful login.
- Failed login.
- Expired or invalid authentication.
- Logout behaviour.
- Password recovery.
- Access after account changes.
- Unauthorized requests.

## 5.3 Authorization scenarios

For each protected endpoint, test relevant user roles.

Do not test only the successful administrator path.

Include negative tests proving that unauthorized users cannot:

- Create restricted records.
- Edit another user's records.
- Delete records they do not own.
- Access private or restricted information.
- Change roles or subscriptions without permission.
- Perform staff operations.

Also test direct API requests. Hiding a button in React is not authorization.

## 5.4 Business workflow integration

Cover the complete backend workflows that involve multiple models or services.

Examples include:

**Wine reviews**

- Create a review.
- Validate required information.
- Retrieve the review.
- Update it when permitted.
- Delete it when permitted.
- Verify ownership and role restrictions.

**Articles**

- Create and edit articles.
- Publish and unpublish where supported.
- Verify editor permissions.
- Verify public visibility.

**Comments**

- Create comments.
- Validate content.
- Verify ownership.
- Verify moderation or staff restrictions where implemented.

**Wine packages**

- Submit a wine package.
- Validate producer relationships.
- Handle anonymous submissions if supported.
- Verify staff review and approval workflows.
- Verify invoice-related status changes.
- Verify shipping information handling.
- Verify notifications and email jobs.

Do not invent workflows that are not implemented. Confirm actual application behaviour first.

## 5.5 API regression cases

Include tests for bugs already fixed in the application.

Where practical, every significant production bug should receive a regression test.

## AI prompt — Phase 3

```text
Implement comprehensive Rails API request and integration tests.

First inspect the complete API route list and map endpoints to
controllers, services, models and business workflows.

For every important endpoint, test:
- Successful requests
- Invalid parameters
- Missing parameters
- Authentication
- Authorization
- Record ownership
- Missing records
- Correct HTTP status
- Response JSON structure
- Database persistence
- Error handling

Create a role-based test matrix for:
Guest, Reader, Reviewer, Editor and Admin.

Also test subscription restrictions where applicable:
FREE, Consumer, Trade, Distributor and Retail.

Prioritize complete workflows for:
- Authentication
- Wine records
- Reviews
- Articles
- Comments
- Wine packages
- Producer relationships
- Staff approval
- Invoice status and shipping information
- Notifications and email jobs

Include negative tests for unauthorized access.
Test direct API calls, not only frontend restrictions.

Use existing request specs and shared helpers where possible.
Do not create duplicate test infrastructure.

Do not assume that a workflow exists merely because it appears
in an old document. Verify the current application implementation.

Run the full backend test suite and document remaining gaps.
```

# 6. Phase 4 — Backend security testing

Security testing must be part of the regular testing strategy.

## 6.1 Authorization and data exposure

Test:

- Insecure direct object references (IDOR).
- Access to another user's records.
- Privilege escalation.
- Unauthorized role changes.
- Unauthorized subscription changes.
- Exposure of private information.
- Mass assignment vulnerabilities.
- Incorrect filtering of restricted records.

## 6.2 Input and request security

Review:

- SQL injection risks.
- Cross-site scripting risks.
- Unsafe HTML rendering.
- Parameter filtering.
- File upload validation.
- Unexpected content types.
- Request size limits.
- Rate limiting where appropriate.

Use safe, controlled test payloads. Do not conduct destructive security testing against production.

## 6.3 Dependency and static security checks

Evaluate tools already present before adding more.

Potential checks:

- Brakeman for Rails security analysis.
- Bundler Audit for vulnerable Ruby dependencies.
- `npm audit` for frontend dependencies.
- Dependabot or an equivalent dependency update process.

These tools complement tests; they do not replace authorization tests.

## AI prompt — Phase 4

```text
Perform a focused security testing review of Wine Words.

Inspect the Rails API and React frontend.

Prioritize:
- Authentication weaknesses
- Authorization bypasses
- IDOR vulnerabilities
- Privilege escalation
- User data exposure
- Mass assignment
- SQL injection
- XSS
- Unsafe file uploads
- Incorrect parameter handling
- Subscription and role manipulation

Add automated tests for vulnerabilities and permission boundaries
that can be reliably reproduced.

Review Brakeman, Bundler Audit and npm audit.
Reuse existing tools if already configured.

Do not run destructive tests against production.
Do not expose real user data in test output.
Do not weaken existing security controls to make tests pass.

Separate confirmed vulnerabilities from theoretical risks.

Provide a report with:
- Finding
- Severity
- Reproduction scenario
- Automated regression test
- Recommended fix
- Remaining risk

Run the relevant test and security checks after changes.
```

# 7. Phase 5 — Frontend component and functional testing

The frontend tests must verify what users can actually see and do.

Use the existing Vitest and React Testing Library setup.

## 7.1 Component testing

Test important components for:

- Correct rendering.
- Loading states.
- Empty states.
- Error states.
- Form validation.
- User interactions.
- Conditional content.
- Permission-dependent controls.
- Responsive behaviour where relevant.

Avoid testing implementation details such as internal state names or private component methods.

Prefer assertions about visible output and user interactions.

## 7.2 Forms

Test:

- Required fields.
- Invalid input.
- Valid input.
- Error messages.
- Submission state.
- Duplicate submissions.
- API errors.
- Successful submission.
- Reset and cancellation behaviour.

## 7.3 API integration from the frontend

Mock API responses for component-level tests.

Verify:

- Correct request parameters.
- Correct handling of success responses.
- Correct handling of validation errors.
- Correct handling of authentication failures.
- Correct handling of server errors.
- Loading and retry behaviour.

Use MSW if it fits the existing setup. Do not introduce it if the repository already has an equally effective and consistent mocking strategy.

## 7.4 Authentication and role-based UI

Test the UI for Guest, Reader, Reviewer, Editor and Admin.

Verify that:

- Correct navigation is displayed.
- Restricted actions are hidden or disabled appropriately.
- Unauthorized routes are handled correctly.
- Session expiration is handled.
- Users receive understandable error messages.

Remember that frontend tests do not prove backend security.

## AI prompt — Phase 5

```text
Implement comprehensive frontend component and functional tests.

Use the existing Vitest and React Testing Library setup.

Inspect the current application pages, components, hooks and API
integration before writing tests.

Prioritize:
- Authentication
- Navigation
- User account
- Subscription-related UI
- Wine records
- Reviews
- Articles
- Comments
- Wine packages
- Producer-related functionality
- Staff workflows
- Forms and validation
- Search and filtering

Test user-visible behaviour:
- Rendering
- User interactions
- Loading states
- Empty states
- Error states
- Form validation
- Successful submissions
- Failed submissions
- Role-dependent UI

Test API integration behaviour with the existing mocking strategy.

Avoid brittle implementation-detail assertions.
Avoid duplicating Playwright tests unnecessarily.

Use accessible queries where possible.

Run the complete frontend test suite and report:
- Tests added
- Features covered
- Important missing cases
- Coverage results
- Failures
```

# 8. Phase 6 — Full-stack end-to-end testing

End-to-end tests verify that the frontend, backend, database and relevant services work together.

Use Playwright.

The goal is to test realistic user journeys, not every possible combination of UI controls.

## 8.1 Test environments

Use a dedicated test environment with:

- A test database.
- Predictable test accounts.
- Predictable test records.
- Test email adapters.
- No real payment processing.
- No production credentials.
- No production user data.

E2E tests must not depend on manually created records that can disappear.

## 8.2 User roles

Create reusable test accounts for:

- Guest.
- Reader.
- Reviewer.
- Editor.
- Admin.

Where subscription entitlements matter, create appropriate test users for each relevant tier.

## 8.3 Suggested E2E journeys

**Guest**

- Open public pages.
- Browse public wine content.
- Browse public articles.
- Attempt to access protected features.
- Confirm that protected actions require authentication.

**Reader**

- Register or log in.
- Browse wines.
- Read reviews and articles.
- Use available reader features.
- Attempt restricted reviewer/editor actions.

**Reviewer**

- Log in.
- Access reviewer functionality.
- Create or update permitted reviews.
- Verify that unauthorized editorial actions remain unavailable.

**Editor**

- Log in.
- Access editorial functionality.
- Create or edit articles.
- Perform permitted editorial actions.
- Verify that admin-only actions remain unavailable.

**Admin**

- Log in.
- Access administrative functionality.
- Manage permitted records and users.
- Verify that restricted operations behave correctly.

**Wine package workflow**

- Submit a wine package using the actual supported submission process.
- Verify validation.
- Verify that the record is created.
- Verify that staff can review it.
- Verify approval and relevant status changes.
- Verify notifications and email jobs using test adapters.
- Verify shipping information handling where implemented.

**Subscription workflow**

- Verify the available features for each subscription tier.
- Verify restrictions.
- Verify that changing frontend state cannot bypass backend rules.

Do not simulate payment processing if the application does not currently implement a payment gateway.

## 8.4 Playwright test organization

Suggested structure:

```text
tests/
  auth.setup.ts
  smoke/
  authentication/
  access-control/
  reviews/
  articles/
  comments/
  wine-packages/
  subscriptions/
  accessibility/
  visual/
  fixtures/
  helpers/
```

Adapt this to the existing project structure.

## 8.5 Reliability

E2E tests should:

- Use stable selectors.
- Avoid arbitrary fixed delays.
- Wait for meaningful application states.
- Isolate test data.
- Clean up created records where appropriate.
- Capture screenshots and traces on failure.
- Avoid depending on test execution order.

## AI prompt — Phase 6

```text
Expand Wine Words Playwright end-to-end testing.

Inspect the existing Playwright setup before changing it.
Reuse existing authentication setup, fixtures and test helpers.

Create realistic end-to-end journeys for:
- Guest
- Reader
- Reviewer
- Editor
- Admin

Prioritize:
- Registration and login
- Navigation and access restrictions
- Wine browsing
- Reviews
- Articles
- Comments
- Wine packages
- Staff review and approval
- Subscription entitlements
- Important user account workflows

Include negative scenarios:
- Unauthorized users
- Invalid forms
- Missing records
- Expired sessions
- Failed API requests
- Restricted actions

Use a dedicated test environment and predictable test data.
Do not use production accounts or send real emails.
Do not simulate payment processing that does not exist.

Avoid arbitrary sleeps and fragile selectors.
Capture useful traces and screenshots on failures.

Run the E2E suite and report which complete user journeys
are verified and which remain untested.
```

# 9. Phase 7 — Accessibility, responsive and visual testing

## 9.1 Accessibility

Use the existing axe-core and Playwright setup if available.

Test:

- Accessible names.
- Form labels.
- Keyboard navigation.
- Focus visibility.
- Heading structure.
- Semantic HTML.
- Colour contrast.
- Dialog behaviour.
- Error announcements.
- Image alternative text.

Automated accessibility checks cannot detect every accessibility problem. Include manual keyboard testing for important workflows.

## 9.2 Responsive testing

Test representative viewports:

| Device category | Example width |
| --------------- | ------------: |
| Small mobile    |        375 px |
| Typical mobile  |        390 px |
| Tablet          |        768 px |
| Desktop         |       1280 px |
| Large desktop   |       1920 px |

Prioritize the most important pages and workflows.

Check:

- Navigation.
- Forms.
- Tables and lists.
- Wine detail pages.
- Reviews.
- Articles.
- Wine package workflows.
- Staff interfaces.

## 9.3 Visual regression

Use existing Playwright visual tests where practical.

Create baselines for stable, important pages.

Avoid unnecessary screenshot tests for highly dynamic content such as timestamps or randomly generated records.

Visual differences should be reviewed rather than automatically accepted.

## AI prompt — Phase 7

```text
Review and expand accessibility, responsive and visual regression tests.

Reuse the existing Playwright, axe-core and visual testing setup.

Accessibility:
- Check semantic structure
- Check accessible names and labels
- Check keyboard navigation
- Check focus visibility
- Check forms and validation messages
- Check dialogs and interactive controls
- Check colour contrast where automated tools can evaluate it

Responsive:
Test representative widths:
375, 390, 768, 1280 and 1920 pixels.

Prioritize important pages and workflows.
Identify horizontal overflow, inaccessible controls and broken layouts.

Visual regression:
Use stable screenshots for important pages.
Avoid unstable baselines for dynamic content.
Do not automatically approve unexpected visual changes.

Add tests without duplicating existing coverage.

Report automated accessibility findings separately from issues
that require manual review.
```

# 10. Phase 8 — Email, background jobs and external services

Before performance testing, ensure that tests involving external services are safe and predictable.

## 10.1 Email

Test:

- Correct email generation.
- Correct recipient.
- Correct subject and content.
- Correct reply-to configuration.
- Job enqueueing.
- Job execution.
- Failure handling.
- Retry behaviour where configured.

Use test delivery adapters or mocks. Do not send real emails during automated tests.

## 10.2 Background jobs

Test:

- Jobs are enqueued when expected.
- Jobs execute successfully.
- Jobs handle missing or invalid records.
- Jobs handle external service failures.
- Jobs do not create duplicate side effects unexpectedly.

## 10.3 External dependencies

Identify external services used by Wine Words.

For each dependency, decide whether tests should:

- Mock the service.
- Use a local test adapter.
- Use a dedicated sandbox.
- Run a separate optional integration test.

Never make the normal test suite depend on an external service being available.

## AI prompt — Phase 8

```text
Review testing for Wine Words email delivery, background jobs and
external services.

Inspect the actual implementation before changing anything.

Test:
- Email generation
- Recipient selection
- Reply-to configuration
- Job enqueueing
- Job execution
- Failure handling
- Retry behaviour
- Duplicate notification prevention where applicable

Use test adapters and mocks.
Do not send real emails during automated tests.

Identify all external dependencies and document how they are tested.

Keep normal CI independent of external service availability.

Run relevant tests and document any remaining integration risks.
```

# 11. Phase 9 — Performance, load and stress testing with Grafana k6

Grafana k6 should be introduced as a dedicated performance-testing tool.

It is not a replacement for RSpec, Vitest or Playwright.

Its purpose is to simulate traffic against the application and measure how the system behaves.

Official documentation:

- Installation: https://grafana.com/docs/k6/latest/set-up/install-k6/
- Running tests: https://grafana.com/docs/k6/latest/get-started/running-k6/
- Scenarios: https://grafana.com/docs/k6/latest/using-k6/scenarios/
- Thresholds: https://grafana.com/docs/k6/latest/using-k6/thresholds/

## 11.1 What Grafana k6 does

k6 can simulate multiple users sending requests to Wine Words.

For example:

- 5 virtual users browsing the API.
- 20 users reading wine records.
- 50 users accessing reviews.
- 100 users making requests concurrently.
- A sudden increase from 10 to 100 users.
- A sustained workload over 30 minutes.

It measures:

- Request duration.
- Response time percentiles.
- Throughput.
- Failed requests.
- HTTP errors.
- Iteration rate.
- Checks and thresholds.

It helps answer:

- How many concurrent users can the application support?
- Which endpoints become slow?
- Does response time deteriorate as traffic increases?
- Does the database become a bottleneck?
- Does Puma run out of capacity?
- Does memory usage increase over time?
- Does the application recover after a traffic spike?

## 11.2 What to install

For local development on macOS:

```bash
brew install k6
```

Verify installation:

```bash
k6 version
```

Alternative Docker installation:

```bash
docker pull grafana/k6
```

For the first implementation, use the local open-source k6 CLI. This is sufficient to write scripts and run controlled tests without paying for another server or monitoring service.

## 11.3 Grafana Cloud k6 — should you use it?

Grafana provides a hosted service called Grafana Cloud k6.

There are two practical ways to use k6:

**Option A — Local k6**

- Install k6 on your Mac.
- Execute tests locally.
- Save results as JSON.
- Compare results between runs.
- No Grafana Cloud account is required.

**Option B — Grafana Cloud k6**

- Create a Grafana Cloud account if you want hosted test execution and result visualization.
- Run tests using the cloud execution command.
- Review performance metrics and test history in Grafana Cloud.
- Use the hosted service when local test generation becomes a limitation or when you want shared performance reports.

**Recommendation:** Start with local k6. Introduce Grafana Cloud k6 later if the reports, hosted execution or collaboration features provide enough value.

Do not confuse Grafana Cloud k6 with hosting the Wine Words application on Grafana. k6 is a testing tool; it does not host the Rails API or frontend.

## 11.4 Where to keep the scripts

Keep performance scripts in the backend repository, or in a dedicated performance-testing repository if the team later needs one shared across multiple applications.

Suggested structure:

```text
wine_words_api/
  performance/
    README.md
    config/
      thresholds.js
    scripts/
      smoke.js
      baseline.js
      load.js
      stress.js
      spike.js
      endurance.js
    data/
      README.md
    results/
      .gitkeep
```

Do not commit credentials, tokens or private user data.

Keep generated result files out of Git unless there is a deliberate reason to retain selected reports.

## 11.5 Environment configuration

Use environment variables to select the target environment.

Example:

```bash
export K6_BASE_URL="https://your-staging-api.example.com"
```

For local testing:

```bash
export K6_BASE_URL="http://localhost:3000"
```

The actual API base URL and endpoint paths must be confirmed from the repository.

Never hardcode production credentials in test scripts.

Use dedicated test accounts and tokens where authentication is necessary.

## 11.6 Example shared thresholds

Create:

`performance/config/thresholds.js`

```javascript
export const defaultThresholds = {
  http_req_failed: ["rate<0.01"],
  http_req_duration: ["p(90)<500", "p(95)<1000"],
};
```

These are initial example targets, not guaranteed performance requirements. Review them against the actual application, infrastructure and user expectations.

A threshold makes the test fail when the defined performance objective is not met.

## 11.7 First smoke test

Create:

`performance/scripts/smoke.js`

```javascript
import http from "k6/http";
import { check, sleep } from "k6";

const BASE_URL = __ENV.BASE_URL || "http://localhost:3000";

export const options = {
  vus: 1,
  duration: "30s",

  thresholds: {
    http_req_failed: ["rate<0.01"],
    http_req_duration: ["p(95)<1000"],
  },
};

export default function () {
  const response = http.get(`${BASE_URL}/`);

  check(response, {
    "status is successful": (r) => r.status >= 200 && r.status < 400,
  });

  sleep(1);
}
```

This is only a connectivity example. Confirm that the root path is a valid endpoint for the Rails API. If not, replace it with a real, lightweight, public API endpoint.

Run locally:

```bash
k6 run \
  -e BASE_URL=http://localhost:3000 \
  performance/scripts/smoke.js
```

## 11.8 Example API baseline test

Create:

`performance/scripts/baseline.js`

```javascript
import http from "k6/http";
import { check, sleep } from "k6";

const BASE_URL = __ENV.BASE_URL || "http://localhost:3000";

export const options = {
  vus: 5,
  duration: "2m",

  thresholds: {
    http_req_failed: ["rate<0.01"],
    http_req_duration: ["p(90)<500", "p(95)<1000"],
  },
};

export default function () {
  const response = http.get(`${BASE_URL}/api/v1/`);

  check(response, {
    "request succeeded": (r) => r.status >= 200 && r.status < 400,
  });

  sleep(1);
}
```

The endpoint above is illustrative. The AI agent must replace it with a real endpoint discovered in the Rails routes.

The test should not repeatedly hit expensive endpoints without a reason.

## 11.9 Four kinds of performance tests

**A. Smoke test**

Purpose: Verify that the application responds correctly under very low load.

Suggested initial workload:

- 1 virtual user.
- 30 seconds.

**B. Load test**

Purpose: Simulate expected normal traffic.

Suggested progression:

- 5 users.
- 10 users.
- 20 users.
- 50 users.

Increase gradually and observe the results.

**C. Stress test**

Purpose: Discover the point at which the application begins to degrade.

Example progression:

| Stage | Virtual users | Duration |
| ----- | ------------: | -------: |
| 1     |            10 |    2 min |
| 2     |            25 |    2 min |
| 3     |            50 |    2 min |
| 4     |            75 |    2 min |
| 5     |           100 |    2 min |
| 6     |           150 |    2 min |

These are experimental levels, not a prediction of capacity. Start smaller if the staging environment has limited resources.

**D. Spike test**

Purpose: Simulate a sudden increase in traffic.

Example:

- 10 users initially.
- Rapidly increase to 100 users.
- Observe errors and response times.
- Reduce traffic.
- Verify recovery.

**E. Endurance or soak test**

Purpose: Detect problems that only appear over time.

Example:

- 20 concurrent users.
- 30–60 minutes.
- Monitor memory, database connections and response times.

Only increase duration after shorter tests are stable.

## 11.10 Stress testing safety

Do not run stress tests against production.

Before running a test:

1. Confirm the target URL.
2. Confirm that it is a dedicated staging or local environment.
3. Confirm that test data is available.
4. Confirm that no real email or external paid service will be triggered.
5. Check that the database can be reset if necessary.
6. Monitor the application and database.
7. Stop the test if the environment becomes unstable.

A stress test deliberately pushes the system beyond normal conditions. It can make a small staging service unavailable.

# 11.12 k6 workload configuration

k6 configuration is primarily defined in JavaScript through the exported `options` object. It does not require a separate YAML configuration file.

Use separate scripts for different testing purposes so that a smoke test cannot accidentally execute a large stress workload.

Create:

`performance/scripts/load.js`

```javascript
import http from "k6/http";
import { check, sleep } from "k6";

const BASE_URL = __ENV.BASE_URL || "http://localhost:3000";

export const options = {
  scenarios: {
    normal_load: {
      executor: "ramping-vus",
      startVUs: 1,
      stages: [
        { duration: "1m", target: 5 },
        { duration: "2m", target: 10 },
        { duration: "2m", target: 20 },
        { duration: "1m", target: 0 },
      ],
      gracefulRampDown: "30s",
    },
  },

  thresholds: {
    http_req_failed: ["rate<0.01"],
    http_req_duration: ["p(90)<500", "p(95)<1000"],
  },
};

export default function () {
  const response = http.get(`${BASE_URL}/api/v1/`);

  check(response, {
    "request succeeded": (r) => r.status >= 200 && r.status < 400,
  });

  sleep(1);
}
```

Again, replace the illustrative endpoint with a real, lightweight endpoint confirmed from the Rails routes.

Create a separate stress test:

`performance/scripts/stress.js`

```javascript
import http from "k6/http";
import { check, sleep } from "k6";

const BASE_URL = __ENV.BASE_URL || "http://localhost:3000";

export const options = {
  scenarios: {
    stress_test: {
      executor: "ramping-vus",
      startVUs: 1,
      stages: [
        { duration: "1m", target: 5 },
        { duration: "2m", target: 10 },
        { duration: "2m", target: 25 },
        { duration: "2m", target: 50 },
        { duration: "2m", target: 75 },
        { duration: "2m", target: 100 },
        { duration: "1m", target: 0 },
      ],
      gracefulRampDown: "30s",
    },
  },

  thresholds: {
    http_req_failed: ["rate<0.05"],
    http_req_duration: ["p(95)<2000"],
  },
};

export default function () {
  const response = http.get(`${BASE_URL}/api/v1/`);

  check(response, {
    "response is not a server error": (r) => r.status < 500,
  });

  sleep(1);
}
```

The stress-test thresholds are deliberately different from the normal-load thresholds. They are initial examples for controlled experiments, not release criteria.

Do not interpret a stress-test failure as proof that the application is broken under normal traffic. The purpose is to discover the degradation point.

# 11.13 Use realistic Wine Words traffic

The first scripts above are simple examples. The final performance suite must represent actual application usage.

Inspect the API and identify suitable endpoints for:

- Public wine browsing.
- Wine detail retrieval.
- Review listing.
- Article listing.
- Article detail retrieval.
- Search and filtering.
- Authenticated user operations.
- Wine package submission.
- Staff workflows.

Classify endpoints by expected frequency and cost.

A realistic workload should not send every virtual user to the same endpoint.

For example, a normal browsing workload might approximate:

- 40% public wine browsing.
- 25% wine detail requests.
- 15% review and article browsing.
- 10% search and filtering.
- 10% authenticated operations.

These percentages are starting assumptions only. The AI agent should adapt them to the actual application and available usage data.

Use read-only requests for the initial tests wherever possible.

For write operations:

- Use dedicated test accounts.
- Generate unique test records.
- Avoid creating uncontrolled data.
- Clean up safely.
- Avoid triggering real email delivery or external paid services.

Authenticated requests should use dedicated test credentials supplied through environment variables or an appropriate secret mechanism.

# 11.14 Metrics to collect and interpret

The performance report should include:

| Metric       | Meaning                                    |
| ------------ | ------------------------------------------ |
| Request rate | Number of requests per second              |
| Throughput   | Amount of traffic successfully handled     |
| p50          | Median response time                       |
| p90          | 90% of requests completed within this time |
| p95          | 95% of requests completed within this time |
| p99          | 99% of requests completed within this time |
| Error rate   | Percentage of failed requests              |
| HTTP 5xx     | Server-side errors                         |
| Checks       | Whether test assertions passed             |
| Iterations   | Completed user iterations                  |

Do not rely only on average response time. Percentiles reveal slow requests that averages can hide.

Also monitor the application during the test.

For Wine Words, investigate:

**Rails and Puma**

- CPU usage.
- Memory usage.
- Worker and thread configuration.
- Request queueing.
- Restart events.
- Slow requests.

**Database**

- CPU and memory.
- Active connections.
- Connection pool exhaustion.
- Slow queries.
- Lock waits.
- Query duration.

**Background jobs**

- Queue size.
- Job execution time.
- Failed jobs.
- Retry volume.
- Resource consumption.

**Hosting**

- Instance memory limits.
- CPU limits.
- Network constraints.
- Restart events.
- Service availability.

A k6 result alone cannot tell you whether a slow request is caused by Rails, the database, hosting limits or another dependency. Correlate k6 results with server and database metrics.

# 11.15 Where Grafana Cloud k6 fits

Start with local execution and save a baseline.

When you want hosted execution and centralized results, evaluate Grafana Cloud k6.

Suggested process:

1. Create a Grafana Cloud account.
2. Open the k6 performance-testing area.
3. Follow the current Grafana Cloud instructions to configure authentication.
4. Store the cloud token securely.
5. Run a small test using the cloud execution mode.
6. Compare cloud results with local results.
7. Decide whether the hosted service provides enough value for regular use.

A cloud execution example is:

```bash
k6 cloud run performance/scripts/load.js
```

Do not commit cloud tokens to Git.

Do not pass production credentials or private user information into cloud test scripts.

Check the current Grafana Cloud plan, usage limits and pricing before adopting it for regular or large-scale tests.

If local k6 is sufficient for the application's current scale, there is no need to introduce Grafana Cloud immediately.

# 11.16 Performance test commands

Suggested commands:

```bash
# Smoke test
k6 run performance/scripts/smoke.js

# Baseline
k6 run performance/scripts/baseline.js

# Normal load test
k6 run performance/scripts/load.js

# Stress test
k6 run performance/scripts/stress.js
```

Specify a target environment:

```bash
k6 run \
  -e BASE_URL=http://localhost:3000 \
  performance/scripts/load.js
```

Save a machine-readable result:

```bash
k6 run \
  --out json=performance/results/load-test.json \
  performance/scripts/load.js
```

Use the JSON output to compare runs and retain selected performance evidence.

Do not commit every generated result file.

# 11.17 Performance acceptance criteria

Establish initial targets, then adjust them based on measured behaviour and infrastructure.

Suggested initial objectives for normal load:

- Failed HTTP requests below 1%.
- p90 response time below 500 ms.
- p95 response time below 1 second.
- No unexpected application restarts.
- No database connection exhaustion.
- No uncontrolled memory growth.

These are proposed targets, not claims about current Wine Words performance.

The AI agent must report:

- Actual measured results.
- Which thresholds passed or failed.
- The workload used.
- The environment used.
- Resource constraints.
- Bottlenecks identified.
- Recommended improvements.

A stress test should also identify the point at which performance starts degrading, even if the normal-load thresholds are not met at the highest stress level.

## AI prompt — Phase 9

```text
Implement a dedicated Grafana k6 performance-testing suite for Wine Words.

Inspect both repositories and identify the real API endpoints before
writing scripts.

Do not assume that illustrative routes in this plan exist.

Use the open-source k6 CLI as the initial solution.
Do not introduce paid infrastructure unnecessarily.

Create a maintainable performance test structure containing:
- Smoke test
- Baseline test
- Normal load test
- Stress test
- Spike test
- Endurance test
- Shared configuration and thresholds
- Documentation

Use environment variables for target URLs and credentials.
Never commit secrets.

Start with low traffic and read-only endpoints.
Use dedicated test accounts for authenticated requests.
Prevent uncontrolled record creation.
Do not send real emails or trigger external paid services.

Model realistic Wine Words usage across public browsing, wine details,
reviews, articles, search and authenticated functionality.

Use appropriate k6 scenarios and thresholds.
Separate normal-load objectives from stress-test objectives.

Document commands to execute every test locally.
Document how to save JSON results.

Monitor Rails, Puma, database, background jobs and hosting resources
during tests.

Do not run stress tests against production.

Do not introduce Grafana Cloud k6 automatically.
Document how it could be used later, and keep local k6 fully usable.

Produce a performance report template containing:
- Environment
- Test date
- Script
- Workload
- Virtual users
- Duration
- Request rate
- p50, p90, p95 and p99
- Error rate
- Failed checks
- Resource usage
- Bottlenecks
- Recommendations

Run a small smoke test first. Only proceed to larger workloads after
confirming that the environment is stable.
```

# 12. Phase 10 — Test data and database strategy

Reliable tests require predictable and isolated data.

## 12.1 Factories and fixtures

Use the existing factory or fixture strategy consistently.

Create reusable data for:

- Users and roles.
- Subscription levels.
- Wines.
- Reviews.
- Articles.
- Comments.
- Producers.
- Wine packages.

Avoid unnecessarily large fixtures.

## 12.2 Isolation

Tests should not depend on execution order.

Each test should create or obtain the data it needs.

Use transactions or reliable cleanup mechanisms.

Do not let parallel tests modify the same records unless the setup explicitly supports it.

## 12.3 Performance data

Performance tests may require larger datasets than normal unit tests.

Create a separate, reproducible dataset for performance testing.

Include enough records to reveal database query and pagination problems.

Do not copy production personal data into the test environment.

## AI prompt — Phase 10

```text
Review and improve the Wine Words test data strategy.

Inspect existing factories, fixtures, database preparation and cleanup.

Ensure that:
- Tests are independent
- Test data is predictable
- Tests do not rely on execution order
- Parallel tests do not conflict
- Data cleanup is reliable
- Performance data is separate from ordinary test data

Create reusable factories for important domain entities where needed.

Create a documented approach for generating larger performance datasets.

Do not use real production personal data.

Avoid creating unnecessary factories or fixtures that duplicate
existing functionality.

Run tests repeatedly and verify that results are stable.
```

# 13. Phase 11 — CI/CD and automated regression testing

Automated tests must run consistently before changes are merged.

## 13.1 Pull request checks

Recommended checks:

**Backend**

- Dependency installation.
- Database preparation.
- RSpec suite.
- Coverage report.
- Static security checks where practical.

**Frontend**

- Dependency installation.
- Linting.
- Vitest suite.
- Coverage report.
- Build verification.

**E2E**

- Run the most important Playwright smoke journeys.
- Keep longer browser suites in a separate job if necessary.

## 13.2 Scheduled testing

Run more expensive tests separately.

Suggested schedule:

| Test                       | Suggested frequency               |
| -------------------------- | --------------------------------- |
| Backend unit/request tests | Every pull request                |
| Frontend tests             | Every pull request                |
| Build verification         | Every pull request                |
| E2E smoke tests            | Every pull request                |
| Full E2E suite             | Nightly or before release         |
| Security dependency checks | Every pull request or scheduled   |
| Performance baseline       | Scheduled or before release       |
| Stress test                | Manually approved                 |
| Endurance test             | Scheduled, controlled environment |

Do not run large stress tests on every pull request.

## 13.3 CI reliability

The agent must verify that the actual CI workflow runs the intended test framework.

In particular, if the backend uses RSpec, ensure the workflow explicitly executes the RSpec suite. Do not assume that a generic Rails `test` command runs RSpec.

All important test failures must fail the relevant workflow.

## AI prompt — Phase 11

```text
Review and improve CI/CD testing for both Wine Words repositories.

Inspect the actual GitHub Actions workflows before modifying them.

Ensure that pull requests run:
- Backend tests using the actual configured framework
- Frontend tests
- Linting
- Build verification
- Appropriate security checks

Verify explicitly that RSpec runs if RSpec is the backend test framework.

Add important Playwright smoke tests where practical.

Separate expensive tests:
- Full E2E suite
- Performance baseline
- Stress tests
- Endurance tests

Do not run stress tests automatically on every pull request.

Ensure failures produce a non-successful workflow.
Retain useful logs and reports.

Avoid duplicating existing workflows.
Document the final CI test strategy and execution commands.

Run the workflows or equivalent local commands and report results.
```

# 14. Phase 12 — Final regression, release and audit

Before considering the testing project complete, perform a final validation.

## 14.1 Full regression

Run:

- Backend unit tests.
- Backend request/integration tests.
- Frontend component tests.
- Frontend functional tests.
- Playwright E2E tests.
- Accessibility tests.
- Security checks.
- Build verification.
- Performance smoke and baseline tests.

Run stress and endurance tests only in the approved environment.

## 14.2 Final documentation

Update:

```text
docs/testing/
  TESTING_AUDIT.md
  TESTING_STRATEGY.md
  TEST_EXECUTION.md
  PERFORMANCE_TESTING.md
  TEST_COVERAGE.md
```

Adapt paths to the existing documentation conventions.

Document:

- How to run each test suite.
- How to prepare the test database.
- How to create test accounts.
- How to run Playwright.
- How to run k6.
- How to configure environment variables.
- How to interpret coverage reports.
- How to investigate failures.
- Which tests run in CI.
- Which tests require manual execution.

## 14.3 Final report

Provide an evidence-based report showing:

1. What existed before implementation.
2. What was added.
3. What was improved.
4. What remains missing.
5. What is executed automatically.
6. What requires manual execution.
7. Coverage results.
8. E2E workflow coverage.
9. Security findings.
10. Performance results.
11. Known limitations.
12. Recommended next steps.

Do not claim that Wine Words is fully tested simply because coverage reaches a particular percentage.

# 15. Suggested coverage objectives

Use coverage targets as progressive goals, not as a reason to write meaningless tests.

Suggested eventual objectives:

| Area                            | Suggested target |
| ------------------------------- | ---------------: |
| Backend overall                 |              85% |
| Critical backend business logic |              95% |
| Frontend overall                |              80% |
| Critical frontend behaviour     |              90% |
| Authorization logic             |    95% or higher |

The most important requirement is that critical business workflows and security boundaries have meaningful tests.

A high line-coverage percentage does not guarantee correct application behaviour.

# 16. Global instructions for the AI implementation agent

Use these instructions throughout all phases.

```text
You are working on the Wine Words application.

Repositories:
- Frontend: https://github.com/romalopes/wine_words_frontend
- Backend: https://github.com/romalopes/wine_words_api

Your objective is to establish extensive, reliable and maintainable
automated testing across both repositories.

IMPORTANT:

1. This plan is a suggested implementation, not a rigid specification.

2. Inspect the actual repositories before implementing each phase.

3. Identify existing functionality, tests, dependencies and architecture.

4. Do not assume that the plan perfectly reflects the current code.

5. You are expected to identify inconsistencies, duplication,
   obsolete tests and better implementation approaches.

6. Reuse existing infrastructure whenever appropriate.

7. Do not introduce duplicate testing frameworks or unnecessary tools.

8. Do not change application behaviour just to make a test pass.

9. Tests must verify meaningful behaviour and business rules.

10. Include negative scenarios and authorization boundaries.

11. Do not expose production credentials or personal data.

12. Do not send real emails during automated tests.

13. Do not run stress tests against production.

14. Implement incrementally and run tests after each phase.

15. Report failures honestly. Do not hide skipped or failing tests.

16. Distinguish existing coverage from newly implemented coverage.

17. Do not claim a feature is tested merely because a test file exists.

18. Keep documentation synchronized with the actual implementation.

19. If you find a better architecture than the one suggested here,
    explain the reason and implement the better solution.

20. At the end of each phase, report:
    - Files inspected
    - Files changed
    - Tests added
    - Tests improved
    - Commands executed
    - Results
    - Remaining gaps
    - Recommended next phase
```

# 17. Recommended implementation order

Implement the plan incrementally.

| Order | Phase                                    | Priority  |
| ----: | ---------------------------------------- | --------- |
|     1 | Phase 0 — Repository audit               | Essential |
|     2 | Phase 1 — Testing architecture           | Essential |
|     3 | Phase 2 — Backend unit/model tests       | Very high |
|     4 | Phase 3 — API integration/request tests  | Very high |
|     5 | Phase 4 — Security tests                 | Very high |
|     6 | Phase 5 — Frontend tests                 | High      |
|     7 | Phase 6 — E2E tests                      | Very high |
|     8 | Phase 7 — Accessibility and visual tests | High      |
|     9 | Phase 8 — Email and background jobs      | High      |
|    10 | Phase 9 — Grafana k6 performance testing | High      |
|    11 | Phase 10 — Test data strategy            | High      |
|    12 | Phase 11 — CI/CD                         | Essential |
|    13 | Phase 12 — Final regression and audit    | Essential |

Some phases can overlap, but do not start extensive implementation before understanding the existing test architecture.

## Final recommendation

Start with **Phase 0** and obtain a complete, repository-grounded audit.

Then establish reliable backend and frontend test execution before expanding functional coverage.

Prioritize authentication, permissions, wine reviews, articles, comments and wine package workflows. These are more valuable than chasing a high coverage percentage without testing real user behaviour.

For performance, start with local Grafana k6 smoke and baseline tests. Increase traffic gradually, monitor Rails/Puma and the database, and only introduce Grafana Cloud k6 if hosted execution and reporting become useful.
