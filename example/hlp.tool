/*
=========================================================================
TOOL AUTO-GENERATED SPECIFICATION — PROVENANCE & INTEGRITY WATERMARK
=========================================================================
GENERATED_BY: Antigravity AI Agent
TIMESTAMP_UTC: 2026-12-22T13:49:19Z
REVISION: 2
SOURCE_SPEC: NLSpecs/AUTOSAR_SWS_OS.pdf (Sections 3.1, 7.1.2 [SWS_Os_00001], 7.7.3.1-7.7.3.4 [SWS_Os_00052, SWS_Os_00070, SWS_Os_00369], 7.9.21 [SWS_Os_00801, SWS_Os_00851-00855], 7.9.29 [SWS_Os_00662], 10.2.15 [ECUC_Os_00050], 10.2.23 [ECUC_Os_00075, ECUC_Os_00079], ARTI priority attributes)
INTEGRITY_SHA256: 9d6f662d0a140bbf7e1fbfe5181d9a20620ab4e335da1bb3e9a47433dad60f7b
=========================================================================
REQUIREMENT INTERPRETATION (AUTOSAR SWS OS)
- [SWS_Os_00001] & Sec. 3.1 / 7.1.2: AUTOSAR OS is backward-compatible
  with OSEK/VDX OS (ISO 17356-3), providing fixed priority-based
  scheduling and Resource Management via GetResource / ReleaseResource
  using the OSEK Priority Ceiling Protocol (Highest Locker Protocol).
- Sec. 7.9.21 (Resource handling) & Sec. 7.9.29 [SWS_Os_00662]:
  GetResource enforces mutual exclusion between tasks on the same core
  (offline OS generator check ensures resources are not shared across
  cores) and temporarily raises the calling task's priority to the
  resource's ceiling priority.
- [SWS_Os_00801] & Sec. 7.7.3 (Service Protection): ReleaseResource
  enforces strict ownership / LIFO unlock discipline; releasing an
  unacquired resource or releasing a resource not owned by the caller
  returns E_OS_NOFUNC and performs no state change. Invalid object
  handles return E_OS_ID with no side effects.
- Sec. 10.2.23 [ECUC_Os_00075] (OsTaskPriority), [ECUC_Os_00079]
  (OsTaskResourceRef), and ARTI RunningTaskPriorityRef / TaskPriorityRef:
  Static task priorities are non-negative integers where 0 is lowest and
  larger values indicate higher priority; OsTaskResourceRef statically
  declares eligible tasks; the resource ceiling priority is the maximum
  static priority among all eligible tasks; a task's active priority may
  temporarily exceed its static priority while holding the resource and
  must be restored upon release.

MODELING & DESIGN DECISIONS
- Reactive state machine over discrete timesteps using TOOL struct, env,
  oracle, and trace constructs:
  * HlpState struct tracks: acquired (bool), owner (int; -1 when free),
    holds (seq[bool]; explicit per-task ownership bitmap), active_prio
    (seq[int]; explicit per-task runtime priority map), saved_prio
    (int; pre-acquisition priority saved on GetResource, -1 when free),
    and last_status (int; AUTOSAR StatusType: 0=E_OK, 1=E_OS_ACCESS,
    2=E_OS_NOFUNC, 3=E_OS_ID).
  * Static OS configuration constants: num_tasks, base_prios (seq[int]),
    eligible (seq[bool]), ceiling_prio, and max_eligible_task witness.
  * Unconstrained environment inputs: op(t) (0=idle, 1=GetResource,
    2=ReleaseResource, other=idle) and caller(t) (arbitrary int, so
    out-of-range and ineligible callers are verified as safe no-ops).
  * Non-recursive oracles specify eligibility, transition logic
    (next_state), state invariants, and step-level obligations.
  * Trace hlp_trace(t) defines init (t==0: unacquired, no task holds,
    all active priorities equal base_prios) and step (t>0: next_state).
- Storing explicit per-task holds and active_prio sequences in HlpState
  ensures that forgetting mutex guards, ownership checks, priority boost,
  or priority restoration produces genuine Z3 counterexamples rather than
  being masked by derived read-only expressions.

FORMALIZED PROPERTIES
- Induction over timestep: base case (s_base := hlp_trace(0)) proved
  unconditionally; inductive step (s_prev := hlp_trace(k-1) -> s_curr :=
  hlp_trace(k) for arbitrary k > 0) proved under state_inv(s_prev) with
  0 fact statements.
1. Mutual Exclusion (mutex_ok + step_mutex_ok):
   - State invariant: forall t1, t2. (holds[t1] && holds[t2]) => t1 == t2.
   - Step check: GetResource when already acquired is rejected and leaves
     ownership and holds unchanged.
2. Ownership / Get-Before-Release Discipline (ownership_ok + step_release_ok):
   - State invariant: unacquired <=> owner == -1, saved_prio == -1, and
     forall tid. !holds[tid]; acquired <=> owner is valid & eligible and
     holds[tid] iff tid == owner.
   - Step check: ReleaseResource when unacquired or by a non-owner is
     rejected (E_OS_NOFUNC / E_OS_ID) and treated as a strict no-op;
     ReleaseResource by the current owner succeeds and clears ownership.
3. Priority Ceiling Boost & Restoration (hlp_prio_ok + step_prio_ok):
   - Boost: On valid GetResource, saved_prio records caller's prior
     active priority, caller's active_prio is raised to ceiling_prio,
     and no eligible task has a higher base priority than holder's
     active priority.
   - Restoration: On valid ReleaseResource, holder's active_prio is
     restored to saved_prio (equal to base_prios[caller]); all
     non-holders (and all tasks when unacquired) have active_prio ==
     base_prios (no permanent priority elevation).

SYSTEM ASSUMPTIONS
- Preconditions (OS configurator offline checks, 0 fact statements):
  1. num_tasks >= 1 (at least one configured task).
  2. All valid tasks (0 <= tid < num_tasks) have base_prios[tid] >= 0.
  3. ceiling_prio is the exact maximum base priority among all eligible
     tasks: every valid eligible task satisfies base_prios[tid] <=
     ceiling_prio, and witness max_eligible_task is valid, eligible,
     with base_prios[max_eligible_task] == ceiling_prio.
  4. Arbitrary verification timestep k >= 0.
- Single-core, single-resource abstraction per [SWS_Os_00662] (resources
  are core-local in AUTOSAR OS).

ITERATION & VERIFICATION LOG
- Revision 1: Initial clean-room formalization of HLP / OSEK Priority
  Ceiling Protocol written and verified via `python -X utf8 verify.py
  example/hlp.tool`. Result: `VERDICT: PROVED (unconditional — 0 facts)`
  with 0 syntax/type errors, 0 Z3 counterexamples, 0 tautology warnings,
  all 11 assertions (4 base-case + 7 inductive-step) and all 9
  postconditions proved, and both precondition and post-timeline
  consistency checks passed.
- Mutant sanity checks (run in temporary scratch directory; never left
  in `example/hlp.tool`):
  * Mutant 1 (break mutual exclusion — remove `!s.acquired` guard in
    `can_acquire`): caught as `INVALID` at inductive `mutex_ok(s_curr)`
    (after 4 base assertions passed).
  * Mutant 2a (break ownership / get-before-release — remove `s.owner ==
    tid` guard in `can_release` allowing non-owner release): caught as
    `INVALID` at inductive `ownership_ok(s_curr)` (after 5 assertions).
  * Mutant 2b (break get-before-release — remove `s.acquired` and owner
    guards in `can_release`): caught as `INVALID` at inductive
    `ownership_ok(s_curr)` (after 5 assertions).
  * Mutant 2c (break rejection status on unacquired/non-owner release —
    return `E_OK` instead of `E_OS_NOFUNC`/`E_OS_ID`): caught as
    `INVALID` at inductive `step_release_ok` (after 8 assertions).
  * Mutant 3a (break HLP priority ceiling boost — omit `active_prio`
    boost to `ceiling_prio` on `GetResource`): caught as `INVALID` at
    inductive `hlp_prio_ok(s_curr)` (after 6 assertions).
  * Mutant 3b (break priority restoration on release — omit restoring
    `active_prio` to `prev.saved_prio` on `ReleaseResource`): caught as
    `INVALID` at inductive `hlp_prio_ok(s_curr)` (after 6 assertions).
- Revision 2: Recorded verification and mutant check results in preamble,
  recomputed `TIMESTAMP_UTC` and `INTEGRITY_SHA256`, and re-verified
  `example/hlp.tool` as `VERDICT: PROVED (unconditional — 0 facts)`.
=========================================================================
*/

