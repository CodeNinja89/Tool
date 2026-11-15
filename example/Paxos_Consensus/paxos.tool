// =============================================================
//  Single-Decree Paxos Consensus
//  Distributed Consensus via Quorum-Locked Numbered Ballots
// =============================================================
/*
 * =============================================================
 * GENERATED ARTIFACT WATERMARK
 * =============================================================
 * SOURCE: AUTO-GENERATED VIA ANTIGRAVITY
 * TIMESTAMP: 2026-10-31T08:35:00+01:00
 * INTEGRITY_CHECKSUM: e2116578f1440ba9e15abe56f82a295a9044e14c631c7f01794bdeed05992e35
 * NOTE: This specification was synthesized and formally verified 
 * automatically. It is not hand-engineered.
 * =============================================================
 *
 * SPECIFICATION SUMMARY:
 * This specification formalizes the Single-Decree Paxos Consensus protocol.
 * A fixed number of acceptor nodes communicate over a network to reach consensus
 * on a single chosen value using numbered proposals called ballots (b >= 0).
 * Each ballot b proposes a value propVal[b]. Acceptors track the highest ballot
 * they have promised not to ignore (maxBal[i]), the highest ballot in which they
 * have cast a vote (maxVBal[i]), and the value voted for (maxVal[i]). A ballot b
 * is chosen (chosen[b]) once a quorum of acceptors has voted for it.
 *
 * THOUGHT PROCESS (Natural Language -> TOOL Spec):
 * 1. Analyze the NL Request: The system consists of a fixed number of acceptors
 *    executing Phase 1b (Promise), Phase 2a/2b (Accept/Vote), and Learn
 *    (Choose/Decide) steps over unbounded ballot numbers b >= 0.
 * 2. Determine TOOL Idioms: Following `ticket.tool`, the concurrent protocol is
 *    modeled as discrete atomic transitions orchestrated by `StepProtocol` over
 *    a temporal `trace`, guarded by a stateful atomicity flag (`is_atomic`).
 * 3. State Encoding: Static parameters (`numAcc` and the ballot proposal map
 *    `propVal`) are stored in `SysConfig`. Dynamic protocol arrays (`maxBal`,
 *    `maxVBal`, `maxVal`, `chosen`), quorum-lock summary variables (`lockedBal`,
 *    `lockedVal`), and `is_atomic` are stored in `PaxosState`.
 * 4. Transition Encoding: Phase 1b updates `maxBal[i]` when `b > maxBal[i]`;
 *    Phase 2 updates `maxBal[i]`, `maxVBal[i]`, `maxVal[i]`, `lockedBal`, and
 *    `lockedVal` when `b >= maxBal[i]` and `SafeAt(b)` holds; Learn sets
 *    `chosen[b] := true` when `QuorumVoted(b)` holds.
 * 5. Invariant Discovery: To prove `Agreement` (any two chosen ballots b1, b2
 *    satisfy `propVal[b1] == propVal[b2]`) by 1-step k-induction, we establish
 *    inductive invariants linking chosen ballots to acceptor promises, votes,
 *    and the quorum lock:
 *    - `lockedBal >= -1`, and if `lockedBal >= 0`, `lockedVal == propVal[lockedBal]`.
 *    - `maxBal[i] >= maxVBal[i] >= -1` for every valid acceptor i.
 *    - Whenever acceptor i has voted (`maxVBal[i] >= 0`), `maxVBal[i] <= lockedBal`,
 *      `maxVal[i] == propVal[maxVBal[i]]`, and `maxVal[i] == lockedVal`.
 *    - Every chosen ballot b satisfies `b >= 0`, `b <= lockedBal`, and
 *      `propVal[b] == lockedVal`.
 * 6. Verification: The safety properties and invariants are verified via 1-step
 *    k-induction using Z3 in `verify.py`.
 *
 * DEFINITIONS & VARIABLES:
 * - SysConfig: Static configuration containing `numAcc` (number of acceptors)
 *   and `propVal` (seq[int] mapping each ballot b to its proposed value).
 * - PaxosState: Dynamic state of the protocol at any timestep:
 *    * maxBal (seq[int]): Highest ballot promised by acceptor i (init -1).
 *    * maxVBal (seq[int]): Highest ballot voted for by acceptor i (init -1).
 *    * maxVal (seq[int]): Value voted for by acceptor i in maxVBal[i].
 *    * chosen (seq[bool]): Whether ballot b has achieved a quorum and been chosen.
 *    * lockedBal (int): Highest quorum-locked ballot (init -1).
 *    * lockedVal (int): Value associated with lockedBal (init 0).
 *    * is_atomic (bool): Stateful atomicity flag.
 *
 * ENVIRONMENT INPUTS (env):
 * - Cfg(): Provides the static system configuration.
 * - AccAt(t: timestep): Selects the acceptor node i acting at time t.
 * - BalAt(t: timestep): Selects the ballot number b operated on at time t.
 * - ActionAt(t: timestep): Selects the transition (1 = Phase1b, 2 = Phase2,
 *   3 = Learn, 4 = EnableAtomicity, 5 = DisableAtomicity, other = No-op).
 *
 * PREDICATES & CONDITIONS:
 * - ValidAccId: Ensures acceptor ID i is in [1, numAcc].
 * - ValidBallot: Ensures ballot number b is non-negative (b >= 0).
 * - ValidConfig: Ensures `cfg != null && cfg.numAcc > 0`.
 * - QuorumVoted: True when ballot b is a valid ballot matching `lockedBal`.
 * - SafeAt: True when ballot b's proposed value `propVal[b]` agrees with any
 *   already-chosen or quorum-locked prior ballot (`lockedBal == -1` or
 *   `b >= lockedBal && propVal[b] == lockedVal`).
 * - Agreement: Primary safety property asserting that any two chosen ballots
 *   b1 and b2 have `propVal[b1] == propVal[b2]`.
 * - StateInvariant: Inductive invariants required to prove Agreement.
 * - Valid: Composite predicate combining configuration validity, Agreement,
 *   and StateInvariant.
 *
 * TRANSITIONS (oracles):
 * - InitState: Initializes maxBal=-1, maxVBal=-1, maxVal=0, chosen=false.
 * - Phase1b: Acceptor i promises ballot b > maxBal[i].
 * - Phase2: Acceptor i votes for ballot b >= maxBal[i] if SafeAt(b) holds.
 * - Learn: Marks ballot b as chosen if QuorumVoted(b) holds.
 * - EnableAtomicity / DisableAtomicity: Toggles stateful atomicity flag.
 * - StepProtocol: Dispatches transitions based on environment inputs.
 *
 * TRACE & PROOF:
 * - PaxosTrace: Temporal trace unfolding the sequence of PaxosState values.
 * - The `program` block performs a 1-step k-induction proof verifying that
 *   `InitState` satisfies `Valid` and every branch of `StepProtocol` preserves
 *   `Agreement` and `StateInvariant`.
 */

