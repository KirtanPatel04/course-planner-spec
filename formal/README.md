# Formal specification: the TIME_CONFLICT rule (Alloy)

**Requirement formalized:** when a Draft Schedule contains two Course Sections whose meetings overlap on a shared day, the system flags both sections with `TIME_CONFLICT`, and no other section gets that flag (spec.md FR-003, FR-011, AC-004).

**Language:** Alloy 6. **File:** [`time_conflict.als`](time_conflict.als).

## How to run

1. Download the Alloy Analyzer 6 (`org.alloytools.alloy.dist.jar`) from https://alloytools.org and open `time_conflict.als`.
2. Choose *Execute → Execute All*. Every command has an `expect` value, so the Analyzer marks any command whose result is different from the expected one.
3. `run ShowConflict` and `run AC004_BothFlagged` open example instances in the visualizer.

Times are 15-minute slots counted from 12:00 PM (5:30 PM = 22, 6:45 PM = 27), so the commands use `7 Int` (−64 to 63).

## Task 1: candidate requirements

Prompt used: *"Review spec.md. List the requirements in it that would be good candidates for a small formal model in Alloy: requirements about relationships between entities, uniqueness, overlap, ownership or state changes. For each candidate give: the requirement in one sentence, the entities involved, and any ambiguity in the English that a formal model would have to resolve."*

| # | Requirement | Entities | Ambiguity a model must resolve |
|---|---|---|---|
| 1 | **Sections in one schedule must not overlap in time; both sides of a conflict are flagged** (FR-003, FR-011, AC-004) | Draft Schedule, Course Section, meeting days and times | Does a section ending at 6:45 conflict with one starting at 6:45? Can a section have different times on different days? Do sections with no meeting times, or Cancelled sections, conflict? |
| 2 | At most one schedule per Term may be Submitted, Approved, or later (Draft Schedule, AC-014) | Student, Draft Schedule, Term, status | Is Returned "later"? It comes after Approved in the transitions but behaves like Draft (test_plan.md G-6). |
| 3 | Status changes follow only the allowed transitions, and enrollment happens at most once (FR-017, FR-020, NFR-002) | Draft Schedule, Advisor Decision, Enrollment Record | What happens to a Submitted schedule when revalidation fails? FR-015 only says what happens to Approved ones. |
| 4 | An advisor may act only on assigned students (FR-019) | Advisor, Student, assignment | What if the assignment changes while a schedule is Submitted? |
| 5 | A prerequisite is satisfied if completed, or in progress in a term ending before the target term begins (Course History) | Course, Term, Course History | Terms that overlap (summer sessions); does a failed in-progress course still count? |

I chose #1 because it is about overlap, and test_plan.md already listed it as an open question (G-1). architecture.md answered that question, but spec.md never did.

## Task 2: prompt used to generate the model

> Review spec.md. Write an Alloy model for this requirement: when a Draft Schedule contains two Course Sections whose meetings overlap on a shared day, the system flags both sections with TIME_CONFLICT.
>
> Requirements:
> - Add a comment above every statement explaining which sentence of the specification it comes from.
> - List every assumption you made that the specification does not state.
> - Use only the entities and relations needed for this requirement.
> - Represent times as integers (slots) with a start and an end, and say whether the interval is closed or half-open.
> - Express the requirement in a fact or predicate, and write an assert that states the property it should guarantee.
> - Include a run command that shows an example instance, and a check command for the assert.
> - Add `expect` to every command, and include at least two cases that should be accepted and two that should be rejected, including a back-to-back case and an overlapping case.

The last line is not part of the course's Alloy prompt. I took it from the CafeOBJ prompt so that the Alloy model also tests the boundary cases.

## Assumptions the model had to make (A1–A9)

| # | Assumption | Was it in spec.md? | Now |
|---|---|---|---|
| A1 | Meetings are half-open `[start, end)`, so back-to-back sections do **not** conflict | No (G-1). Only architecture.md decided it | Added to spec.md (Time Conflict, AC-036) |
| A2 | Two sections can conflict only if they share at least one day | Implied by AC-004 only | Stated in Time Conflict |
| A3 | A section can have several meeting patterns (lecture + lab); a conflict in any pair counts | No: "meeting days and times" | Course Section rewritten, lecture+lab test added |
| A4 | A section with no meetings (online, TBA) never conflicts | No | Course Section, Time Conflict, AC-037 |
| A5 | Section status is ignored: a Full or Cancelled section is still checked | No | Stated in Time Conflict (matches validator.ts) |
| A6 | A section never conflicts with itself, and appears in a schedule at most once | Implied by "a set" | Unchanged (already implied) |
| A7 | Only sections in the same schedule are compared | Implied by "for one Term" | Stated in Time Conflict ("in the same Draft Schedule") |
| A8 | A conflict is **flagged, not rejected**: adding a conflicting section succeeds | Implied by AC-004 only | Stated in FR-003 |
| A9 | Every section meets for the whole Term (partial-term sessions are not modeled) | No: the spec has no partial-term dates | Stated in Time Conflict |

A further modelling choice: AC-004's 8:40 PM is not on a 15-minute slot, so the model rounds it up to 8:45 PM (slot 35). The overlap result is the same.

## Run results

Run in Alloy Analyzer 6.2.0 (SAT4J solver), *Execute All*, after the fix described under "What the AI got wrong". **All 16 commands gave the expected result.**

