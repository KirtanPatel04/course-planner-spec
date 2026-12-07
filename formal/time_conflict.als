/*
 * Formal model of the TIME_CONFLICT rule of the Course Planner (spec.md).
 *
 * Requirement formalized (one sentence):
 *   When a Draft Schedule contains two Course Sections whose meetings overlap on a
 *   shared day, the system flags both sections with TIME_CONFLICT, and no other
 *   section in the schedule gets that flag.
 *
 * Sources: FR-003, FR-011, AC-004, and the Course Section, Draft Schedule and
 * Validation Result entries of the Domain Model.
 *
 * Times are integers ("slots"). One slot = 15 minutes, slot 0 = 12:00 PM, so
 * 5:30 PM = 22, 6:00 PM = 24, 6:45 PM = 27, 8:45 PM = 35.
 * Intervals are HALF-OPEN: a meeting covers [startSlot, endSlot). A meeting that
 * ends at slot 27 and one that starts at slot 27 do NOT overlap.
 *
 * ASSUMPTIONS (not stated in the original spec.md; see formal/README.md)
 *   A1  Meeting intervals are half-open, so back-to-back sections do not conflict
 *       (test_plan.md gap G-1; matches validator.ts).
 *   A2  Two sections can only conflict if they share at least one day.
 *   A3  A section can have several meeting patterns (for example a lecture on
 *       Mon/Wed and a lab on Fri); a conflict on any pair of meetings counts.
 *   A4  A section with no meetings (online or TBA) never conflicts.
 *   A5  Section status does not matter: a Cancelled or Full section still takes
 *       part in conflict checks (it gets its own SECTION_* flag as well).
 *   A6  A section is never in conflict with itself, and a schedule holds a section
 *       at most once (a schedule is a set of sections).
 *   A7  The rule only compares sections inside the same Draft Schedule; sections in
 *       different schedules or terms are never compared.
 *   A8  A conflict is flagged, not rejected: adding a conflicting section succeeds.
 *   A9  All meetings of a section span the whole term (partial-term sessions are
 *       out of scope for this model).
 */
module time_conflict

-- spec.md, Course Section: "Has ... meeting days and times". Days of the week.
abstract sig Day {}
-- spec.md, Course Section: meeting days (the validator uses MON..SUN).
one sig Mon, Tue, Wed, Thu, Fri, Sat, Sun extends Day {}

-- spec.md, Course Section: "Has ... meeting days and times" (one meeting pattern).
sig Meeting {
  -- spec.md, Course Section: "meeting days" (a pattern meets on at least one day).
  days: some Day,
  -- spec.md, Course Section: "meeting ... times" (start of the interval, as a slot).
  startSlot: one Int,
  -- spec.md, Course Section: "meeting ... times" (end of the interval, as a slot).
  endSlot: one Int
} {
  -- Assumption: times are within one day, so slots are not negative.
  startSlot >= 0
  -- Assumption: a meeting has a positive length (AC-003: "6:00 to 7:15 PM").
  startSlot < endSlot
}

-- spec.md, Objects: "Course Section: A specific offering of a Course in a Term."
sig Section {
  -- A3, A4: a section has zero or more meeting patterns.
  meetings: set Meeting
}

-- A3: each meeting pattern belongs to exactly one section (no sharing of atoms).
fact MeetingsBelongToOneSection {
  -- spec.md, Course Section: meeting times are a property of one section.
  all m: Meeting | one meetings.m
}

-- spec.md, Objects: "Draft Schedule: A set of Course Sections a student has selected for one Term."
sig Schedule {
  -- spec.md, Draft Schedule: "A set of Course Sections" (A6: a set, so no duplicates).
  sections: set Section,
  -- spec.md, Validation Result: "A Flag has one or more reason codes"; this is the set
  -- of sections whose Validation Result contains TIME_CONFLICT.
  timeConflictFlagged: set Section
}

-- FR-003: "time conflicts ... flagged". A1, A2: two meetings overlap when they share a
-- day and their half-open intervals intersect.
pred overlaps[m1, m2: Meeting] {
  -- A2: the meetings share at least one day.
  some m1.days & m2.days
  -- A1: half-open intervals [s1,e1) and [s2,e2) intersect iff s1 < e2 and s2 < e1.
  m1.startSlot < m2.endSlot
  m2.startSlot < m1.endSlot
}

-- AC-004: "New section overlaps an existing one". A3, A6: two different sections
-- conflict when any meeting of one overlaps any meeting of the other.
pred conflict[a, b: Section] {
  -- A6: a section never conflicts with itself.
  a != b
  -- A3: any pair of meeting patterns is enough.
  some ma: a.meetings, mb: b.meetings | overlaps[ma, mb]
}

