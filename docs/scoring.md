# Profile match and eligibility

Code: `backend/src/main/java/com/jobdrive/match/` (`Eligibility`, `MatchScorer`). Both are pure functions with unit tests in `MatchScorerTest`.

## 1. Eligibility gate (pass/fail)

A role can set four rules. An empty rule means "anyone".

| Rule | Passes when |
|---|---|
| Degrees | the seeker's degree code is in the list (a seeker who chose "Other" passes only when the list is empty) |
| Branches | the seeker's branch code is in the list |
| Batch years | the seeker's year of passing is in the list |
| Minimum percentage | aggregate ≥ minimum |

Each failed rule produces one plain sentence, for example *"This role needs at least 80% aggregate. You have 65%."* The seeker sees every reason, and the server refuses the enrollment with `NOT_ELIGIBLE` and the same reasons.

## 2. Profile match (0–100)

Shown only when the seeker has uploaded a CV. It is labelled **"profile match"** in the app: it measures overlap with what the recruiter asked for, not the chance of being hired.

| Component | Weight | Value (0–1) |
|---|---|---|
| Required skills | 50% | required skills the seeker has ÷ required skills |
| Preferred skills | 20% | preferred skills the seeker has ÷ preferred skills |
| Experience fit | 15% | min(1, seeker months ÷ role minimum months); a minimum of 0 = 1 |
| Keyword overlap | 15% | role keywords found in the CV text ÷ role keywords |

`score = round(100 × Σ(value × weight) ÷ Σ(weights that apply))`

A component that has nothing to measure (no preferred skills, no keywords, or a CV without extractable text) is left out, and its weight is shared by the others in proportion (D-13). The score therefore always spans 0–100.

**Seeker skills** are the visible tags: the ones found in the CV plus the ones the seeker added, minus the ones they removed.

**Keywords** (D-14) come from the role name and role description (the drive description when the role has none): lower-cased, split on anything that isn't a letter, digit, `+` or `#`, words under 3 characters and a short stop-word list dropped, no stemming.

### Worked example

Role: required Java, SQL · preferred Spring, Docker · minimum 12 months · keywords {java, developer, microservices, banking}.
Seeker: tags Java, Spring · 6 months · CV mentions "java" and "microservices".

| Component | Value | × weight |
|---|---|---|
| Required | 1/2 = 0.50 | 0.250 |
| Preferred | 1/2 = 0.50 | 0.100 |
| Experience | 6/12 = 0.50 | 0.075 |
| Keywords | 2/4 = 0.50 | 0.075 |
| **Score** | | **50** |

The app shows the matched skills (Java, Spring) and the missing ones (SQL required; Docker preferred) under the score.

## 3. Browse order

With a CV, drives are sorted by the best score among roles the seeker is eligible for, then by date. Without a CV, or with `sort=date`, by date. Filters: role or title text, venue city, date range, "eligible only".

## 4. Recruiter override (Phase 2)

A recruiter may set an override score (0–100) on an enrollment, with a reason. The original score is kept; both are shown, and the change is written to the audit log.
