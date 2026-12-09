# Phase 3 — Confirmation Email & Provider-Neutral Delivery Boundary

**Status:** In Progress
**Date Started:** 2026-12-09
**Branch:** main (commit 8e422a3)

---

## 1. Goals

1. **Confirmation Email Delivery**: Verify `NewsletterConfirmationsMailer` works through existing Action Mailer infrastructure
2. **Provider-Neutral Adapter Contract**: Define and test the `Newsletter::Provider` interface
3. **Fake Adapter**: Implement `Newsletter::FakeProvider` for testing without external dependencies
4. **Contract Tests**: Ensure all provider implementations conform to the contract
5. **Integration**: Verify jobs, mailers, and services work together

---

## 2. Confirmation Mailer Testing

### 2.1 Mailer Preview
- Create preview for `NewsletterConfirmationsMailer#confirmation`
- Test both text and HTML formats

### 2.2 Mailer Specs
- Test email is delivered to correct recipient
- Test confirmation URL contains valid token
- Test unsubscribe URL is included
- Test subject line

### 2.3 Job Integration
- Test `Newsletter::SendConfirmationJob` enqueues and delivers mail
- Test job re-reads subscription state before sending

---

## 3. Provider Contract

### 3.1 Contract Definition (`Newsletter::Provider`)

```ruby
module Newsletter
  class Provider
    # Sync a subscription with the provider
    # @param subscription [NewsletterSubscription]
    # @return [void]
    def sync_subscription(subscription)
      raise NotImplementedError
    end

    # Suppress a contact (unsubscribe/bounce/complaint)
    # @param email [String]
    # @return [void]
    def suppress_contact(email)
      raise NotImplementedError
    end

    # Process a webhook event from the provider
    # @param payload [Hash]
    # @param signature [String]
    # @return [Hash] normalized event data
    def process_webhook(payload, signature)
      raise NotImplementedError
    end

    # Provider capabilities
    # @return [Hash]
    def capabilities
      {
        supports_webhooks: false,
        supports_suppression_list: false,
        supports_tags: false
      }
    end
  end
end
```

### 3.2 Required Behavior

| Method | Expected Behavior |
|--------|-------------------|
| `sync_subscription` | Upsert contact with marketing consent; only call for `subscribed` status |
| `suppress_contact` | Add to suppression list / unsubscribe; call for `unsubscribed` or `suppressed` |
| `process_webhook` | Verify signature, normalize to internal event format |
| `capabilities` | Declare provider features |

---

## 4. Fake Provider Implementation

### 4.1 In-Memory Storage
- `@synced_subscriptions` — Hash keyed by email
- `@suppressed_contacts` — Set of suppressed emails
- `@webhook_events` — Array of received webhook events

### 4.2 Methods
- `sync_subscription` — Store subscription data
- `suppress_contact` — Add to suppressed set, remove from synced
- `process_webhook` — Store event, return normalized format
- `capabilities` — Return test capabilities
- `reset!` — Clear all state (for test isolation)
- `synced?(email)`, `suppressed?(email)` — Query helpers

---

## 5. Contract Tests

### 5.1 Shared Examples
Create `shared_examples_for "a newsletter provider"` that tests:
- `sync_subscription` stores correct data
- `suppress_contact` removes from synced and adds to suppressed
- `process_webhook` returns normalized event
- `capabilities` returns hash with expected keys

### 5.2 Fake Provider Specs
- Test all contract methods work correctly
- Test `reset!` clears state
- Test query helpers

### 5.3 Real Provider Specs (Phase 6)
- Will use shared examples to verify real adapters

---

## 6. Integration Tests

### 6.1 End-to-End Flow
1. `SubscribeService` → creates subscription → enqueues `SendConfirmationJob`
2. `SendConfirmationJob` → delivers `NewsletterConfirmationsMailer`
3. User clicks confirmation link → `ConfirmService` → marks subscribed → enqueues `SyncSubscriptionJob`
4. `SyncSubscriptionJob` → calls `Newsletter.provider.sync_subscription`
5. Provider webhook → `ProcessProviderEventJob` → updates local state

### 6.2 Error Handling
- Provider unavailable → job retries with exponential backoff
- Provider error → logged, subscription state unchanged
- Webhook verification failure → 401 response

---

## 7. Implementation Checklist

- [ ] Mailer preview for `NewsletterConfirmationsMailer`
- [ ] Mailer specs (`spec/mailers/newsletter_confirmations_mailer_spec.rb`)
- [ ] Job specs for `SendConfirmationJob`, `SyncSubscriptionJob`, `ProcessProviderEventJob`
- [ ] Contract shared examples (`spec/shared_examples/newsletter_provider.rb`)
- [ ] Fake provider specs (`spec/services/newsletter/fake_provider_spec.rb`)
- [ ] Integration specs for full flow
- [ ] Update original plan with Phase 3 completion

---

## 8. Deviations from Original Plan

*To be filled during implementation*

---

## 9. Files Created/Modified

*To be filled during implementation*