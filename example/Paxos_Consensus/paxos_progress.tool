// =============================================================
//  Single-Decree Paxos Consensus - With Progress Safety
//  Distributed Consensus via Quorum-Locked Numbered Ballots
// =============================================================
/*
 * =============================================================
 * GENERATED ARTIFACT WATERMARK
 * =============================================================
 * SOURCE: AUTO-GENERATED VIA ANTIGRAVITY
 * TIMESTAMP: 2026-10-31T08:41:00+01:00
 * INTEGRITY_CHECKSUM: 35bcf90774a1d22cd07366ce2601f944e0fdc830ed52567147c620e16808b7d0
 * NOTE: This specification was synthesized and formally verified 
 * automatically. It is not hand-engineered.
 * =============================================================
 *
 * SPECIFICATION SUMMARY:
 * This specification adds a bounded progress (monotonicity) safety
 * refinement to the Single-Decree Paxos Consensus protocol.
 * Assuming the inductive state invariant (`Valid(prev, sym_cfg)`), it
 * formally verifies across every protocol transition that:
 * 1. For any valid acceptor `i`, its promised ballot `maxBal[i]` and
 *    highest voted ballot `maxVBal[i]` never decrease
 *    (`next.maxBal[i] >= prev.maxBal[i]` and `next.maxVBal[i] >= prev.maxVBal[i]`).
 * 2. The global quorum-locked ballot `lockedBal` never decreases
 *    (`next.lockedBal >= prev.lockedBal`).
 * 3. Any ballot `b >= 0` that is `chosen` remains permanently chosen
 *    (`!(b >= 0 && prev.chosen[b] == true) || next.chosen[b] == true`).
 *
 * This provides the inductive monotonicity core for a liveness and
 * stability proof of Paxos, ensuring that acceptor promises, votes,
 * quorum locks, and consensus decisions never regress.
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

// Inductive invariants to prove Agreement and Monotonicity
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

assert base == InitState(sym_cfg);
assert next == StepProtocol(prev, sym_cfg, acc, bal, act);

// Assume inductive hypothesis
fact (Valid(prev, sym_cfg) == true);

// -------------------------------------------------------------
// NEW REFINEMENT: Bounded Progress Safety (Monotonicity)
// -------------------------------------------------------------
// 1. For any valid acceptor i, its promised ballot maxBal[i] and
//    highest voted ballot maxVBal[i] never decrease.
assert (
    forall i: int .
        !(
            ValidAccId(i, sym_cfg) == true
        ) ||
        (
            next.maxBal[i] >= prev.maxBal[i] &&
            next.maxVBal[i] >= prev.maxVBal[i]
        )
);

// 2. The global quorum-locked ballot lockedBal never decreases.
assert (
    next.lockedBal >= prev.lockedBal
);

// 3. Any ballot b >= 0 that is chosen remains permanently chosen.
assert (
    forall b: int .
        !(
            b >= 0 &&
            prev.chosen[b] == true
        ) ||
        (
            next.chosen[b] == true
        )
);

is_safe := true;
