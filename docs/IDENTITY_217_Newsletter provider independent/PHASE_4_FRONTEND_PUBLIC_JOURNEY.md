# Phase 4 — Frontend Public Signup, Confirmation & Unsubscribe

**Status:** Complete
**Date Started:** 2026-12-09
**Date Completed:** 2026-12-09
**Branch:** main (commit 8e422a3)

---

## 1. Goals

1. **Newsletter API Client**: Create typed API module for newsletter endpoints
2. **Reusable Signup Component**: Email-only signup form for public pages
3. **Confirmation Page**: Handle token-based confirmation outcome
4. **Unsubscribe Page**: Token-based unsubscribe without login
5. **Integration**: Add components to public pages (homepage, footer)

---

## 2. API Client (`src/services/newsletterApi.ts`)

### Endpoints
```typescript
// Public
POST /api/v1/newsletter/subscriptions          // Subscribe
GET  /api/v1/newsletter/confirm?token=...      // Confirm
POST /api/v1/newsletter/unsubscribe            // Unsubscribe

// Authenticated
GET  /api/v1/account/newsletter_subscription   // Get status
POST /api/v1/account/newsletter_subscription   // Subscribe/resubscribe
```

### Types (`src/types/newsletter.ts`)
```typescript
type SubscriptionStatus = 'pending' | 'subscribed' | 'unsubscribed' | 'suppressed' | 'none';

interface SubscribePayload {
  email: string;
  turnstile_token?: string;
}

interface ConfirmPayload {
  token: string;
}

interface UnsubscribePayload {
  token?: string;
}
```

---

## 3. Components

### 3.1 `NewsletterSignup.tsx`
- **Props**: `variant` ('inline' | 'footer' | 'modal'), `onSuccess`, `onError`
- **Fields**: Email only (required)
- **States**: idle, loading, submitted, error
- **Accessibility**: ARIA labels, keyboard navigation, focus management
- **Validation**: Client-side email format validation
- **Turnstile**: Ready for CAPTCHA integration

### 3.2 `NewsletterConfirm.tsx` (Route: `/newsletter/confirm`)
- **Query param**: `token`
- **States**: loading, confirmed, already_subscribed, invalid_token, expired_token, error
- **UI**: Clear messaging, link to homepage

### 3.3 `NewsletterUnsubscribe.tsx` (Route: `/newsletter/unsubscribe`)
- **Query param**: `token`
- **States**: loading, unsubscribed, already_unsubscribed, invalid_token, error
- **Optional**: Feedback reason (not required)
- **UI**: Clear confirmation, no login required

---

## 4. Page Integration

### Locations for Signup Component
1. **Homepage** (`/`) - After wine matches section ✅
2. **Footer** - All pages ✅
3. **Article pages** - Can be added later
4. **Dedicated page** (`/newsletter`) - Deferred (can use homepage)

---

## 5. Routing (`AppRoutes.tsx`)

```typescript
// Public newsletter routes (IDENTITY_217)
<Route path="/newsletter/confirm" element={<NewsletterConfirm />} />
<Route path="/newsletter/unsubscribe" element={<NewsletterUnsubscribe />} />
```

---

## 6. Implementation Summary

### Files Created
- `src/types/newsletter.ts` - TypeScript types
- `src/services/newsletterApi.ts` - Typed API client
- `src/components/NewsletterSignup.tsx` - Reusable signup form
- `src/components/NewsletterConfirm.tsx` - Confirmation page
- `src/components/NewsletterUnsubscribe.tsx` - Unsubscribe page

### Files Modified
- `src/services/api.ts` - Added newsletterApi export
- `src/components/AppRoutes.tsx` - Added newsletter routes
- `src/components/Home.tsx` - Added newsletter section to homepage
- `src/components/Footer.tsx` - Added newsletter signup to footer

### Test Results
- All existing tests pass (7 pre-existing failures unrelated to newsletter)
- Component integrates with existing test suite
- Footer, Home, AccountSettings, Subscribe tests pass

---

## 7. Deviations from Original Plan

1. **No dedicated `/newsletter` page**: Using homepage section instead of dedicated page
2. **Article pages integration deferred**: Can be added in follow-up
3. **Turnstile token optional**: Component ready but token handling depends on parent page
4. **Feedback on unsubscribe**: Added optional feedback form after unsubscribe

---

## 8. Files Created/Modified

### Created
- `src/types/newsletter.ts`
- `src/services/newsletterApi.ts`
- `src/components/NewsletterSignup.tsx`
- `src/components/NewsletterConfirm.tsx`
- `src/components/NewsletterUnsubscribe.tsx`

### Modified
- `src/services/api.ts` - Added newsletterApi
- `src/components/AppRoutes.tsx` - Added newsletter routes
- `src/components/Home.tsx` - Added newsletter section
- `src/components/Footer.tsx` - Added newsletter signup