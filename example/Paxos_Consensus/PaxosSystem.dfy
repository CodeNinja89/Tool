// ============================================================================
// CHECKSUM: 810897bedb6164528f499ccd71c7511f6a9c688df3711995877e5c5e90a57a67
// NOTE: This file is GENERATED, NOT ENGINEERED.
// If this file is manually modified, the checksum will become invalid.
// ============================================================================

// ============================================================================
// AI Interpretation of the TOOL Specification
// ============================================================================
// The original `.tool` files describe a reactive finite state machine modeling 
// a single-decree Paxos consensus protocol.
// 
// Key aspects of the TOOL language interpreted here:
// 1. Functional State: The 'struct' definitions act as immutable records.
// 2. Oracles as Predicates: 'oracle' blocks define pure logical relations or 
//    functions. Our Dafny implementation maps these directly to 'predicate's.
// 3. Environment Non-determinism: The 'env' declarations (Cfg, AccAt, BalAt, ActionAt) 
//    represent non-deterministic inputs from the environment at each time step.
// 4. Trace & Induction: The 'trace' recursively unfolds the state over time. 
//    The 'program' block performs a 1-step k-induction proof, asserting that 
//    if invariants hold at step t-1 (prev), applying the transition relation 
//    (StepProtocol) guarantees they hold at step t (next).
// 5. Progress/Liveness: `PaxosProgress.dfy` demonstrates that since TOOL 
//    lacks temporal logic (LTL) to prove "eventually" properties natively, it 
//    relies on monotonic ballot progression and persistence of chosen ballots to 
//    prove bounded progress safety instead.
// ============================================================================
// ============================================================================
// Paxos System - Formal Implementation in Dafny
// ============================================================================
// This specification formalizes a Single-Decree Paxos Consensus System using
// identical variable and function names as the original `paxos.tool` spec.

// ------------------------------------------------------------------------
// Static System Configuration
// ------------------------------------------------------------------------
datatype SysConfig = SysConfig(
    numAcc: int,
    propVal: seq<int>
)

// ------------------------------------------------------------------------
// Dynamic Protocol State
// ------------------------------------------------------------------------
datatype PaxosState = PaxosState(
    maxBal: seq<int>,
    maxVBal: seq<int>,
    maxVal: seq<int>,
    chosen: seq<bool>,
    lockedBal: int,
    lockedVal: int
)

// ------------------------------------------------------------------------
// Basic Configuration & Protocol Predicates
// ------------------------------------------------------------------------
predicate ValidAccId(accId: int, cfg: SysConfig) {
    accId > 0 && accId <= cfg.numAcc
}

predicate ValidBallot(b: int, cfg: SysConfig) {
    0 <= b < |cfg.propVal|
}

predicate ValidConfig(cfg: SysConfig) {
    cfg.numAcc > 0 && |cfg.propVal| > 0
}

predicate QuorumVoted(s: PaxosState, cfg: SysConfig, b: int) {
    ValidBallot(b, cfg) && s.lockedBal == b
}

predicate SafeAt(s: PaxosState, cfg: SysConfig, b: int) {
    ValidBallot(b, cfg) &&
    (s.lockedBal == -1 || (b >= s.lockedBal && cfg.propVal[b] == s.lockedVal))
}

// ------------------------------------------------------------------------
// Safety & Invariants
// ------------------------------------------------------------------------
predicate Agreement(s: PaxosState, cfg: SysConfig)
  requires |s.chosen| == |cfg.propVal|
{
    forall b1, b2 :: 0 <= b1 < |cfg.propVal| && 0 <= b2 < |cfg.propVal| && s.chosen[b1] && s.chosen[b2] ==> cfg.propVal[b1] == cfg.propVal[b2]
}