%% declarations

struct HlpState {
    acquired : bool;
    owner : int;
    holds : seq[bool];
    active_prio : seq[int];
    saved_prio : int;
    last_status : int;
}

const num_tasks : int;
const ceiling_prio : int;
const max_eligible_task : int;
const base_prios : seq[int];
const eligible : seq[bool];

k : timestep;
s_base : HlpState;
s_prev : HlpState;
s_curr : HlpState;

env op(t : timestep) -> code : int;
env caller(t : timestep) -> tid : int;

oracle valid_task(tid : int) -> ok : bool {
    returns ok == (tid >= 0 && tid < num_tasks);
}

oracle can_acquire(s : HlpState, tid : int) -> ok : bool {
    returns ok == (!s.acquired && valid_task(tid) && eligible[tid]);
}

oracle can_release(s : HlpState, tid : int) -> ok : bool {
    returns ok == (s.acquired && valid_task(tid) && s.owner == tid);
}

oracle next_state(prev : HlpState, req_op : int, req_tid : int) -> nxt : HlpState {
    returns nxt == (
        req_op == 1 ? (
            can_acquire(prev, req_tid) ?
                mk_HlpState(
                    true,
                    req_tid,
                    update_seq(prev.holds, req_tid, true),
                    update_seq(prev.active_prio, req_tid, ceiling_prio),
                    prev.active_prio[req_tid],
                    0
                )
            :
                mk_HlpState(
                    prev.acquired,
                    prev.owner,
                    prev.holds,
                    prev.active_prio,
                    prev.saved_prio,
                    valid_task(req_tid) ? 1 : 3
                )
        ) : (
            req_op == 2 ? (
                can_release(prev, req_tid) ?
                    mk_HlpState(
                        false,
                        -1,
                        update_seq(prev.holds, req_tid, false),
                        update_seq(prev.active_prio, req_tid, prev.saved_prio),
                        -1,
                        0
                    )
                :
                    mk_HlpState(
                        prev.acquired,
                        prev.owner,
                        prev.holds,
                        prev.active_prio,
                        prev.saved_prio,
                        valid_task(req_tid) ? 2 : 3
                    )
            ) : (
                mk_HlpState(
                    prev.acquired,
                    prev.owner,
                    prev.holds,
                    prev.active_prio,
                    prev.saved_prio,
                    0
                )
            )
        )
    );
}