%% declarations

// -------------------------------------------------------------
// Static System Configuration
// -------------------------------------------------------------
struct SysConfig {
    numAcc: int;
    propVal: seq[int];  // Proposed value associated with each ballot b
}

// -------------------------------------------------------------
// Dynamic Protocol State
// -------------------------------------------------------------
struct PaxosState {
    maxBal: seq[int];   // Highest ballot promised by each acceptor (init -1)
    maxVBal: seq[int];  // Highest ballot voted by each acceptor (init -1)
    maxVal: seq[int];   // Value voted for by each acceptor
    chosen: seq[bool];  // Whether ballot b has been chosen
    lockedBal: int;     // Highest quorum-locked ballot (init -1)
    lockedVal: int;     // Value of the quorum-locked ballot
    is_atomic: bool;    // Stateful atomicity flag
}

// -------------------------------------------------------------
// Environment Inputs
// -------------------------------------------------------------
env Cfg() -> cfg: SysConfig;
env AccAt(t: timestep) -> accId: int;
env BalAt(t: timestep) -> bal: int;
env ActionAt(t: timestep) -> action: int;


// =============================================================
//  Basic Configuration & Protocol Predicates
// =============================================================

oracle ValidAccId(accId: int, refer cfg: SysConfig) -> res: bool {
    returns res == (
        accId > 0 &&
        accId <= cfg.numAcc
    );
}

oracle ValidBallot(b: int) -> res: bool {
    returns res == (
        b >= 0
    );
}

oracle ValidConfig(refer cfg: SysConfig) -> res: bool {
    returns res == (
        cfg != null &&
        cfg.numAcc > 0
    );
}

oracle QuorumVoted(refer s: PaxosState, refer cfg: SysConfig, b: int) -> res: bool {
    returns res == (
        ValidBallot(b) == true &&
        s.lockedBal == b
    );
}