-- FR-011: "validate every draft schedule against ... time conflicts ... and return a
-- Pass or Flag result with reason codes for each section." AC-004: "Then both sections
-- are flagged with TIME_CONFLICT." This is the requirement. It is a PREDICATE, not a
-- fact, so the Analyzer can also look at schedules where it is broken.
pred timeConflictRule[s: Schedule] {
  -- AC-004 + FR-011: a section is flagged iff it conflicts with another section in the
  -- same schedule (A7: only sections of this schedule are compared).
  s.timeConflictFlagged = { a: s.sections | some b: s.sections | conflict[a, b] }
}

-- FR-011: "The system shall validate every draft schedule", so every schedule the
-- system shows obeys the rule. Stated as a fact for the commands below.
fact SystemAppliesRule {
  -- FR-011: the rule holds for every schedule.
  all s: Schedule | timeConflictRule[s]
}

-- FR-002: "add course sections to a weekly calendar view to build a draft schedule".
-- A8: adding always succeeds; the flags are recomputed by SystemAppliesRule.
pred addSection[s, s2: Schedule, x: Section] {
  -- A6: precondition, x is not already in the schedule.
  x not in s.sections
  -- FR-002: the new schedule is the old one plus x.
  s2.sections = s.sections + x
}

-- FR-002 / NFR-006 ("After a student adds or removes a section"): removing a section.
pred removeSection[s, s2: Schedule, x: Section] {
  -- Precondition: x is in the schedule (scheduleManager.removeSection rejects otherwise).
  x in s.sections
  -- NFR-006: the new schedule is the old one without x.
  s2.sections = s.sections - x
}

-- Helper for the back-to-back case (A1): two single-meeting sections on a shared day
-- where the first ends exactly when the second starts.
pred backToBack[a, b: Section] {
  -- A3: one meeting each, to keep the case simple.
  one a.meetings
  one b.meetings
  -- A2: they share a day.
  some a.meetings.days & b.meetings.days
  -- A1: a ends exactly when b starts.
  a.meetings.endSlot = b.meetings.startSlot
}

-- AC-004 setup: "a section meeting Tuesday 5:30 to 6:45 PM" (slots 22-27) and
-- "a section meeting Tuesday 6:00 to 8:40 PM" (slots 24-35, 8:40 rounded up to 8:45).
pred ac004Setup[s: Schedule, a, b: Section] {
  -- AC-004: the schedule holds exactly these two sections.
  a != b
  s.sections = a + b
  -- AC-004: each has one Tuesday meeting.
  one a.meetings and one b.meetings
  a.meetings.days = Tue
  b.meetings.days = Tue
  -- AC-004: "Tuesday 5:30 to 6:45 PM".
  a.meetings.startSlot = 22 and a.meetings.endSlot = 27
  -- AC-004: "Tuesday 6:00 to 8:40 PM".
  b.meetings.startSlot = 24 and b.meetings.endSlot = 35
}

-- Shared-slot meaning of a conflict: there is a day and a 15-minute slot that both
-- meetings occupy. Used to check that the inequality form in overlaps is right.
pred sharesSlot[m1, m2: Meeting] {
  -- A2: some shared day.
  some m1.days & m2.days
  -- A1: some slot t inside both half-open intervals.
  some t: Int |
    m1.startSlot <= t and t < m1.endSlot and m2.startSlot <= t and t < m2.endSlot
}

------------------------------------------------------------------------------
-- ASSERTIONS (properties the rule should guarantee)
------------------------------------------------------------------------------

-- AC-004: "Then BOTH sections are flagged". Conflict must be symmetric for this.
assert BothSectionsFlagged {
  all s: Schedule, a, b: s.sections | conflict[a, b] implies a + b in s.timeConflictFlagged
}

-- A1 (G-1): sections that meet back to back are never flagged for each other.
assert BackToBackNotConflict {
  all a, b: Section | backToBack[a, b] implies not conflict[a, b]
}

-- A1: the inequality form of overlaps means exactly "share a day and a time slot".
assert OverlapMeansSharedSlot {
  all m1, m2: Meeting | overlaps[m1, m2] iff sharesSlot[m1, m2]
}

-- FR-011: a schedule with no TIME_CONFLICT flag has no two sections in the same
-- place on the calendar at the same time.
assert NoFlagMeansNoSharedSlot {
  all s: Schedule | no s.timeConflictFlagged implies
    (all disj a, b: s.sections | no ma: a.meetings, mb: b.meetings | sharesSlot[ma, mb])
}