trace hlp_trace(step_t : timestep) -> s : HlpState {
    init: s == mk_HlpState(false, -1, mk_seq(false), base_prios, -1, 0);
    step: s == next_state(hlp_trace(step_t - 1), op(step_t), caller(step_t));
}

oracle mutex_ok(s : HlpState) -> ok : bool {
    returns ok == (
        forall t1 : int . (
            forall t2 : int . ((!s.holds[t1] || !s.holds[t2]) || t1 == t2)
        )
    );
}

oracle ownership_ok(s : HlpState) -> ok : bool {
    returns ok == (
        (
            (!s.acquired && s.owner == -1 && s.saved_prio == -1)
            || (s.acquired && valid_task(s.owner) && eligible[s.owner])
        )
        && (
            forall tid : int . (s.holds[tid] == (s.acquired && tid == s.owner))
        )
    );
}

oracle hlp_prio_ok(s : HlpState) -> ok : bool {
    returns ok == (
        (
            !s.acquired || (
                s.active_prio[s.owner] == ceiling_prio
                && s.saved_prio == base_prios[s.owner]
                && s.active_prio[s.owner] >= base_prios[s.owner]
                && (
                    forall tid : int . (
                        (!valid_task(tid) || !eligible[tid])
                        || base_prios[tid] <= s.active_prio[s.owner]
                    )
                )
            )
        )
        && (
            forall tid : int . (
                (!valid_task(tid) || (s.acquired && tid == s.owner))
                || s.active_prio[tid] == base_prios[tid]
            )
        )
    );
}

oracle state_inv(s : HlpState) -> ok : bool {
    returns ok == (s != null && mutex_ok(s) && ownership_ok(s) && hlp_prio_ok(s));
}

