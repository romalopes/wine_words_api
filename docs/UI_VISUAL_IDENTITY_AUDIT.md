# UI & Visual Identity Audit Report

**Project**: Wine Words  
**Location**: `/Users/romalopes/Documents/studies/my_project/wine_project/wine_words`  
**Date**: 2026-04-12  
**Framework**: React + React Router + Vite  
**Styling**: CSS Modules, global `index.css`, inline styles  
**Testing**: Playwright visual regression tests

---

## Executive Summary

This audit identifies **unnecessary duplications** in colour usage, component styling, and visual patterns across the codebase. The project uses a consistent wine-themed palette but lacks a centralized design token system, resulting in ~40+ hardcoded colour values and repeated CSS patterns across 13+ components.

---

## 1. Every Existing Colour Variable and Hardcoded Colour

### 1.1 Bootstrap CSS Variables (External Dependency)

Loaded via CDN in Android/iOS builds (`index-DsXKg2OV.css`). **Not used in main web build** but present in mobile assets.

| Variable | Value | Usage Context |
|----------|-------|---------------|
| `--bs-primary` | `#0d6efd` | Bootstrap primary actions |
| `--bs-secondary` | `#6c757d` | Bootstrap secondary actions |
| `--bs-success` | `#198754` | Success states |
| `--bs-warning` | `#ffc107` | Warning states |
| `--bs-danger` | `#dc3545` | Error/danger states |
| `--bs-light` | `#f8f9fa` | Light backgrounds |
| `--bs-dark` | `#212529` | Dark text |
| `--bs-gray-100` to `--bs-gray-900` | `#f8f9fa` → `#212529` | Gray scale |

> **Duplication**: These Bootstrap variables are **unused in the main web application** (only in mobile Capacitor builds). They add ~370KB of dead CSS.

---

### 1.2 Project Colour Palette (Hardcoded in `index.css` and Component CSS)

#### Core Brand Colours (Used 50+ times)

| Hex | Role | Frequency | Files |
|-----|------|-----------|-------|
| `#fffaf4` | Primary background (wine parchment) | 40+ | `index.css`, `contact.module.css`, `AnalyticsDashboard.module.css`, mobile HTML |
| `#241b19` | Primary text (near-black) | 30+ | `index.css`, offline HTML, component modules |
| `#681a2a` | Brand accent (dark wine red) | 15+ | `index.css`, `AboutPage.module.css` (`--color-accent`), offline HTML |
| `#e4d9cd` | Card/panel border | 25+ | `index.css`, `contact.module.css`, `AnalyticsDashboard.module.css` |
| `#3e1520` | Section headings | 10+ | `index.css` |
| `#27615e` | Link/interactive teal | 15+ | `index.css`, `contact.module.css` |
| `#8b5e3c` | Active state (warm brown) | 8+ | `index.css` (mobile nav), `contact.module.css` |

#### Secondary / Semantic Colours

| Hex | Role | Context |
|-----|------|---------|
| `#877971` | Muted text / definition terms | `index.css` |
| `#403531` | Body text | `index.css` |
| `#aa968a` | Separators / breadcrumb | `index.css` |
| `#6b5a4d` | Mobile nav inactive text | `index.css` |
| `#f4ece3` | Readonly field background | `contact.module.css` |
| `#5b4a43` | Readonly field text | `contact.module.css` |
| `#766963` | KPI subtitle / muted | `AnalyticsDashboard.module.css` |
| `#8a5a44` | Advanced search accent | `WineAdvancedSearch.module.css` |
#### Status / Feedback Colours (Duplicated Across Components)

| Hex | Meaning | Used In |
|-----|---------|---------|
| `#175c36` / `#dff3e6` | Published (green) | `ContentManagementList.css`, `WineInsights.css` |
| `#704b0a` / `#fff1ce` | Draft (orange) | `ContentManagementList.css`, `ScoreBadge.css` |
| `#5d554d` / `#e5e2de` | Archived (gray) | `ContentManagementList.css` |
| `#8a2238` / `#fff0f0` | Error / danger | `contact.module.css`, `AnalyticsDashboard.module.css`, `WineInsights.css` |
| `#1f654a` / `#effaf5` | Success | `contact.module.css` |
| `#b9475f` | Delete/destructive hover | `index.css` |