-- FR-003 / AC-004: adding a section never clears an existing TIME_CONFLICT flag, and
-- the new section is flagged iff some other section got flagged because of it.
assert AddIsMonotoneAndPaired {
  all s, s2: Schedule, x: Section | addSection[s, s2, x] implies {
    s.timeConflictFlagged in s2.timeConflictFlagged
    x in s2.timeConflictFlagged iff some (s2.timeConflictFlagged - x) & { y: s.sections | conflict[x, y] }
  }
}

-- NFR-006 / AC-038: removing a section never adds a TIME_CONFLICT flag.
assert RemoveNeverAddsFlags {
  all s, s2: Schedule, x: Section | removeSection[s, s2, x] implies
    s2.timeConflictFlagged in s.timeConflictFlagged
}

------------------------------------------------------------------------------
-- COMMANDS. 7 Int = slots -64..63, enough for a 12:00 PM to 11:45 PM day.
------------------------------------------------------------------------------

-- Accepted: some schedule with a flagged conflict exists (sanity, not vacuous).
run ShowConflict { some s: Schedule | some s.timeConflictFlagged } for 3 but 7 Int expect 1

-- Accepted: AC-004 as written. Both sections flagged. Expect an instance.
run AC004_BothFlagged {
  some s: Schedule, a, b: Section | ac004Setup[s, a, b] and s.timeConflictFlagged = a + b
} for 3 but 7 Int expect 1

-- Rejected: AC-004 overlapping case with a section left unflagged. Expect NO instance.
run AC004_Overlap_Unflagged_Rejected {
  some s: Schedule, a, b: Section | ac004Setup[s, a, b] and a not in s.timeConflictFlagged
} for 3 but 7 Int expect 0

-- Accepted: AC-036, Tuesday 5:30-6:45 PM then Tuesday 6:45-8:00 PM, nothing flagged.
run AC036_BackToBack_Clean {
  some s: Schedule, disj a, b: Section |
    s.sections = a + b and backToBack[a, b] and a.meetings.days = Tue and b.meetings.days = Tue
    and a.meetings.startSlot = 22 and a.meetings.endSlot = 27 and b.meetings.endSlot = 32
    and no s.timeConflictFlagged
} for 3 but 7 Int expect 1

-- Rejected: the back-to-back case flagged as a conflict. Expect NO instance.
run AC036_BackToBack_Flagged_Rejected {
  some s: Schedule, disj a, b: Section |
    s.sections = a + b and backToBack[a, b] and some s.timeConflictFlagged
} for 3 but 7 Int expect 0

-- Accepted: same times on different days (A2), nothing flagged.
run DifferentDays_Clean {
  some s: Schedule, disj a, b: Section |
    s.sections = a + b and one a.meetings and one b.meetings
    and a.meetings.days = Mon and b.meetings.days = Tue
    and a.meetings.startSlot = b.meetings.startSlot and a.meetings.endSlot = b.meetings.endSlot
    and no s.timeConflictFlagged
} for 3 but 7 Int expect 1

-- Rejected: an online/TBA section (no meetings) flagged (A4). Expect NO instance.
run AC037_Online_Flagged_Rejected {
  some s: Schedule, a: s.sections | no a.meetings and a in s.timeConflictFlagged
} for 3 but 7 Int expect 0

-- Accepted: A3, a lecture+lab section conflicts through its lab meeting only.
run LabMeetingConflict {
  some s: Schedule, disj a, b: Section, lec, lab: Meeting |
    s.sections = a + b and a.meetings = lec + lab and lec != lab and one b.meetings
    and not overlaps[lec, b.meetings] and overlaps[lab, b.meetings]
    and a + b in s.timeConflictFlagged
} for 4 but 7 Int expect 1

-- Rejected: a schedule with a single section flagged (A6). Expect NO instance.
run SingleSection_Flagged_Rejected {
  some s: Schedule | one s.sections and some s.timeConflictFlagged
} for 3 but 7 Int expect 0

-- Accepted: AC-038, removing one of two conflicting sections clears the other's flag.
run AC038_RemoveClearsFlag {
  some s, s2: Schedule, a, b: Section |
    ac004Setup[s, a, b] and removeSection[s, s2, b] and no s2.timeConflictFlagged
} for 3 but 7 Int expect 1

check BothSectionsFlagged     for 5 but 7 Int expect 0
check BackToBackNotConflict   for 5 but 7 Int expect 0
check OverlapMeansSharedSlot  for 4 but 7 Int expect 0
check NoFlagMeansNoSharedSlot for 4 but 7 Int expect 0
check AddIsMonotoneAndPaired  for 5 but 7 Int expect 0
check RemoveNeverAddsFlags    for 5 but 7 Int expect 0