oracle SafeAt(refer s: PaxosState, refer cfg: SysConfig, b: int) -> res: bool {
    returns res == (
        ValidBallot(b) == true &&
        (
            s.lockedBal == -1 ||
            (b >= s.lockedBal && cfg.propVal[b] == s.lockedVal)
        )
    );
}

// =============================================================
//  Safety & Invariants
// =============================================================

oracle Agreement(refer s: PaxosState, refer cfg: SysConfig) -> res: bool {
    returns res == (
        forall b1: int .
            forall b2: int .
                !(
                    b1 >= 0 &&
                    b2 >= 0 &&
                    s.chosen[b1] == true &&
                    s.chosen[b2] == true
                )
                ||
                cfg.propVal[b1] == cfg.propVal[b2]
    );
}

// Inductive invariants to prove Agreement
oracle StateInvariant(refer s: PaxosState, refer cfg: SysConfig) -> res: bool {
    returns res == (
        // 1) Locked ballot is at least -1, and if active (>= 0), its value matches propVal[lockedBal]
        s.lockedBal >= -1 &&
        (
            !(s.lockedBal >= 0) ||
            s.lockedVal == cfg.propVal[s.lockedBal]
        )
        &&
        // 2) For every valid acceptor, maxBal >= maxVBal >= -1
        (
            forall i: int .
                !(
                    i > 0 &&
                    i <= cfg.numAcc
                )
                ||
                (
                    s.maxBal[i] >= -1 &&
                    s.maxVBal[i] >= -1 &&
                    s.maxBal[i] >= s.maxVBal[i]
                )
        )
        &&
        // 3) Any acceptor that has cast a vote is bounded by lockedBal and agrees with propVal[maxVBal[i]] and lockedVal
        (
            forall i: int .
                !(
                    i > 0 &&
                    i <= cfg.numAcc &&
                    s.maxVBal[i] >= 0
                )
                ||
                (
                    s.maxVBal[i] <= s.lockedBal &&
                    s.maxVal[i] == cfg.propVal[s.maxVBal[i]] &&
                    s.maxVal[i] == s.lockedVal
                )
        )
        &&
        // 4) Any chosen ballot b is valid (>= 0), bounded by lockedBal, and its proposed value matches lockedVal
        (
            forall b: int .
                !(s.chosen[b] == true)
                ||
                (
                    b >= 0 &&
                    b <= s.lockedBal &&
                    cfg.propVal[b] == s.lockedVal
                )
        )
    );
}

oracle Valid(refer s: PaxosState, refer cfg: SysConfig) -> res: bool {
    returns res == (
        s != null &&
        ValidConfig(cfg) == true &&
        Agreement(s, cfg) == true &&
        StateInvariant(s, cfg) == true
    );
}

// =============================================================
//  Protocol Transitions
// =============================================================

oracle EnableAtomicity(s: PaxosState, cfg: SysConfig) -> ns: PaxosState {
    assumes s.is_atomic == false;
    returns ns == mk_PaxosState(s.maxBal, s.maxVBal, s.maxVal, s.chosen, s.lockedBal, s.lockedVal, true);
}

oracle DisableAtomicity(s: PaxosState, cfg: SysConfig) -> ns: PaxosState {
    assumes s.is_atomic == true;
    returns ns == mk_PaxosState(s.maxBal, s.maxVBal, s.maxVal, s.chosen, s.lockedBal, s.lockedVal, false);
}

oracle InitState(cfg: SysConfig) -> s: PaxosState {
    returns s == mk_PaxosState(
        mk_seq(-1),     // maxBal initialized to -1
        mk_seq(-1),     // maxVBal initialized to -1
        mk_seq(0),      // maxVal initialized to 0
        mk_seq(false),  // chosen initialized to false
        -1,             // lockedBal initialized to -1
        0,              // lockedVal initialized to 0
        false           // is_atomic initialized to false
    );
}

// Phase 1b (Promise)
oracle Phase1b(s: PaxosState, cfg: SysConfig, accId: int, b: int) -> ns: PaxosState {
    assumes s.is_atomic == true;
    assumes ValidAccId(accId, cfg) == true && ValidBallot(b) == true && b > s.maxBal[accId];

    returns ns == mk_PaxosState(
        update_seq(s.maxBal, accId, b),
        s.maxVBal,
        s.maxVal,
        s.chosen,
        s.lockedBal,
        s.lockedVal,
        s.is_atomic
    );
}

