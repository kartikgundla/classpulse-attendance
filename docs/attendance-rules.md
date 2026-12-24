# ClassPulse — Attendance Calculation Rules & State Machine

All dashboards, summaries, student views, and Excel exports **must** compute metrics through a single centralized calculation engine (`backend/app/services/attendance/`).

## 1. Status Concepts (Kept Strictly Separate)

### 1.1 Session Status (`attendance_sessions.status`)

| Status | Counts in %? | Visible to Students? | Description |
| --- | --- | --- | --- |
| `draft` | No | No | Session created/being edited by CR, not yet finalized. |
| `open` | No | Active smart check-in only (when enabled) | Open for real-time marking or self-service verification. |
| `submitted` | **Yes** | **Yes** | Finalized by CR; eligible records count toward statistics. |
| `locked` | **Yes** | **Yes** | Read-only finalized session (requires authorized reopen). |
| `cancelled` | No | Optional neutral notice | Did not occur; never affects attendance percentages. |

#### Allowed Session Status Transitions

```mermaid
stateDiagram-v2
    [*] --> draft
    draft --> open
    draft --> submitted
    draft --> cancelled
    open --> submitted
    open --> draft
    open --> cancelled
    submitted --> locked
    submitted --> open : authorized reopen (audited)
    submitted --> cancelled : authorized cancel (audited)
    locked --> open : Primary CR reopen with reason (audited)
    cancelled --> draft : Primary CR restore (audited)
```

- Every reopen/cancel transition after `submitted` or `locked` requires an explicit reason and writes an immutable `audit_logs` entry.

### 1.2 Student Attendance Status (`attendance_records.status`)

| Status | Excel Code | UI Color | Default Credit Weight |
| --- | --- | --- | --- |
| `present` | `P` | Green | `1.0` |
| `absent` | `A` | Red | `0.0` |
| `late` | `L` | Amber | Configurable via `attendance_policies.late_credit` (default `1.0` — documented below) |
| `excused` | `E` | Blue / Neutral | Configurable via `attendance_policies.excused_policy` (default `exclude` from denominator) |
| `not_applicable` | `N/A` | Neutral | Excluded from both numerator and denominator |

> **Documented Default Policy Assumptions (Configurable per Class)**
> - **`late_credit` default = `1.0`:** Late counts as attended for percentage purposes while still tracked separately in `late_count` for visibility. Institutions may configure `0.5` or `0.0` in `attendance_policies`.
> - **`excused_policy` default = `exclude`:** Excused sessions (e.g., approved medical/institutional duty) are excluded from `eligible_units` so they neither penalize nor artificially boost percentages. Supported alternatives: `count_as_present`, `count_as_absent`.
> - Policies are stored per class in `attendance_policies` and **never** hardcoded as unchangeable global rules.

## 2. Eligibility Rules

A session `S` is **eligible** for a student `U` if and only if all of the following hold:

1. `S.class_id == U.class_id`.
2. `S.status IN ('submitted', 'locked')`. (`draft`, `open`, and `cancelled` are excluded.)
3. If `S.session_type == 'practical'`:
   - `S.batch_id IS NOT NULL`, **and**
   - `U` belonged to `S.batch_id` (matching `S.subject_id` when the batch is subject-scoped) on `S.session_date` (or current active membership when historical effective dates are not overridden).
   - **Practical sessions for other batches are NEVER counted against `U`.**
4. If `U.enrollment_effective_from` is set, `S.session_date >= U.enrollment_effective_from`.
5. If `U.deactivated_at` / `inactive_effective_date` is set, `S.session_date <= U.inactive_effective_date`. Historical attendance before deactivation is preserved.
6. The student's recorded status is not `not_applicable`, and if `excused_policy == 'exclude'`, not `excused`.

> Missing record handling: When a session is atomically submitted, every eligible student must have an explicit record (`present`, `absent`, `late`, `excused`, or `not_applicable`). Unmarked eligible students block submission until marked or explicitly excluded.

## 3. Formulas & Rounding

For a set of eligible `(session, record)` pairs, where each session has `units = S.counting_units` (integer/numeric `> 0`, default `1`):

- **Total Eligible Units** = $\sum_{\text{eligible}} \text{units}$
- **Attended Eligible Units** = $\sum_{\text{eligible}} (\text{units} \times \text{credit}(\text{record.status}))$
- **Attendance Percentage**:
  $$\text{percentage} = \begin{cases} \text{N/A (null)} & \text{if Total Eligible Units} = 0 \\ \text{round}\left(\frac{\text{Attended Eligible Units}}{\text{Total Eligible Units}} \times 100,\; 2\right) & \text{otherwise} \end{cases}$$

### Critical Integrity Rules
1. **No division by zero:** Zero eligible sessions always returns `null` internally and renders as `"N/A"` in UI and Excel.
2. **Weighted aggregation:** Overall semester, student, and class percentages **must** sum numerators and denominators directly. Never compute an unweighted average of subject percentages when session counts differ.
3. **No intermediate rounding:** Use Python `Decimal` (or high-precision floats rounded only at final presentation) for numerator/denominator accumulation; display rounded to `2` decimal places (`0.00%`).
4. **Threshold comparison:** Compare unrounded ratio (or exact Decimal) against the configured threshold (e.g., `75.00%`), using subject-level lecture/practical overrides when configured, falling back to `classes.attendance_threshold`.
5. **Lecture vs Practical separation:** Lecture and practical counts/percentages are computed independently and combined via unit sums for the overall total.

## 4. Edge Cases Covered by Unit Tests (Phase 4)

- Zero sessions conducted → `null` / `"N/A"`.
- Draft, open, and cancelled sessions excluded.
- Practical session conducted for B1 excluded from B2/B3 students.
- Student belonging to multiple batches counts each relevant batch session once.
- Multi-period weighted lecture (`counting_units = 2`) weighted accurately against single lectures (`counting_units = 1`).
- `late_credit` values: `1.0`, `0.5`, `0.0`.
- `excused_policy` values: `exclude`, `count_as_present`, `count_as_absent`.
- Unweighted average trap: Subject A (1/1 = 100%) + Subject B (0/9 = 0%) = **10.00%**, not 50.00%.
- Inactive student retains pre-deactivation history without penalizing post-deactivation sessions.
- Duplicate submission attempt with same idempotency key does not double-count units.
