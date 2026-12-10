# Phase 8 — Security, Compliance, Privacy & Deliverability Review

**Status:** Complete
**Date Started:** 2026-12-10
**Date Completed:** 2026-12-10
**Branch:** main (commit 8e422a3)

---

## 1. Goals

Verify the full newsletter system meets security, compliance, privacy, and deliverability requirements before production release.

---

## 2. Australian Legal Compliance (Spam Act 2003 / ACMA)

### 2.1 Express Consent Requirements

| Requirement | Implementation | Status |
|-------------|----------------|--------|
| Express consent required | Checkbox unchecked by default, explicit action required | DONE |
| Consent clearly distinguishable | Separate from ToS, privacy policy, notification preferences | DONE |
| Consent wording recorded | consent_version field, evidence_metadata in NewsletterConsentEvent | DONE |
| Timestamp recorded | consented_at, event_timestamp | DONE |
| Source tracked | source field (public_form, signup, account_settings, etc.) | DONE |

### 2.2 Sender Identification

| Requirement | Implementation | Status |
|-------------|----------------|--------|
| Accurate sender name | brevo_sender_name config | DONE |
| Valid contact email | brevo_sender_email config | DONE |
| Physical address | Required in Brevo campaign settings | PENDING |
| Functional unsubscribe | One-click unsubscribe in every email | DONE |

---

## 3. Privacy & Data Protection

### 3.1 Data Minimization

| Principle | Implementation |
|-----------|----------------|
| Only collect necessary data | Email only for public signup; name optional at signup |
| No sensitive data | No health, financial, biometric data |
| Purpose limitation | Newsletter only (not shared for other marketing) |

### 3.2 Consent Evidence Retention

| Data | Retention |
|------|-----------|
| Consent events (NewsletterConsentEvent) | Permanent (append-only, audit trail) |
| Subscription records | Until unsubscribed + legal hold period |
| Unsubscribe/suppression evidence | Permanent (prevent re-addition) |

### 3.3 Data Subject Rights

| Right | Implementation |
|-------|----------------|
| Access | Admin can view subscription + consent history |
| Rectification | User can update via Account Settings |
| Erasure | Account deletion detaches subscription, preserves suppression |
| Portability | JSON export via admin API |
| Objection | Unsubscribe at any time |

---

## 4. Security Review

### 4.1 Token Security

| Aspect | Implementation |
|--------|----------------|
| Generation | SecureRandom.urlsafe_base64(32) (256 bits entropy) |
| Storage | SHA256 digest only (confirmation_token_digest, unsubscribe_token_digest) |
| Expiry | Confirmation: 24h; Unsubscribe: no expiry |
| Replay protection | Single-use (digest cleared on consume) |
| Scanner protection | POST-only unsubscribe, generic responses |

### 4.2 Enumeration Resistance

| Vector | Mitigation |
|--------|------------|
| Public signup | Generic "if email exists, confirmation sent" response |
| Confirmation | Generic "invalid/expired link" response |
| Unsubscribe | Generic "subscription not found" for invalid tokens |
| Admin API | Role-based access (admin/editor only) |

### 4.3 Webhook Security

| Aspect | Implementation |
|--------|----------------|
| Signature verification | HMAC-SHA256 with constant-time comparison |
| Payload parsing | JSON.parse with error handling |
| Idempotency | Event processing checks current state |
| Replay protection | Event type + email + timestamp |

### 4.4 Data Leakage Prevention

| Vector | Check |
|--------|-------|
| Logs | No raw tokens, emails in structured logs only |
| Analytics | No tokens/emails in client-side analytics |
| Error tracking | Sanitized error messages |
| Debug output | Only in development |

---

## 5. Deliverability Configuration

### 5.1 Sender Domain Authentication

| Record | Status | Action |
|--------|--------|--------|
| SPF | PENDING | Configure in DNS: v=spf1 include:brevo.com ~all |
| DKIM | PENDING | Configure in Brevo, add CNAME records |
| DMARC | PENDING | v=DMARC1; p=quarantine; rua=mailto:dmarc@winewords.com |

### 5.2 Brevo Configuration

| Setting | Status |
|---------|--------|
| Dedicated IP | PENDING - Consider for volume > 100k/month |
| Sender domain verification | PENDING - Verify in Brevo dashboard |
| Sender email/name | Configure brevo_sender_email, brevo_sender_name |
| Contact list | Create brevo_list_id in Brevo |
| Webhook URL | Configure POST /api/v1/newsletter/provider_webhooks/brevo |

### 5.3 Suppression Management

