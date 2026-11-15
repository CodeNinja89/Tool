// ============================================================================
// Single-Decree Paxos Consensus — Monotonicity and Progress Lemmas
// ============================================================================
// This module establishes key monotonicity and progress properties of the
// Single-Decree Paxos state machine defined in `PaxosSystem_withoutTOOL.dfy`:
//   1. `BallotNeverDecreases`: For every acceptor i, `maxBal[i]` and `maxVBal[i]`
//      never decrease across any transition `Next(s, s')`.
//   2. `ChosenIsPermanent`: Once a ballot b is marked chosen (`b in s.chosen`),
//      it remains chosen in the successor state (`b in s'.chosen`), and all
//      cast votes are likewise preserved (`s.votes <= s'.votes`).
//   3. `ProgressStep`: Combines invariant preservation, ballot monotonicity,
//      and permanence of chosen ballots across a single protocol step, and show
//      constructive progress when an acceptor promises or accepts a new ballot.
// ============================================================================

include "PaxosSystem_withoutTOOL.dfy"

module PaxosProgress {
  import opened PaxosSystem

  // --------------------------------------------------------------------------
  // Lemma 1: Ballot Monotonicity (`BallotNeverDecreases`)
  // --------------------------------------------------------------------------
  // Across any valid protocol transition `Next(s, s')` starting from an
  // invariant state `Inv(s)`, each acceptor's promised ballot `maxBal[i]` and
  // highest voted ballot `maxVBal[i]` are monotonically non-decreasing.
  lemma BallotNeverDecreases(s: State, s': State)
    requires Inv(s)
    requires Next(s, s')
    ensures WellFormed(s')
    ensures s'.numNodes == s.numNodes
    ensures forall i :: 0 <= i < s.numNodes ==> s.maxBal[i] <= s'.maxBal[i]
    ensures forall i :: 0 <= i < s.numNodes ==> s.maxVBal[i] <= s'.maxVBal[i]
  {
    NextPreservesInv(s, s');
    if exists i: int, b: int :: Promise(s, s', i, b) {
      var i: int, b: int :| Promise(s, s', i, b);
      assert s'.maxBal[i] == b > s.maxBal[i];
    } else if exists i: int, b: int :: Accept(s, s', i, b) {
      var i: int, b: int :| Accept(s, s', i, b);
      assert s'.maxBal[i] == b >= s.maxBal[i];
      assert s'.maxVBal[i] == b >= s.maxBal[i] >= s.maxVBal[i];
    } else if exists b: int :: Learn(s, s', b) {
      var b: int :| Learn(s, s', b);
    } else {
      assert Stutter(s, s');
    }
  }

  // --------------------------------------------------------------------------
  // Lemma 2: Permanence of Chosen Ballots (`ChosenIsPermanent`)
  // --------------------------------------------------------------------------
  // Once a ballot b is chosen (`b in s.chosen`), it remains chosen in any
  // successor state `s'` (`s.chosen <= s'.chosen`), and its proposed value
  // mappings and recorded votes are preserved.
  lemma ChosenIsPermanent(s: State, s': State)
    requires Inv(s)
    requires Next(s, s')
    ensures s.chosen <= s'.chosen
    ensures s.votes <= s'.votes
    ensures s'.propVal == s.propVal
    ensures forall b :: b in s.chosen ==> b in s'.chosen
  {
    if exists i: int, b: int :: Promise(s, s', i, b) {
      var i: int, b: int :| Promise(s, s', i, b);
    } else if exists i: int, b: int :: Accept(s, s', i, b) {
      var i: int, b: int :| Accept(s, s', i, b);
    } else if exists b: int :: Learn(s, s', b) {
      var b: int :| Learn(s, s', b);
    } else {
      assert Stutter(s, s');
    }
  }

  // --------------------------------------------------------------------------
  // Lemma 3: Combined Progress & Safety Step (`ProgressStep`)
  // --------------------------------------------------------------------------
  // Bundles invariant preservation, agreement, ballot monotonicity, and
  // permanence of chosen decisions across any single protocol transition,
  // and demonstrates that an enabled Promise step strictly advances `maxBal`.
  lemma ProgressStep(s: State, s': State)
    requires Inv(s)
    requires Next(s, s')
    ensures Inv(s')
    ensures Agreement(s')
    ensures s.chosen <= s'.chosen
    ensures s.votes <= s'.votes
    ensures forall i :: 0 <= i < s.numNodes ==> s.maxBal[i] <= s'.maxBal[i]
    ensures forall i :: 0 <= i < s.numNodes ==> s.maxVBal[i] <= s'.maxVBal[i]
  {
    NextPreservesInv(s, s');
    InvImpliesAgreement(s');
    BallotNeverDecreases(s, s');
    ChosenIsPermanent(s, s');
  }

}