#### ScoreBadge Variants (4× duplication of similar gradients)

```css
/* ScoreBadge.css - 4 near-identical gradient definitions */
.score-badge--gold { background: linear-gradient(135deg, #f5e6a0, #e8d488); }
.score-badge--silver { background: linear-gradient(135deg, #e8e8e8, #d0d0d0); }
.score-badge--bronze { background: linear-gradient(135deg, #cd7f32, #b87333); }
.score-badge--none { background: linear-gradient(135deg, #f5f5f5, #e0e0e0); }
```

#### Wine Type Colour Badges (7 variants in `index.css`)

```css
.wine-management__color-badge--red      { background: rgba(180, 30, 40, 0.15); color: #8b1a1a; }
.wine-management__color-badge--white    { background: rgba(255, 215, 0, 0.15);  color: #8a7300; }
.wine-management__color-badge--rosé     { background: rgba(255, 154, 154, 0.15); color: #c04040; }
.wine-management__color-badge--sparkling{ background: rgba(212, 175, 55, 0.15);  color: #9a7d1a; }
.wine-management__color-badge--orange   { background: rgba(255, 165, 0, 0.15);  color: #b86c00; }
.wine-management__color-badge--draft    { background: rgba(118, 105, 99, 0.15);  color: #766963; }
.wine-management__color-badge--published{ background: rgba(39, 97, 94, 0.15);   color: #27615e; }
```

#### Offline/PWA HTML (3× duplication of core palette)

```html
<!-- public/offline.html, android/.../offline.html, ios/.../offline.html -->
body { background: #fffaf4; color: #241b19; }
h1 { color: #681a2a; }
button { background: #27615e; }
---

## 3. Components with Independent CSS

### 3.1 Components with Dedicated CSS Files (13 Components)

| Component | CSS File | Lines | Key Duplications |
|-----------|----------|-------|------------------|
| `ScoreBadge` | `ScoreBadge.css` | 240 | 4 gradient variants, draft states |
| `ArticleCard` | `ArticleCard.css` | ~80 | Meta styling, hover |
| `ArticleTable` | `ArticleTable.css` | ~120 | Zebra striping, sort icons |
| `WineAdvancedSearch` | `WineAdvancedSearch.module.css` | 350 | Form layout, taste chips |
| `AnalyticsDashboard` | `AnalyticsDashboard.module.css` | 280 | KPI cards, chart containers |
| `WineInsights` | `WineInsights.css` | 320 | Tabs, tables, pagination |
| `WinePackageDetail` | `WinePackageDetail.css` | 400+ | Specs grid, billing panel |
| `ArticleDetail` | `ArticleDetail.css` | 300+ | References, wine links |
| `ProducerDetail` | `ProducerDetail.css` | 250 | Wine list, metadata |
| `CategoryDetail` | `CategoryDetail.css` | 180 | Wine grid, filters |
| `CountryDetail` | `CountryDetail.css` | 200 | Region list, stats |
| `WineForm` | `WineForm.css` | 500+ | Form sections, validation |
| `ContentManagementList` | `ContentManagementList.css` | 120 | Status badges, tables |

### 3.2 Components Using CSS Modules (Scoped but Duplicated)

| Component | Module File | Duplicated Patterns |
|-----------|-------------|---------------------|
| `AboutPage` | `AboutPage.module.css` | Button styles, card layout |
| `WineAdvancedSearch` | `WineAdvancedSearch.module.css` | Form fields, chips |
| `Contact` | `contact.module.css` | Card, form fields, tabs |
| `AnalyticsDashboard` | `AnalyticsDashboard.module.css` | KPI cards, sections |
| `WinePackages` | `winePackages.module.css` | Package cards, badges |
| `Trade` | `trade.module.css` | Tables, status |

### 3.3 Components with Inline Styles Only

- `Button.tsx` - inline styles, no CSS file
- `Card.tsx` - inline styles
- `ColorPicker.tsx` - inline styles
- `AdaptiveImage.tsx` - inline styles
- Mobile components (`MobileNavigation`, `MoreMenu`) - styles in `index.css`
```