predicate StateInvariant(s: PaxosState, cfg: SysConfig)
  requires |s.maxBal| == cfg.numAcc + 1
  requires |s.maxVBal| == cfg.numAcc + 1
  requires |s.maxVal| == cfg.numAcc + 1
  requires |s.chosen| == |cfg.propVal|
{
    -1 <= s.lockedBal < |cfg.propVal| &&
    (s.lockedBal >= 0 ==> s.lockedVal == cfg.propVal[s.lockedBal]) &&
    (forall i :: 0 < i <= cfg.numAcc ==> s.maxBal[i] >= -1 && -1 <= s.maxVBal[i] < |cfg.propVal| && s.maxBal[i] >= s.maxVBal[i]) &&
    (forall i :: 0 < i <= cfg.numAcc && s.maxVBal[i] >= 0 ==> s.maxVBal[i] <= s.lockedBal && s.maxVal[i] == cfg.propVal[s.maxVBal[i]] && s.maxVal[i] == s.lockedVal) &&
    (forall b :: 0 <= b < |cfg.propVal| && s.chosen[b] ==> b <= s.lockedBal && cfg.propVal[b] == s.lockedVal)
}

predicate Valid(s: PaxosState, cfg: SysConfig)
{
    ValidConfig(cfg) &&
    |s.maxBal| == cfg.numAcc + 1 &&
    |s.maxVBal| == cfg.numAcc + 1 &&
    |s.maxVal| == cfg.numAcc + 1 &&
    |s.chosen| == |cfg.propVal| &&
    Agreement(s, cfg) &&
    StateInvariant(s, cfg)
}

// ------------------------------------------------------------------------
// Protocol Transitions
// ------------------------------------------------------------------------
predicate InitState(cfg: SysConfig, s: PaxosState)
{
    ValidConfig(cfg) &&
    |s.maxBal| == cfg.numAcc + 1 && (forall i :: 0 <= i <= cfg.numAcc ==> s.maxBal[i] == -1) &&
    |s.maxVBal| == cfg.numAcc + 1 && (forall i :: 0 <= i <= cfg.numAcc ==> s.maxVBal[i] == -1) &&
    |s.maxVal| == cfg.numAcc + 1 && (forall i :: 0 <= i <= cfg.numAcc ==> s.maxVal[i] == 0) &&
    |s.chosen| == |cfg.propVal| && (forall b :: 0 <= b < |cfg.propVal| ==> s.chosen[b] == false) &&
    s.lockedBal == -1 &&
    s.lockedVal == 0
}

predicate Phase1b(s: PaxosState, cfg: SysConfig, accId: int, b: int, ns: PaxosState)
  requires |s.maxBal| == cfg.numAcc + 1 && |s.maxVBal| == cfg.numAcc + 1 && |s.maxVal| == cfg.numAcc + 1 && |s.chosen| == |cfg.propVal|
{
    ValidAccId(accId, cfg) &&
    ValidBallot(b, cfg) &&
    b > s.maxBal[accId] &&
    ns.maxBal == s.maxBal[accId := b] &&
    ns.maxVBal == s.maxVBal &&
    ns.maxVal == s.maxVal &&
    ns.chosen == s.chosen &&
    ns.lockedBal == s.lockedBal &&
    ns.lockedVal == s.lockedVal
}

predicate Phase2(s: PaxosState, cfg: SysConfig, accId: int, b: int, ns: PaxosState)
  requires |s.maxBal| == cfg.numAcc + 1 && |s.maxVBal| == cfg.numAcc + 1 && |s.maxVal| == cfg.numAcc + 1 && |s.chosen| == |cfg.propVal|
{
    ValidAccId(accId, cfg) &&
    ValidBallot(b, cfg) &&
    b >= s.maxBal[accId] &&
    SafeAt(s, cfg, b) &&
    ns.maxBal == s.maxBal[accId := b] &&
    ns.maxVBal == s.maxVBal[accId := b] &&
    ns.maxVal == s.maxVal[accId := cfg.propVal[b]] &&
    ns.chosen == s.chosen &&
    ns.lockedBal == b &&
    ns.lockedVal == cfg.propVal[b]
}

