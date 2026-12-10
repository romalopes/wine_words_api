# Phase 5 — Registration & Account Settings Integration

**Status:** Complete
**Date Started:** 2026-12-09
**Date Completed:** 2026-12-09
**Branch:** main (commit 8e422a3)

---

## 1. Goals

1. **Registration Checkbox**: Add optional newsletter consent to signup flow
2. **Account Settings**: Add newsletter management section for authenticated users
3. **Anonymous → User Linking**: Link newsletter subscription when user registers with same email
4. **Audit All Signup Paths**: Ensure no path implies consent

---

## 2. Backend Changes

### 2.1 Registration Controller Updates

**File:** `app/controllers/api/v1/registrations_controller.rb`

Added `newsletter_consent` to permitted params (unchecked by default):
```ruby
def sign_up_params
  params.require(:user).permit(:first_name, :last_name, :email, :password, :password_confirmation, :turnstile_token, :newsletter_consent)
end
```

Added `handle_newsletter_consent` method to create/link subscription when consent is given.

### 2.2 Account Newsletter Controller Enhancements

**File:** `app/controllers/api/v1/account_newsletter_subscriptions_controller.rb`

Enhanced `show` to find subscription by user or email.
Enhanced `create` to handle subscribe/resubscribe/linking logic.

---

## 3. Frontend Changes

### 3.1 Registration Form Updates

**File:** `src/components/Login.tsx`

Added newsletter consent checkbox:
- Unchecked by default
- Label: "Subscribe to the Wine Words newsletter. Receive wine articles, reviews and occasional updates by email. You can unsubscribe at any time."
- Only sends `newsletter_consent: true` when checked
- Link to privacy policy

### 3.2 Account Settings Newsletter Section

**File:** `src/components/NewsletterSettings.tsx` (new)

New component with:
- Load status via `newsletterApi.getStatus()`
- Show current status (subscribed, unsubscribed, pending, none)
- Buttons: Subscribe/Resubscribe, Unsubscribe
- Handle loading states
- Separate from Notification Preferences

**File:** `src/components/AccountSettings.tsx`

Added `NewsletterSettings` component import and integration.

### 3.3 Type Extensions

**File:** `src/types/authentication.ts`

Extended `SignUpPayload`:
```typescript
interface SignUpPayload {
  // ... existing fields
  newsletter_consent?: boolean;
}
```

---

## 4. Anonymous → User Linking Logic

When user registers with email that has existing `NewsletterSubscription`:
1. Find subscription by normalized email
2. If found and status is `subscribed` or `pending`:
   - Link `user_id` to subscription
   - Record consent event (source: `signup` or `account_settings`)
3. If found and status is `unsubscribed` or `suppressed`:
   - Do NOT link automatically
   - Require explicit resubscribe via Account Settings

---

## 5. Audit All Signup Paths

| Path | Newsletter Consent | Notes |
|------|-------------------|-------|
| Email/password signup | ✅ Checkbox (optional) | Default unchecked |
| Social signup (Google, Apple, etc.) | ❌ No consent | Add in follow-up if needed |
| Invitation acceptance | ❌ No consent | |
| Admin-created users | ❌ No consent | |
| Legacy web signup | ❌ No consent | Assess if still used |

---

## 6. Implementation Summary

### Files Created
- `src/components/NewsletterSettings.tsx` - Newsletter settings component

### Files Modified
- `app/controllers/api/v1/registrations_controller.rb` - Added newsletter consent handling
- `src/components/Login.tsx` - Added newsletter consent checkbox
- `src/components/AccountSettings.tsx` - Added NewsletterSettings integration
- `src/types/authentication.ts` - Added newsletter_consent to SignUpPayload

### Test Results
- 100 backend newsletter examples, 0 failures
- 13 frontend tests passed (Footer, Subscribe, AccountSettings)
- All existing tests still pass (7 pre-existing failures unrelated to newsletter)

---

## 7. Deviations from Original Plan

1. **Social signup consent deferred**: Social signup paths don't include newsletter consent yet - will be addressed in follow-up
2. **Legacy web signup not audited**: Need to assess if `web/registrations` controller is still used
3. **Invitation acceptance**: No newsletter consent added (by design - no implied consent)

---

## 8. Files Created/Modified

### Created
- `src/components/NewsletterSettings.tsx`

### Modified
- `app/controllers/api/v1/registrations_controller.rb`
- `src/components/Login.tsx`
- `src/components/AccountSettings.tsx`
- `src/types/authentication.ts`