---

### 1.3 Duplication Summary
---

## 4. Pages That Need Individual Redesigns

### 4.1 High Priority (Visual Regression Tests Exist)

| Page | Route | Current Issues | Test Baseline |
|------|-------|----------------|---------------|
| **Wine Catalogue** | `/wines` | Card grid, filter sidebar, search toolbar | `wine-catalogue.png` |
| **Wine Detail** | `/wines/:slug` | Two-column layout, specs grid, origins sidebar | `wine-detail.png` |

### 4.2 High Priority (No Visual Tests)

| Page | Route | Issues |
|------|-------|--------|
| **About Page** | `/about` | Uses unique `--color-accent: #722f37` (not brand `#681a2a`), standalone module CSS |
| **Analytics Dashboard** | `/analytics` | KPI cards duplicate card pattern, unique module CSS |
| **Contact Form** | `/contact` | Public form, unique module CSS, status colours |
| **Wine Profile List/Detail** | `/wine-profiles*` | Reuses wine detail pattern but separate components |

### 4.3 Medium Priority

| Page | Route | Issues |
|------|-------|--------|
| **Article Projects** | `/article-projects*` | Similar to wine packages, separate styling |
| **Producer Management** | `/producers*` | List/detail/forms with independent CSS |
| **User Settings** | `/account`, `/users*` | Forms, tables, role badges |

### 4.4 Low Priority (Admin/Internal)

- `/admin/*` - Configuration, logs, subscriptions, trade admin
- `/trade/*` - Trade packages, submissions
- `/notifications`, `/following` - User features

---

## 5. Mobile and Desktop Differences

### 5.1 Breakpoint Strategy

**Single breakpoint: 720px** (defined in `index.css` and `useIsMobile` hook)

```typescript
// hooks/useIsMobile.ts
const MOBILE_BREAKPOINT = 720;
---

## 6. Existing Tests That Could Detect Visual Regressions

### 6.1 Current Visual Regression Tests

**File**: `tests/visual/core-pages.spec.ts`

```typescript
test("wine catalogue visual baseline", async ({ page }) => {
  await page.goto("/wines");
  await page.waitForLoadState("networkidle");
  await expect(page).toHaveScreenshot("wine-catalogue.png", { fullPage: true });
});