predicate Learn(s: PaxosState, cfg: SysConfig, b: int, ns: PaxosState)
  requires |s.maxBal| == cfg.numAcc + 1 && |s.maxVBal| == cfg.numAcc + 1 && |s.maxVal| == cfg.numAcc + 1 && |s.chosen| == |cfg.propVal|
{
    ValidBallot(b, cfg) &&
    QuorumVoted(s, cfg, b) &&
    ns.maxBal == s.maxBal &&
    ns.maxVBal == s.maxVBal &&
    ns.maxVal == s.maxVal &&
    ns.chosen == s.chosen[b := true] &&
    ns.lockedBal == s.lockedBal &&
    ns.lockedVal == s.lockedVal
}

predicate StepProtocol(s: PaxosState, cfg: SysConfig, accId: int, b: int, action: int, ns: PaxosState)
  requires |s.maxBal| == cfg.numAcc + 1 && |s.maxVBal| == cfg.numAcc + 1 && |s.maxVal| == cfg.numAcc + 1 && |s.chosen| == |cfg.propVal|
{
    if (action == 1 && ValidAccId(accId, cfg) && ValidBallot(b, cfg) && b > s.maxBal[accId]) then Phase1b(s, cfg, accId, b, ns)
    else if (action == 2 && ValidAccId(accId, cfg) && ValidBallot(b, cfg) && b >= s.maxBal[accId] && SafeAt(s, cfg, b)) then Phase2(s, cfg, accId, b, ns)
    else if (action == 3 && ValidBallot(b, cfg) && QuorumVoted(s, cfg, b)) then Learn(s, cfg, b, ns)
    else ns == s
}

// ------------------------------------------------------------------------
// Verification Lemmas (Inductive Step Proofs)
// ------------------------------------------------------------------------

// Base Case: The initial state guarantees validity.
lemma InitStateIsValid(cfg: SysConfig, base: PaxosState)
  requires ValidConfig(cfg)
  requires InitState(cfg, base)
  ensures Valid(base, cfg)
{
}

// Inductive Step: Phase1b preserves the system validity.
lemma Phase1bPreservesValidity(prev: PaxosState, next: PaxosState, cfg: SysConfig, accId: int, b: int)
  requires Valid(prev, cfg)
  requires Phase1b(prev, cfg, accId, b, next)
  ensures Agreement(next, cfg)
  ensures StateInvariant(next, cfg)
  ensures Valid(next, cfg)
{
}

// Inductive Step: Phase2 preserves the system validity.
lemma Phase2PreservesValidity(prev: PaxosState, next: PaxosState, cfg: SysConfig, accId: int, b: int)
  requires Valid(prev, cfg)
  requires Phase2(prev, cfg, accId, b, next)
  ensures Agreement(next, cfg)
  ensures StateInvariant(next, cfg)
  ensures Valid(next, cfg)
{
}

// Inductive Step: Learn preserves the system validity.
lemma LearnPreservesValidity(prev: PaxosState, next: PaxosState, cfg: SysConfig, b: int)
  requires Valid(prev, cfg)
  requires Learn(prev, cfg, b, next)
  ensures Agreement(next, cfg)
  ensures StateInvariant(next, cfg)
  ensures Valid(next, cfg)
{
}

// Main Theorem: Unfolding StepProtocol shows it preserves the system validity 
// regardless of the action taken (1: Phase1b, 2: Phase2, 3: Learn, or No-op).
lemma StepProtocolPreservesValidity(prev: PaxosState, next: PaxosState, cfg: SysConfig, accId: int, b: int, action: int)
  requires Valid(prev, cfg)
  requires StepProtocol(prev, cfg, accId, b, action, next)
  ensures Valid(next, cfg)
{
    if (action == 1 && ValidAccId(accId, cfg) && ValidBallot(b, cfg) && b > prev.maxBal[accId]) {
        Phase1bPreservesValidity(prev, next, cfg, accId, b);
    } else if (action == 2 && ValidAccId(accId, cfg) && ValidBallot(b, cfg) && b >= prev.maxBal[accId] && SafeAt(prev, cfg, b)) {
        Phase2PreservesValidity(prev, next, cfg, accId, b);
    } else if (action == 3 && ValidBallot(b, cfg) && QuorumVoted(prev, cfg, b)) {
        LearnPreservesValidity(prev, next, cfg, b);
    } else {
        // No-op / Stutter step: next == prev, which is trivially valid.
    }
}