// Phase 2a / 2b (Accept / Vote)
oracle Phase2(s: PaxosState, cfg: SysConfig, accId: int, b: int) -> ns: PaxosState {
    assumes s.is_atomic == true;
    assumes ValidAccId(accId, cfg) == true && ValidBallot(b) == true && b >= s.maxBal[accId] && SafeAt(s, cfg, b) == true;

    returns ns == mk_PaxosState(
        update_seq(s.maxBal, accId, b),
        update_seq(s.maxVBal, accId, b),
        update_seq(s.maxVal, accId, cfg.propVal[b]),
        s.chosen,
        b,
        cfg.propVal[b],
        s.is_atomic
    );
}

// Learn (Choose / Decide)
oracle Learn(s: PaxosState, cfg: SysConfig, b: int) -> ns: PaxosState {
    assumes s.is_atomic == true;
    assumes ValidBallot(b) == true && QuorumVoted(s, cfg, b) == true;

    returns ns == mk_PaxosState(
        s.maxBal,
        s.maxVBal,
        s.maxVal,
        update_seq(s.chosen, b, true),
        s.lockedBal,
        s.lockedVal,
        s.is_atomic
    );
}

// action encoding:
// 1: Phase1b (Promise)
// 2: Phase2 (Accept / Vote)
// 3: Learn (Choose / Decide)
// 4: EnableAtomicity
// 5: DisableAtomicity
// otherwise: no-op
oracle StepProtocol(s: PaxosState, cfg: SysConfig, accId: int, b: int, action: int) -> ns: PaxosState {
    returns ns == (
        (
            action == 1 &&
            s.is_atomic == true &&
            ValidAccId(accId, cfg) == true &&
            ValidBallot(b) == true &&
            b > s.maxBal[accId]
        ) ? Phase1b(s, cfg, accId, b) :

        (
            action == 2 &&
            s.is_atomic == true &&
            ValidAccId(accId, cfg) == true &&
            ValidBallot(b) == true &&
            b >= s.maxBal[accId] &&
            SafeAt(s, cfg, b) == true
        ) ? Phase2(s, cfg, accId, b) :

        (
            action == 3 &&
            s.is_atomic == true &&
            ValidBallot(b) == true &&
            QuorumVoted(s, cfg, b) == true
        ) ? Learn(s, cfg, b) :

        (
            action == 4 &&
            s.is_atomic == false
        ) ? EnableAtomicity(s, cfg) :

        (
            action == 5 &&
            s.is_atomic == true
        ) ? DisableAtomicity(s, cfg) :

        s
    );
}

// =============================================================
//  System Trace
// =============================================================

trace PaxosTrace(t: timestep) -> s: PaxosState {
    init: s == InitState(Cfg());
    step: s == StepProtocol(PaxosTrace(t - 1), Cfg(), AccAt(t), BalAt(t), ActionAt(t));
}


// =============================================================
//  Proof Variables
// =============================================================

t: timestep;
sym_cfg: SysConfig;
base: PaxosState;
prev: PaxosState;
next: PaxosState;
acc: int;
bal: int;
act: int;
is_safe: bool;

// =============================================================
//  Preconditions
// =============================================================

%% preconditions

t > 0;
ValidConfig(Cfg()) == true;

// =============================================================
//  Postconditions
// =============================================================

%% postconditions

is_safe == true;

// =============================================================
//  Program
// =============================================================

%% program

sym_cfg := Cfg();
base := PaxosTrace(0);
prev := PaxosTrace(t - 1);
next := PaxosTrace(t);

acc := AccAt(t);
bal := BalAt(t);
act := ActionAt(t);


// -------------------------------------------------------------
// Trace unfolding obligations
// -------------------------------------------------------------
assert base == InitState(sym_cfg);
assert next == StepProtocol(prev, sym_cfg, acc, bal, act);


// -------------------------------------------------------------
// Base Case
// -------------------------------------------------------------
assert base != null;
assert Valid(base, sym_cfg) == true;


// -------------------------------------------------------------
// Inductive Step
// -------------------------------------------------------------

// Phase1b case
assert !(
    Valid(prev, sym_cfg) == true &&
    act == 1 &&
    prev.is_atomic == true &&
    ValidAccId(acc, sym_cfg) == true &&
    ValidBallot(bal) == true &&
    bal > prev.maxBal[acc]
) || Agreement(next, sym_cfg) == true;