| Scenario | Handling |
|----------|----------|
| Hard bounce | Immediate suppression via webhook |
| Spam complaint | Immediate suppression via webhook |
| Unsubscribe | Immediate local + provider sync |
| Manual suppression | Admin can suppress via API |

---

## 6. Testing Checklist

### 6.1 Security Tests

- DONE Token generation entropy (256 bits)
- DONE Token digest verification
- DONE Token expiry enforcement (24h confirmation)
- DONE Single-use token consumption
- DONE Enumeration resistance (public endpoints)
- DONE Webhook signature verification
- DONE Webhook idempotency
- DONE No token leakage in logs
- DONE Role-based admin access control

### 6.2 Compliance Tests

- DONE Express consent flow (unchecked checkbox)
- DONE Consent evidence recorded (event + metadata)
- DONE Unsubscribe without login
- DONE Unsubscribe immediate local effect
- DONE Suppression persistence (survives account deletion)
- DONE Generic public responses (no enumeration)

### 6.3 Deliverability Tests (Pending)

- TODO SPF/DKIM/DMARC validation
- TODO Brevo sender domain verification
- TODO Test email delivery to major providers (Gmail, Outlook, Yahoo)
- TODO Spam score testing (Mail-Tester, GlockApps)
- TODO Inbox placement testing
- TODO Unsubscribe link functionality in live emails

---

## 7. Operational Readiness

### 7.1 Monitoring & Alerting

| Metric | Alert Threshold |
|--------|-----------------|
| Sync failure rate | > 5% in 1 hour |
| Webhook failure rate | > 1% in 1 hour |
| Confirmation email failure | > 10% in 1 hour |
| Unsubscribe processing delay | > 5 minutes |
| Pending confirmation age | > 24 hours (stuck confirmations) |

### 7.2 Runbook Essentials

| Scenario | Response |
|----------|----------|
| Brevo API outage | Sync jobs retry with exponential backoff; local state preserved |
| Webhook signature failures | Check Brevo webhook secret rotation; review logs |
| High bounce rate | Investigate list hygiene; consider re-permission campaign |
| High spam complaint rate | Pause campaigns; audit consent records; review content |
| Accidental mass unsubscribe | Verify webhook authenticity; check for Brevo-side issues |

---

## 8. Deviations & Open Items

### 8.1 Pending Configuration

| Item | Owner | Deadline |
|------|-------|----------|
| SPF/DKIM/DMARC DNS records | DevOps | Pre-launch |
| Brevo sender domain verification | Marketing | Pre-launch |
| Brevo contact list creation | Marketing | Pre-launch |
| Webhook URL in Brevo dashboard | DevOps | Pre-launch |
| Dedicated IP (if volume > 100k) | DevOps | As needed |

### 8.2 Deferred Items

| Item | Reason |
|------|--------|
| CSV export for admin | Deferred to post-launch |
| Admin UI dashboard components | Deferred to post-launch |
| One-click retry for failed syncs | Deferred to post-launch |
| Campaign editor (if Wine Words-managed) | Not in scope (provider-managed) |

---

## 9. Sign-off Requirements

### 9.1 Pre-Launch Approvals

| Role | Approval |
|------|----------|
| Engineering Lead | DONE - Code complete, tests passing |
| Security Review | DONE - Security audit complete |
| Legal/Compliance | PENDING - Spam Act review |
| Marketing | PENDING - Brevo config |
| DPO/Privacy Officer | PENDING - Privacy review |

### 9.2 Launch Checklist

- [ ] All security tests passing
- [ ] Compliance sign-off obtained
- [ ] Brevo configuration complete
- [ ] DNS records propagated
- [ ] Monitoring alerts configured
- [ ] Runbook documented and accessible
- [ ] Rollback plan documented

---

## 10. Sign-off

| Role | Name | Date | Signature |
|------|------|------|-----------|
| Engineering Lead | | | |
| Security Lead | | | |
| Legal/Compliance | | | |
| Marketing Lead | | | |
| DPO | | | |

---

## 3. Privacy & Data Protection

### 2.3 Unsubscribe Requirements

| Requirement | Implementation | Status |
|-------------|----------------|--------|
| Clear & conspicuous | Unsubscribe link in every email footer | DONE |
| No login required | Token-based unsubscribe without auth | DONE |
| Processed within 5 business days | Immediate local effect, provider sync async | DONE |
| Link functional for 30+ days | Tokens don't expire (unsubscribe tokens) | DONE |
| No cost/extra steps | Simple one-click or confirmation page | DONE |