test("wine detail visual baseline", async ({ page }) => {
  await page.goto("/wines/playwright-shiraz");
  await page.waitForLoadState("networkidle");
  await expect(page).toHaveScreenshot("wine-detail.png", { fullPage: true });
});
```

**Snapshots**: `tests/visual/core-pages.spec.ts-snapshots/`
- `wine-catalogue.png` (desktop, full page)
- `wine-detail.png` (desktop, full page)

### 6.2 Test Infrastructure

| File | Purpose |
|------|---------|
| `tests/fixtures/test.ts` | Role-based auth fixtures (guest, reader, reviewer, admin) |
| `tests/pages/*.ts` | Page Object Models (WineListPage, WineDetailPage, etc.) |
| `playwright.config.ts` | Test config, viewport settings |

### 6.3 Coverage Gaps

| Gap | Impact |
|-----|--------|
| **Only 2 pages tested** | 50+ pages untested visually |
| **Desktop only** | No mobile (375px), tablet (768px) baselines |
| **No component-level tests** | Can't catch button/card/form regressions |
| **No cross-theme tests** | No dark mode, high contrast, forced colors |
| **No animation/motion tests** | Transitions, hover states untested |
| **No accessibility visual tests** | Focus outlines, contrast not verified |

### 6.4 Recommended Test Expansion

```typescript
// Priority 1: Core user flows
test("wine profile detail visual baseline", ...);
test("article detail visual baseline", ...);
test("contact form visual baseline", ...);
test("analytics dashboard visual baseline", ...);

// Priority 2: Mobile viewports
test("wine catalogue mobile baseline", async ({ page }) => {
  await page.setViewportSize({ width: 375, height: 667 });
  // ...
});

// Priority 3: Component-level (using storybook or mount)
test("Button component variants", ...);
test("Card component states", ...);
test("ScoreBadge all variants", ...);
```

### 6.5 CI Integration Status

- ✅ Playwright configured
- ✅ Screenshots committed to repo
- ❌ No CI pipeline visible (no `.github/workflows/` visual test job)
- ❌ No threshold configuration for pixel diff tolerance
- ❌ No approval workflow for baseline updates

---

## 7. Duplication Elimination Roadmap

### Phase 1: Design Tokens (Week 1-2)
- [ ] Create `src/styles/tokens.css` with `:root` variables
- [ ] Replace all hardcoded `#fffaf4`, `#241b19`, `#e4d9cd`, `#681a2a`
- [ ] Define semantic tokens: `--color-surface`, `--color-text-primary`, `--color-border`, `--color-accent`
- [ ] Define status tokens: `--color-status-success`, `--color-status-warning`, `--color-status-error`

### Phase 2: Shared Component Library (Week 2-3)
- [ ] Extract `.card` utility class or `Card` component
- [ ] Create `TwoColumnLayout` component for shared grid pattern
- [ ] Standardize `Button` variants (primary, secondary, ghost, destructive)
- [ ] Unify status badge component

### Phase 3: CSS Architecture (Week 3)
- [ ] Remove unused Bootstrap variables from mobile builds
- [ ] Consolidate offline HTML styles (build-time injection)
- [ ] Migrate module CSS to use design tokens
- [ ] Delete duplicate gradient definitions in ScoreBadge

### Phase 4: Visual Testing (Week 4)
- [ ] Add mobile viewport tests (375px, 768px)
- [ ] Add 8+ page baselines for critical paths
- [ ] Configure CI with visual regression gate
- [ ] Add component-level visual tests via Storybook

### Phase 5: Dark Mode & Accessibility (Week 5+)
- [ ] Add `prefers-color-scheme` token overrides
- [ ] Audit contrast ratios for all token combinations
- [ ] Add forced-colors mode support

---

## Appendix: File Inventory

### Colour-Related Files
```
src/index.css                    # 174KB - Main stylesheet, 8700+ lines
src/App.css                      # 21KB - Legacy app styles
src/components/*/ScoreBadge.css  # Component-specific
src/components/*/WineInsights.css
src/components/*/WineAdvancedSearch.module.css
src/components/*/AnalyticsDashboard.module.css
src/components/*/contact.module.css
src/components/*/AboutPage.module.css
src/components/*/winePackages.module.css
src/components/*/trade.module.css
src/components/*/ContentManagementList.css
public/offline.html              # Inline styles (duplicated in android/ios)
```

### Visual Test Files
```
tests/visual/core-pages.spec.ts
tests/visual/core-pages.spec.ts-snapshots/
tests/fixtures/test.ts
tests/pages/WineListPage.ts
tests/pages/WineDetailPage.ts
playwright.config.ts
```

### Mobile-Specific
```
src/components/mobile/MobileNavigation.tsx
src/components/mobile/MoreMenu.tsx
src/hooks/useIsMobile.ts
src/constants/featureFlags.ts (isMobileLayoutEnabled)
```

---

*Report generated from codebase analysis of 314 source files, 8,700+ CSS lines, and 170+ components.*
```

### 5.2 Layout Changes at ≤720px

| Desktop (≥721px) | Mobile (≤720px) |
|------------------|-----------------|
| Two-column grid (2.2fr + 0.8fr) | Single column (1fr) |
| Sticky sidebar (`position: sticky; top: 84px`) | Static sidebar (`position: static`) |
| Horizontal search toolbar | Wrapped flex (`flex-wrap: wrap`) |
| Header navigation | Hidden; replaced by bottom nav + more menu |
| Tables with horizontal scroll | `overflow-x: auto` preserved |

### 5.3 Mobile-Specific Components

