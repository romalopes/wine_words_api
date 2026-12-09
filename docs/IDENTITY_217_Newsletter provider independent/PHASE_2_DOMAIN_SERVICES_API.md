# Phase 2 — Domain Services, Secure Tokens & Public API

**Status:** In Progress
**Date Started:** 2026-12-09
**Branch:** main (commit 8e422a3)

---

## 1. Service Design

### 1.1 `Newsletter::SubscribeService`

**Location:** `app/services/newsletter/subscribe_service.rb`

**Responsibilities:**
- Handle public subscription requests (POST /api/v1/newsletter/subscriptions)
- Normalize email, find or create subscription record
- Manage state transitions: existing subscribed → no-op, existing pending → resend, existing unsubscribed/suppressed → require explicit opt-in
- Generate confirmation token, enqueue confirmation email job
- Return generic response (no enumeration)

**Input:** `email`, `source` (default: 'public_form'), `request_metadata` (IP, user agent, etc.)

**Output:** `{ status: 'pending' | 'already_subscribed' | 'requires_confirmation' }` - always generic

### 1.2 `Newsletter::ConfirmService`

**Location:** `app/services/newsletter/confirm_service.rb`

**Responsibilities:**
- Handle confirmation token validation (GET /api/v1/newsletter/confirm?token=...)
- Find subscription by token digest
- Verify token not expired (24 hours)
- Transition: `pending` → `subscribed`
- Record consent event
- Enqueue provider sync job (if provider configured)
- Return generic success/error (no enumeration)

### 1.3 `Newsletter::UnsubscribeService`

**Location:** `app/services/newsletter/unsubscribe_service.rb`

**Responsibilities:**
- Handle unsubscribe requests (POST /api/v1/newsletter/unsubscribe with token)
- Support both token-based (email link) and authenticated (user) flows
- Immediate local effect: `subscribed`/`pending` → `unsubscribed`
- Record consent event
- Enqueue provider suppression job
- Return generic success (no enumeration)

### 1.4 `Newsletter::ResubscribeService`

**Location:** `app/services/newsletter/resubscribe_service.rb`

**Responsibilities:**
- Handle explicit resubscribe for previously unsubscribed users
- Only from `unsubscribed` state
- Creates new confirmation flow (`pending` with new token)
- Records `resubscribed` consent event

---

## 2. Token Security

### 2.1 Confirmation Tokens
- **Generation**: `SecureRandom.urlsafe_base64(32)` via `Newsletter::TokenGenerator`
- **Storage**: SHA256 digest only in `confirmation_token_digest`
- **Expiry**: 24 hours from `confirmation_sent_at`
- **Single-use**: Cleared on successful confirmation
- **Purpose-specific**: Cannot be used for unsubscribe

### 2.2 Unsubscribe Tokens
- **Generation**: `SecureRandom.urlsafe_base64(32)` via `Newsletter::TokenGenerator`
- **Storage**: SHA256 digest only in `unsubscribe_token_digest`
- **Expiry**: None (permanent until used)
- **Single-use**: Cleared on successful unsubscribe
- **Purpose-specific**: Cannot be used for confirmation

### 2.3 Scanner Protection
- Unsubscribe via POST only (not GET)
- Or: GET shows confirmation page, POST performs unsubscribe
- One-click unsubscribe header support for email clients

---

## 3. API Endpoints

### 3.1 Public Endpoints

| Method | Endpoint | Purpose |
|--------|----------|---------|
| `POST` | `/api/v1/newsletter/subscriptions` | Request subscription/confirmation |
| `GET` | `/api/v1/newsletter/confirm` | Confirm email and consent (token in query) |
| `POST` | `/api/v1/newsletter/unsubscribe` | Unsubscribe without login (token in body) |

### 3.2 Authenticated Endpoints

| Method | Endpoint | Purpose |
|--------|----------|---------|
| `GET` | `/api/v1/account/newsletter_subscription` | Read current user's newsletter status |
| `POST` | `/api/v1/account/newsletter_subscription` | Explicitly subscribe/resubscribe |

### 3.3 Response Format

**All public endpoints return generic responses:**
```json
// Success
{ "status": "success", "message": "If the email exists, a confirmation has been sent" }

// Error
{ "status": "error", "message": "Unable to process request" }
```

**Authenticated endpoints return full status:**
```json
{
  "status": "subscribed",
  "email": "user@example.com",
  "confirmed_at": "2026-12-09T10:00:00Z",
  "source": "account_settings"
}
```

---

## 4. Rate Limiting & Abuse Protection

- **Turnstile**: Required on public subscription endpoint
- **Rack::Attack**: Rate limit by IP (e.g., 5 requests/minute)
- **Generic responses**: Never reveal if email exists in system

---

## 5. Implementation Checklist

- [ ] Service: `Newsletter::SubscribeService`
- [ ] Service: `Newsletter::ConfirmService`
- [ ] Service: `Newsletter::UnsubscribeService`
- [ ] Service: `Newsletter::ResubscribeService`
- [ ] Controller: `Api::V1::NewsletterSubscriptionsController` (create)
- [ ] Controller: `Api::V1::NewsletterConfirmationsController` (show)
- [ ] Controller: `Api::V1::NewsletterUnsubscribesController` (create)
- [ ] Controller: `Api::V1::Account::NewsletterSubscriptionsController` (show, create)
- [ ] Routes: Public + authenticated newsletter routes
- [ ] Jobs: `Newsletter::SendConfirmationJob`, `Newsletter::SyncSubscriptionJob`
- [ ] Specs: Request specs for all endpoints
- [ ] Specs: Service specs for all services
- [ ] Update original plan with Phase 2 completion

---

## 6. Deviations from Original Plan

*To be filled during implementation*

---

## 7. Files Created/Modified

*To be filled during implementation*