| Command | Expected | Actual |
|---|---|---|
| `run ShowConflict` | instance || Instance found, as expected |
| `run AC004_BothFlagged` | instance || Instance found, as expected |
| `run AC004_Overlap_Unflagged_Rejected` (rejected: overlap) | no instance || No instance found, as expected |
| `run AC036_BackToBack_Clean` | instance || Instance found, as expected |
| `run AC036_BackToBack_Flagged_Rejected` (rejected: back-to-back) | no instance || No instance found, as expected |
| `run DifferentDays_Clean` | instance || Instance found, as expected |
| `run AC037_Online_Flagged_Rejected` (rejected) | no instance || No instance found, as expected |
| `run LabMeetingConflict` | instance || Instance found, as expected |
| `run SingleSection_Flagged_Rejected` (rejected) | no instance || No instance found, as expected |
| `run AC038_RemoveClearsFlag` | instance || Instance found, as expected |
| `check BothSectionsFlagged` | no counterexample || No counterexample found, as expected |
| `check BackToBackNotConflict` | no counterexample || No counterexample found, as expected |
| `check OverlapMeansSharedSlot` | no counterexample || No counterexample found, as expected |
| `check NoFlagMeansNoSharedSlot` | no counterexample || No counterexample found, as expected |
| `check AddIsMonotoneAndPaired` | no counterexample || No counterexample found, as expected |
| `check RemoveNeverAddsFlags` | no counterexample || No counterexample found, as expected |

### Cross-check against the implementation

The decisions the model forced were also checked against the real validator, with four new tests in `tests/schedule.test.ts` ("Time Conflict definition"): AC-036 back-to-back, AC-037 online section, AC-038 removal, and lecture+lab. All four pass without code changes, so `src/modules/validator.ts` already behaved this way. Only spec.md was silent.

## Changes to spec.md

- **Course Section:** "meeting days and times" is now *zero or more meeting patterns*, each with a set of days, one start time and one end time. A section with no patterns (online/TBA) has no meeting times (A3, A4).
- **New Domain Model entry, Time Conflict:** two different sections in the same schedule conflict when some pattern of each shares a day and their half-open times overlap. Back-to-back is not a conflict, sections with no meeting times never conflict, status is ignored, and partial-term sections count as full-term (A1, A2, A4, A5, A7, A9).
- **FR-003:** a conflicting section is still added; it and every section it conflicts with are flagged, and the flag goes away once nothing conflicts with it (A8).
- **New acceptance criteria:** AC-036 (back-to-back), AC-037 (online section), AC-038 (removing clears the other flag).
- **test_plan.md:** G-1 marked resolved.

## Write-up

**Requirement formalized.** The TIME_CONFLICT rule (FR-003, FR-011, AC-004): two sections in the same draft schedule that meet on a shared day at overlapping times are both flagged, and no other section is.

**What the AI got right.**
- It picked a requirement with a real open question: test_plan.md gap G-1 on back-to-back classes.
- It stated the interval convention (half-open) explicitly and used the standard overlap test `s1 < e2 and s2 < e1`. A `check` then verifies that test against a "share a time slot" definition.
- It cited a spec sentence or an assumption in a comment above every statement.
- Every decision it made matched what `validator.ts` already does. The four new tests show this.
- It modeled add and remove as operations, so properties such as "adding never clears a flag" and "removing never adds a flag" could be checked, not only static schedules.

**What the AI got wrong or had to fix.**
- *Fact vs. predicate (semantic).* The course's Alloy prompt says to express the requirement "in a fact or predicate", and the CafeOBJ version says to add "only if the requirement would still hold". Either reading of the requirement as "no overlaps allowed" is wrong for this spec. AC-004 adds the conflicting section and flags it, so a fact saying "no two sections overlap" would make AC-004's own scenario impossible. The requirement is a relationship between overlap and the flag set, written as the predicate `timeConflictRule`. A separate fact applies it only to schedules the system produces.
- *Two inconsistent versions (process).* AI was used in two sessions, a browser chat and Claude Code. They produced two different models of the same rule: one used minutes with `12 Int`, the other 15-minute slots with `7 Int`, with different command names and different numbering for the new acceptance criteria. The browser README also overwrote the project's root README. Everything was merged into one model, one README and one AC numbering by hand, and the root README was restored.
- *Slot rounding.* With 15-minute slots, AC-004's 8:40 PM end time cannot be represented exactly, so the model rounds it to 8:45 PM. This does not change the result, but the model no longer matches the spec's numbers exactly.
- *Unused variable (syntax/compile warning, fixed by hand).* In `sharesSlot` the generated model wrote `some d: m1.days & m2.days, t: Int | ...` but never used `d`. Alloy reported "This variable is unused" and, because it stops on warnings by default, ran none of the commands. The fix split it into `some m1.days & m2.days` and `some t: Int | ...`. After that, every command gave the expected result.
- *Bounded results.* "No counterexample" means none exists within the scopes used (up to 5 sections, meetings and schedules, 7-bit integers). It is not a proof for all sizes, but it covers every case in the acceptance criteria.

**What the model showed about spec.md.** The English said "time conflicts flagged" but never defined a conflict. To write the model we had to decide:
- whether intervals are closed or half-open (the back-to-back case)
- whether sections must share a day
- whether a section can have more than one meeting pattern
- what to do with online/TBA sections that have no times
- whether Cancelled and Full sections still count
- whether a conflicting section is rejected or added and flagged
- whether removing a section clears the other section's flag
- what to do with partial-term sections

None of these was in spec.md. All are now in the new **Time Conflict** definition, the rewritten Course Section entry, FR-003, and AC-036 to AC-038.

**Other ways AI was used.** AI listed the candidate requirements (Task 1). It turned each assumption into a spec.md change and a new acceptance criterion, and it wrote the four regression tests that check the new criteria against the existing implementation.