oracle step_mutex_ok(prev : HlpState, curr : HlpState, req_op : int, req_tid : int) -> ok : bool {
    returns ok == (
        !(req_op == 1 && prev.acquired) || (
            curr.last_status != 0
            && curr.acquired
            && curr.owner == prev.owner
            && curr.holds[prev.owner]
            && (forall tid : int . (curr.holds[tid] == prev.holds[tid]))
        )
    );
}

oracle step_release_ok(prev : HlpState, curr : HlpState, req_op : int, req_tid : int) -> ok : bool {
    returns ok == (
        (
            !(req_op == 2 && (!prev.acquired || prev.owner != req_tid)) || (
                curr.last_status != 0
                && curr.acquired == prev.acquired
                && curr.owner == prev.owner
                && curr.saved_prio == prev.saved_prio
                && (
                    forall tid : int . (
                        curr.holds[tid] == prev.holds[tid]
                        && curr.active_prio[tid] == prev.active_prio[tid]
                    )
                )
            )
        )
        && (
            !(req_op == 2 && can_release(prev, req_tid)) || (
                curr.last_status == 0
                && !curr.acquired
                && curr.owner == -1
                && (forall tid : int . (!curr.holds[tid]))
            )
        )
    );
}

oracle step_prio_ok(prev : HlpState, curr : HlpState, req_op : int, req_tid : int) -> ok : bool {
    returns ok == (
        (
            !(req_op == 1 && can_acquire(prev, req_tid)) || (
                curr.last_status == 0
                && curr.saved_prio == prev.active_prio[req_tid]
                && curr.active_prio[req_tid] == ceiling_prio
                && curr.active_prio[req_tid] >= prev.active_prio[req_tid]
                && (
                    forall tid : int . (
                        (!valid_task(tid) || !eligible[tid])
                        || base_prios[tid] <= curr.active_prio[req_tid]
                    )
                )
                && (
                    forall tid : int . (
                        tid == req_tid || curr.active_prio[tid] == prev.active_prio[tid]
                    )
                )
            )
        )
        && (
            !(req_op == 2 && can_release(prev, req_tid)) || (
                curr.last_status == 0
                && curr.active_prio[req_tid] == prev.saved_prio
                && curr.active_prio[req_tid] == base_prios[req_tid]
                && (
                    forall tid : int . (
                        tid == req_tid || curr.active_prio[tid] == prev.active_prio[tid]
                    )
                )
            )
        )
    );
}

%% preconditions

num_tasks >= 1;
max_eligible_task >= 0 && max_eligible_task < num_tasks;
eligible[max_eligible_task];
base_prios[max_eligible_task] == ceiling_prio;
forall tid : int . ((tid < 0 || tid >= num_tasks) || base_prios[tid] >= 0);
forall tid : int . (((tid < 0 || tid >= num_tasks) || !eligible[tid]) || base_prios[tid] <= ceiling_prio);
k >= 0;

%% postconditions

mutex_ok(s_base);
ownership_ok(s_base);
hlp_prio_ok(s_base);
!(k > 0 && state_inv(s_prev)) || mutex_ok(s_curr);
!(k > 0 && state_inv(s_prev)) || ownership_ok(s_curr);
!(k > 0 && state_inv(s_prev)) || hlp_prio_ok(s_curr);
!(k > 0 && state_inv(s_prev)) || step_mutex_ok(s_prev, s_curr, op(k), caller(k));
!(k > 0 && state_inv(s_prev)) || step_release_ok(s_prev, s_curr, op(k), caller(k));
!(k > 0 && state_inv(s_prev)) || step_prio_ok(s_prev, s_curr, op(k), caller(k));

%% program

s_base := hlp_trace(0);
assert mutex_ok(s_base);
assert ownership_ok(s_base);
assert hlp_prio_ok(s_base);
assert state_inv(s_base);

if (k > 0) {
    s_prev := hlp_trace(k - 1);
    s_curr := hlp_trace(k);
    if (state_inv(s_prev)) {
        assert mutex_ok(s_curr);
        assert ownership_ok(s_curr);
        assert hlp_prio_ok(s_curr);
        assert step_mutex_ok(s_prev, s_curr, op(k), caller(k));
        assert step_release_ok(s_prev, s_curr, op(k), caller(k));
        assert step_prio_ok(s_prev, s_curr, op(k), caller(k));
        assert state_inv(s_curr);
    }
}
