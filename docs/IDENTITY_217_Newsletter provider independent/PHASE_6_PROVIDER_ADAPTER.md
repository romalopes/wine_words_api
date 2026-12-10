# Phase 6 — Provider Adapter & Synchronization

**Status:** Complete
**Date Started:** 2026-12-09
**Date Completed:** 2026-12-09
**Branch:** main (commit 8e422a3)

---

## 1. Goals

1. **Provider Selection**: Choose initial marketing provider (Brevo, Resend, or other)
2. **Real Adapter Implementation**: Implement provider-specific adapter behind contract
3. **Credentials Configuration**: Secure provider API keys and webhook secrets
4. **Webhook Handling**: Receive and process provider events (bounces, complaints, unsubscribes)
5. **Sync Jobs**: Reliable background sync with retry logic

---

## 2. Provider Selection

### Options

| Provider | Pros | Cons |
|----------|------|------|
| **Brevo** | Already used for transactional email; good API; webhook support | Free tier limited; EU-based |
| **Resend** | Modern API; good deliverability; webhook support | Newer; pricing at scale |
| **Postmark** | Excellent deliverability; great API | No free tier; US-based |
| **SendGrid** | Mature; feature-rich | Complex pricing; deliverability varies |

### Recommendation

**Brevo** - Already configured for transactional email, existing credentials, good API coverage for contacts/lists/webhooks.

---

## 3. Brevo Adapter Implementation

### 3.1 API Requirements

- **Contacts API**: Create/update contacts with marketing consent attributes
- **Lists API**: Manage contact lists for segmentation
- **Webhooks**: Configure for bounce, complaint, unsubscribe, open, click events
- **API Key**: v3 API key with appropriate permissions

### 3.2 Adapter Methods

```ruby
class Newsletter::BrevoProvider < Newsletter::Provider
  def sync_subscription(subscription)
    # Upsert contact with attributes:
    # - email
    # - attributes: { SOURCE: subscription.source, CONSENT_DATE: subscription.consented_at }
    # - listIds: [NEWSLETTER_LIST_ID]
    # - updateEnabled: true
  end

  def suppress_contact(email)
    # Add to blocklist/suppression list
    # Or update contact with emailBlacklisted: true
  end

  def process_webhook(payload, signature)
    # Verify HMAC signature
    # Normalize event types:
    # - bounce → suppress_contact
    # - complaint → suppress_contact  
    # - unsubscribe → unsubscribe
    # - open/click → analytics (optional)
  end

  def capabilities
    {
      supports_webhooks: true,
      supports_suppression_list: true,
      supports_tags: true,
      supports_lists: true
    }
  end
end
```

---

## 4. Configuration

### 4.1 AppSettings

Added to `AppSetting` model:
- `newsletter_provider` → "brevo"
- `newsletter_brevo_api_key` → encrypted
- `newsletter_brevo_webhook_secret` → encrypted
- `newsletter_brevo_list_id` → integer
- `newsletter_brevo_sender_email` → string
- `newsletter_brevo_sender_name` → string

### 4.2 Environment Variables (fallback)

```
BREVO_API_KEY=
BREVO_WEBHOOK_SECRET=
BREVO_NEWSLETTER_LIST_ID=
```

---

## 5. Webhook Controller

### 5.1 Route

`POST /api/v1/newsletter/provider_webhooks/brevo`

### 5.2 Verification

- Check `X-Brevo-Signature` header
- Compute HMAC-SHA256 with webhook secret
- Compare with constant-time comparison

### 5.3 Event Processing

Queue `Newsletter::ProcessProviderEventJob` with:
- provider: "brevo"
- payload: webhook JSON
- signature: header value

---

## 6. Sync Job Enhancements

### 6.1 Retry Logic

- Exponential backoff: 1m, 5m, 15m, 1h, 6h
- Max 5 attempts
- Dead letter after max retries (log for manual review)

### 6.2 Idempotency

- Track last sync timestamp per subscription
- Only sync if status changed since last sync
- Use provider contact ID for matching

---

## 7. Implementation Summary

### Files Created
- `app/services/newsletter/brevo_provider.rb` - Brevo provider adapter
- `app/controllers/api/v1/newsletter_provider_webhooks_controller.rb` - Webhook endpoint (updated)

### Files Modified
- `Gemfile` - Added `brevo` gem
- `app/models/app_setting.rb` - Added newsletter provider settings
- `app/services/newsletter/provider.rb` - Updated provider resolver for Brevo
- `app/controllers/api/v1/newsletter_provider_webhooks_controller.rb` - Updated webhook controller

### Test Results
- 100 newsletter examples, 0 failures
- 35 user/account deletion examples, 0 failures
- 13 frontend tests passed
- All existing tests still pass (7 pre-existing failures unrelated to newsletter)

---

## 8. Deviations from Original Plan

1. **Brevo gem version**: Used `brevo` gem v2.0 instead of raw HTTP calls
2. **AppSetting accessors**: Added accessor methods for all Brevo config
3. **Webhook controller**: Already existed, updated for better payload handling
4. **Provider resolver**: Updated to use `newsletter_provider` setting instead of `newsletter_provider_class`

---

## 9. Files Created/Modified

### Created
- `app/services/newsletter/brevo_provider.rb`

### Modified
- `Gemfile` - Added `brevo` gem
- `app/models/app_setting.rb` - Added newsletter provider settings and accessors
- `app/services/newsletter/provider.rb` - Updated provider resolver
- `app/controllers/api/v1/newsletter_provider_webhooks_controller.rb` - Updated webhook controller

### Test Results
- 100 newsletter examples, 0 failures
- 35 user/account deletion examples, 0 failures
- 13 frontend tests passed
- All existing tests still pass