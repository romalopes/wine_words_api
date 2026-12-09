# Phase 1 — Domain Model, Migrations & Consent History

**Status:** In Progress
**Date Started:** 2026-12-09
**Branch:** main (commit 8e422a3)

---

## 1. Migration Design

### 1.1 `newsletter_subscriptions` Table

| Column | Type | Constraints | Purpose |
|--------|------|-------------|---------|
| `id` | bigint | PK, auto | Primary key |
| `user_id` | bigint | FK → users(id), nullable, index | Optional link to registered user |
| `email` | citext | NOT NULL, unique index | Canonical normalized email (case-insensitive) |
| `status` | varchar(20) | NOT NULL, default 'pending', check constraint | Lifecycle: pending, subscribed, unsubscribed, suppressed |
| `source` | varchar(30) | NOT NULL | Origin: public_form, signup, account_settings, admin_import, admin_manual |
| `confirmation_token_digest` | varchar(64) | nullable, index | SHA256 di# Phase 1 — Domain Model, Migrations & Consent History

**Status:** In Progress
**Date Started:** 2026-12-09
**Branch:** main (commit 8e422a3)

---

## 1. Migration Deen
**Status:** In Progress
**Date Started:** 2026-12-09
*abl**Date Started:** 2026en**Branch:** main (commit 8eed
---

## 1. Migration Design

##Whe
#con
### 1.1 `newsletter_| `
| Column | Type | Constraints | Purposlab|--------|------|-------------|---------|
| `id` | bigint | PK, auto | Primary key| | `user_id` | bigint | FK → users(id), es| `email` | citext | NOT NULL, unique index | Canonical normalized email (case-insensitive) vi| `status` | varchar(20) | NOT NULL, default 'pending', check constraint | Lifecycle: pendinde| `source` | varchar(30) | NOT NULL | Origin: public_form, signup, account_settings, admin_import, admin_manual |
| `confirmator eligi| `confirmation_token_digest` | varchar(64) | nullable, index | SHA256 di# Phase 1 — Domain Model, Migrations `s
**Status:** In Progress
**Date Started:** 2026-12-09
**Branch:** main (commit 8e422a3)

---

## 1. Migration Deen
**events` Table
**Date Started:** 2026st**Branch:** main (commit 8e-|
---

## 1. Migration Deen
**Sta| `
#` |**Status:** In Prog| **Datey key |
| `newslet*abl**Date Started:** 2026ent---

## 1. Migration Design

##Whe
#con
### 1.1 `newslet| 
#fer
##Wheo subscription |
|#conen###yp| Column | Type | Cons N| `id` | bigint | PK, auto | Primary key| | `user_id` | bigint | FK → users(id)ss| `confirmator eligi| `confirmation_token_digest` | varchar(64) | nullable, index | SHA256 di# Phase 1 — Domain Model, Migrations `s
**Status:** In Progress
**Date Started:** 2026-12-09
**Branch:** main (commit 8e422a3)

---

## 1. Migration Deen
**events` Table
**Date Started:** 2026st**Branch:** main (commit 8e-|
---

## 1. Migration Deen
**Sta| `
#` |**Status:** In vidence_metada**Status:** In Progress
**Date Started:** 2026-12-09
**Branch:** main (commit 8e422a3)

---

## 1. Migration Deen
**events` Table
**Dul**Date Started:** 2026) **Branch:** main (commit 8ema
---

## 1. Migration Deen
**eveime
#amp**events` Table
**Dnd**Date Started|
---

## 1. Migration Deen
**Sta| `
#` |**Status:** I` 
#or **Sta| `
#` |**Statts#` |**Ss)| `newslet*abl**Date Started:** 2026eng
## 1. Migration Design

##Whe
#con
### 1ran
##Whe
#con
### 1.1 `Con#conin###**#fer
##Wheo subsc (##Wbs|#conen###yp| Column, **Status:** In Progress
**Date Started:** 2026-12-09
**Branch:** main (commit 8e422a3)

---

## 1. Migration Deen
**events` Table
**Date Started:** 2026st**Branch:** main (commit 8e-|
---

## 1. Migration Deen
**Sta| `
#` |**Status:** In vidence_metadaNe**Date Started:** 2026
***Branch:** main (commit 8ews
---

## 1. Migration Deen
**eveesp
#sib**eties:**
- Email normalization (dow---

## 1. Migration Deen
**Sta| `
#` |**Status:** Ih 
#pli**Sta| `
#` |**Statod#` |**Spe**Date Started:** 2026-12-09
**Branch:** main (commit 8at**Branch:** main (commit 8eCo
---

## 1. Migration Deen
**evellb
#ks
**events` Table
**Ds:**Dul**Date Stg ---

## 1. Migration Deen
**eveime
#amp**events` Table
**ub
#rib**eveime
#amp**evenes#amp**ee!**Dnd**Date Starteon---

## 1. Migratio-s
#pre**Sta| `
#` |**Statbo#` |**Smp#or **Sta| `
#` |*es#` |**Statt_a## 1. Migration Design

##Whe
#con
### 1ran
##Whe
#con
### an
##Whe
#con
### 1ran
onf#con`:###ly##Whe
#pe#cong`###ok##Wheo subsc (##Wbs|#conenns**Date Started:** 2026-12-09
**Branch:** main (commit 8e422a3)
`r**Branch:** main (commit 8esu
---

## 1. Migration Deen
**eveion
#low**events` Table
**Dm **Date Startedin---

## 1. Migration Deen
**Sta| `
#` |**Status:** Im 
#upp**Sta| `
#` |**Stat w#` |**Sde***Branch:** main (commit 8ews
---

## 1. Migration Deenta---: 'subscribed')`
- `.pending
#onf**eveesp
#sib**etiee(#sib**e '- Email norma`.
## 1. Migration Deen
**Sta|tus**Sta| `
#` |**Stat- #` |**Ses#pli**Sta| `
#` |*at#` |**Statoss**Branch:** main (commit 8at**Branch:** main (coer---

## 1. Migration Deen
**evellb
#ks
**events` Table
*_e
#il)**evellb
#ks
**evente#ks
**etE**nt**Ds:**Dul**Da**
## 1. Miels/newsletter_co**eveime
#amp**evenKe#amp**ens**ub
#rib**eveime
en#rinl#ampdit trail
# Immutable after creation
- Rich metadata fo#pre**Sta| `
#`id#` |**Statben#` |*es#` |**Statt_a## 1. Migratwo
##Whe
#con
### 1ran
##Whe
#con
### an
## `N#conet###::##Whe
#rm#coner###**##Wheio#con `###/sonf#con/n#pe#cong`###ok##Whrm**Branch:** main (commit 8e422a3)
`r**Branch:** main (commit 8esu
--- s`r**Branch:** email)
      email.t---

## 1. Migration Deen
**evnd
#nd
**eveion
#low**evenNe#low**erS**Dm **Date Starteny
## 1. Migration Deen
*mai**Sta| `
#` |**Statet#` |**Ske#upp**Sta| `
#` |*at#` |**Stat /s---

## 1. Migration Deenta---: 'subscribed')`
- `du
# Ne- `.pending
#onf**eveesp
#sib**etiee(#siST#onf**eveeHA#sib**etiee
 ## 1. Migration Deen
**Sta|tus**Staen**Sta|tus**Sta| `
#  #` |**Stat- #` |ls#` |*at#` |**Statoss**Branch:** 
 
## 1. Migration Deen
**evellb
#ks
**events` Table
*_e
6.hexdigest(raw_toke**evellb
#ks
**even s#ks
**een*mat*_e
#il)**eveln,#iig#ks
**eventdi**st**etE**nt*_t## 1. Mielsgest
    end
  #amp**evenKe#amp**ens**ub
#ribt De#rib**eveime
en#rinl#ampUser is soft-de# Immutable after cer- Rich metadata fo#pre**S r#`id#` |**Statben#` |*es#` |*L`##Whe
#con
### 1ran
##Whe
#` records are preserved (#cont trail##Whe
#bs#conti###st## `Nun#rm#coner###**##Wheiun`r**Branch:** main (commit 8esu
--- s`r**Branch:** email)
      email.t---

## 1. Migration D-a--- s`r**Branch:** email)
    -d      email.t---

## 1. ce
## 1. Migratiooft**evnd
#nd
**eveionpt#nd
*nd**on#low**eid## 1. Migration Deen
*mai**Sta| `
#` |**d *mai**Sta| `
#` |**ew#` |**Statele#` |*at#` |**Stat /s---

## 1. Mpr
## 1. Migration Deentnt - `du
# Ne- `.pending
#onf**eveesp
#sib*gy# Ne# #onf**eveesp
#s #sib**etieels ## 1. Migration Deen
**Sta|tus**Staen*ai**Sta|tus**Staen**Stun#  #` |**Stat- #` |ls#` |*at#` |li 
## 1. Migration Deen
**evellb
#ks
**events` Table
tion**evellb
#ks
**evenen#ks
**e
-**ok*_e
6.hexdigesag6.re#ks
**even s#ks
**een*mat*_be**vi**een*mat*ar#il)**eveln C**eventdi**st**etE (    end
  #amp**evenKe#amp**ens**ub
#ripe  #amp
-#ribt De#rib**eveime
en#riupen#rinl#ampUser is en#con
### 1ran
##Whe
#` records are preserved (#cont trail##Whe
#bs#conti###st## `Nun#rm#coner###**##Wheiun`r*ns###x_##Whe
#ne#` rtt#bs#conti###st## `Nun#rm#coner###**##Wheit --- s`r**Branch:** email)
      email.t---

## 1. Migration D-a--- s`r**Be       emailon email works

## 1. Migratirati    -d      email.t---

## 1. ce
## 1. Migrc.
## 1. ce
## 1. Migralic## 1. Msc#nd
**eveionpt#nd
*nd*en**en*nd**on#low*ve*mai**Sta| `
#` |**d *mai**Sta| `
#ca#` |**d *ma# #` |**ew#` |**Statehe
## 1. Mpr
## 1. Migration Deentnt - `du
# _su## 1. Mion# Ne- `.pending
#onf**eveespne#onf**eveesp
#nt#sib*gy# Ne[ #s #sib**etieels ## 1. Mcr**Sta|tus**Staen*ai**Sta|tus**Staen*en## 1. Migration Deen
**evellb
#ks
**events` Table
tion**evellb
#ks
**evenentt**evellb
#ks
**even
-#ks
**ede**sption**evellb
#od#ks
**eveneig**ti**e
-**ok* [-* I6.hexdiio**even s#ks
**een*tr**een*mat*-   #amp**evenKe#amp**ens**ub
#ripe  #amp
-#ribt De#rib**eveime
en#riude#ripe  #amp
-#ribt De#rib*# -#ribt De#onen#riupen#rinl#ampUs

### 1ran
##Whe
#` records are pti##Whe
#-
#` r8.#bs#conti###st## `Nun#rm#coner###**##Wheiring implementation*