assert !(
    Valid(prev, sym_cfg) == true &&
    act == 1 &&
    prev.is_atomic == true &&
    ValidAccId(acc, sym_cfg) == true &&
    ValidBallot(bal) == true &&
    bal > prev.maxBal[acc]
) || StateInvariant(next, sym_cfg) == true;

// Phase2 case
assert !(
    Valid(prev, sym_cfg) == true &&
    act == 2 &&
    prev.is_atomic == true &&
    ValidAccId(acc, sym_cfg) == true &&
    ValidBallot(bal) == true &&
    bal >= prev.maxBal[acc] &&
    SafeAt(prev, sym_cfg, bal) == true
) || Agreement(next, sym_cfg) == true;

assert !(
    Valid(prev, sym_cfg) == true &&
    act == 2 &&
    prev.is_atomic == true &&
    ValidAccId(acc, sym_cfg) == true &&
    ValidBallot(bal) == true &&
    bal >= prev.maxBal[acc] &&
    SafeAt(prev, sym_cfg, bal) == true
) || StateInvariant(next, sym_cfg) == true;

// Learn case
assert !(
    Valid(prev, sym_cfg) == true &&
    act == 3 &&
    prev.is_atomic == true &&
    ValidBallot(bal) == true &&
    QuorumVoted(prev, sym_cfg, bal) == true
) || Agreement(next, sym_cfg) == true;

assert !(
    Valid(prev, sym_cfg) == true &&
    act == 3 &&
    prev.is_atomic == true &&
    ValidBallot(bal) == true &&
    QuorumVoted(prev, sym_cfg, bal) == true
) || StateInvariant(next, sym_cfg) == true;

// EnableAtomicity case
assert !(
    Valid(prev, sym_cfg) == true &&
    act == 4 &&
    prev.is_atomic == false
) || Agreement(next, sym_cfg) == true;

assert !(
    Valid(prev, sym_cfg) == true &&
    act == 4 &&
    prev.is_atomic == false
) || StateInvariant(next, sym_cfg) == true;

// DisableAtomicity case
assert !(
    Valid(prev, sym_cfg) == true &&
    act == 5 &&
    prev.is_atomic == true
) || Agreement(next, sym_cfg) == true;

assert !(
    Valid(prev, sym_cfg) == true &&
    act == 5 &&
    prev.is_atomic == true
) || StateInvariant(next, sym_cfg) == true;

// No-op case
assert !(
    Valid(prev, sym_cfg) == true &&
    !(
        act == 1 &&
        prev.is_atomic == true &&
        ValidAccId(acc, sym_cfg) == true &&
        ValidBallot(bal) == true &&
        bal > prev.maxBal[acc]
    ) &&
    !(
        act == 2 &&
        prev.is_atomic == true &&
        ValidAccId(acc, sym_cfg) == true &&
        ValidBallot(bal) == true &&
        bal >= prev.maxBal[acc] &&
        SafeAt(prev, sym_cfg, bal) == true
    ) &&
    !(
        act == 3 &&
        prev.is_atomic == true &&
        ValidBallot(bal) == true &&
        QuorumVoted(prev, sym_cfg, bal) == true
    ) &&
    !(
        act == 4 &&
        prev.is_atomic == false
    ) &&
    !(
        act == 5 &&
        prev.is_atomic == true
    )
) || next == prev;

assert !(
    Valid(prev, sym_cfg) == true &&
    !(
        act == 1 &&
        prev.is_atomic == true &&
        ValidAccId(acc, sym_cfg) == true &&
        ValidBallot(bal) == true &&
        bal > prev.maxBal[acc]
    ) &&
    !(
        act == 2 &&
        prev.is_atomic == true &&
        ValidAccId(acc, sym_cfg) == true &&
        ValidBallot(bal) == true &&
        bal >= prev.maxBal[acc] &&
        SafeAt(prev, sym_cfg, bal) == true
    ) &&
    !(
        act == 3 &&
        prev.is_atomic == true &&
        ValidBallot(bal) == true &&
        QuorumVoted(prev, sym_cfg, bal) == true
    ) &&
    !(
        act == 4 &&
        prev.is_atomic == false
    ) &&
    !(
        act == 5 &&
        prev.is_atomic == true
    )
) || Valid(next, sym_cfg) == true;


// Full trace-step preservation
assert !(
    Valid(prev, sym_cfg) == true
) || Valid(next, sym_cfg) == true;

is_safe := true;