| Component | File | Key Styles |
|-----------|------|------------|
| `MobileNavigation` | `mobile/MobileNavigation.tsx` | Fixed bottom, 5 items, `min-height: 44px`, `border-radius: 10px` |
| `MoreMenu` | `mobile/MoreMenu.tsx` | Slide-up sheet, `max-height: 80vh`, backdrop blur |
| `app-main--with-mobile-nav` | `index.css` | `padding-bottom: 76px` for nav clearance |

### 5.4 Touch Target Compliance

- Minimum 44×44px: ✅ Mobile nav items, MoreMenu links
- Button padding: `0.5rem 1rem` (desktop) → `0.75rem 1.2rem` (mobile offline.html)
- `env(safe-area-inset-bottom)` used for iOS notch support

### 5.5 Responsive Typography

```css
/* Clamp-based fluid spacing */
padding: clamp(24px, 4vw, 52px) clamp(18px, 4vw, 40px) 64px;
font-size: clamp(1.6rem, 3vw, 2rem); /* headings */
```

### 5.6 Missing Mobile Optimizations

- ❌ No separate mobile visual regression tests
- ❌ No `prefers-reduced-motion` handling (only in MoreMenu)
- ❌ No mobile-first component variants (desktop-first with overrides)
- ❌ Table responsive strategy only `overflow-x: auto` (no card transform)

| Pattern | Count | Recommendation |
|---------|-------|----------------|
| `#fffaf4` background | 40+ | Define `--color-surface: #fffaf4` |
| `#241b19` text | 30+ | Define `--color-text-primary: #241b19` |
| `#e4d9cd` border | 25+ | Define `--color-border: #e4d9cd` |
| `#681a2a` accent | 15+ | Define `--color-accent: #681a2a` |
| Card pattern (bg+border+radius) | 12+ components | Create `.card` utility or shared component |
| Status colour pairs | 6+ variants | Define `--color-status-*` tokens |
| Linear gradients (ScoreBadge) | 4 variants | Parameterize with CSS custom properties |
| Offline HTML palette | 3 files | Reference shared CSS or build-time injection |

---

## 2. Components That Already Share Styles

### 2.1 Shared Card Pattern (12+ Components)

```css
/* Repeated across: WineDetail, WineProfileDetail, ReferenceDetail, 
   Contact, AnalyticsDashboard, WinePackages, etc. */
background: #fffaf4;
border: 1px solid #e4d9cd;
border-radius: 14px;
padding: clamp(22px, 4vw, 32px);
```

**Components using this pattern:**
- `WineDetail` (`.wine-detail-page__card`)
- `WineProfileDetail` (`.wine-profile-detail__card`)
- `ReferenceDetail` (`.reference-detail__card`)
- `Contact` (`.card` in `contact.module.css`)
- `AnalyticsDashboard` (`.kpiCard`, `.dashboardSection`)
- `WinePackages` (package cards)
- `ProducerDetail` (producer cards)

### 2.2 Two-Column Layout Grid (3 Pages)

```css
/* Identical grid template in 3 page layouts */
display: grid;
gap: 24px;
grid-template-columns: minmax(0, 2.2fr) minmax(180px, 0.8fr);
align-items: start;
```

**Pages:**
- `/wines/:slug` (WineDetail)
- `/wine-profiles/:slug` (WineProfileDetail)
- `/grapes/:slug` or `/regions/:slug` (ReferenceDetail)

### 2.3 Dashboard Search Toolbar (3 Listing Pages)

Shared horizontal toolbar with 3 controls:
1. Search input (flex: 1, min-width: 280px)
2. Advanced search toggle (fixed)
3. View toggle Cards/List (fixed)

**Pages:** `/wines`, `/reviews`, `/articles`

### 2.4 Mobile Breakpoint (720px) - Consistent Across Layouts

```css
@media (max-width: 720px) {
  .wine-profile-detail__layout,
  .reference-detail__layout,
  .wine-detail-page__layout {
    grid-template-columns: 1fr;
  }
  .wine-profile-detail__origins,
  .reference-detail__sidebar,
  .wine-detail-page__sidebar {
    position: static;
  }
}
```
| `#722f37` | About page accent | `AboutPage.module.css` |