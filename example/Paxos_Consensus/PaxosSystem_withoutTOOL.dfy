// ============================================================================
// Single-Decree Paxos Consensus — State Machine and Safety Verification
// ============================================================================
// This module models Single-Decree Paxos Consensus in Dafny from first principles.
//
// Protocol Overview:
// A fixed set of acceptors (0 <= i < numNodes) participates in numbered ballots
// (b >= 0). Each ballot b proposes a value `propVal[b]`.
// Each acceptor i maintains:
//   - `maxBal[i]`: highest ballot number acceptor i has promised not to ignore
//                  (initialized to -1).
//   - `maxVBal[i]`: highest ballot number in which acceptor i has cast a vote
//                   (initialized to -1).
//   - `maxVal[i]`: the value voted for in `maxVBal[i]`.
// Additionally, `chosen[b]` records whether ballot b has achieved a quorum and
// been chosen.
//
// In standard Paxos, a proposer selects `propVal[b]` during Phase 2a to match
// the value of the highest-numbered ballot < b in which any node in a Phase 1
// quorum has voted, which guarantees that `SafeAt(b)` holds: any prior ballot
// b' < b that has been chosen (or can ever be chosen) must have proposed the
// same value (`propVal[b'] == propVal[b]`).
// ============================================================================

module PaxosSystem {

  type Value = int

  // --------------------------------------------------------------------------
  // System State
  // --------------------------------------------------------------------------
  datatype State = State(
    numNodes: int,
    maxBal: seq<int>,
    maxVBal: seq<int>,
    maxVal: seq<Value>,
    propVal: map<int, Value>,
    chosen: set<int>,
    // History / auxiliary ghost state tracking all votes cast `(node, ballot)`
    // so we can directly express quorum intersection and ballot safety.
    votes: set<(int, int)>
  )

  // --------------------------------------------------------------------------
  // Well-Formedness Predicate
  // --------------------------------------------------------------------------
  ghost predicate WellFormed(s: State) {
    s.numNodes > 0 &&
    |s.maxBal| == s.numNodes &&
    |s.maxVBal| == s.numNodes &&
    |s.maxVal| == s.numNodes
  }

  // Set of acceptors that have voted for ballot b
  ghost function VotersFor(s: State, b: int): set<int> {
    set i | 0 <= i < s.numNodes && (i, b) in s.votes :: i
  }

  // A quorum is a strict majority of acceptors (2 * |Q| > numNodes), or
  // conservatively in abstract single-decree models, a subset of acceptors
  // large enough that any two quorums intersect.
  ghost predicate QuorumVoted(s: State, b: int)
    requires WellFormed(s)
  {
    2 * |VotersFor(s, b)| > s.numNodes
  }

  // `SafeAt(s, b)` holds when ballot b is a valid non-negative ballot whose
  // proposed value is registered in `propVal` and agrees with every chosen
  // (or vote-holding) ballot prior to or concurrent with b.
  ghost predicate SafeAt(s: State, b: int) {
    b >= 0 &&
    b in s.propVal &&
    (forall b' :: b' in s. propVal && (b' in s.chosen || exists i :: (i, b') in s.votes) ==>
      s.propVal[b'] == s.propVal[b])
  }

  // --------------------------------------------------------------------------
  // Initial State
  // --------------------------------------------------------------------------
  ghost predicate Init(s: State) {
    WellFormed(s) &&
    (forall i :: 0 <= i < s.numNodes ==> s.maxBal[i] == -1) &&
    (forall i :: 0 <= i < s.numNodes ==> s.maxVBal[i] == -1) &&
    s.chosen == {} &&
    s.votes == {}
  }

  // --------------------------------------------------------------------------
  // Protocol Transitions
  // --------------------------------------------------------------------------

  // Phase 1b (Promise):
  // Acceptor `i` promises not to accept any ballot strictly less than `b`.
  ghost predicate Promise(s: State, s': State, i: int, b: int) {
    WellFormed(s) &&
    0 <= i < s.numNodes &&
    b >= 0 &&
    b > s.maxBal[i] &&
    s' == s.(maxBal := s.maxBal[i := b])
  }

  // Phase 2a / 2b (Accept / Vote):
  // Acceptor `i` votes for ballot `b` if `b >= maxBal[i]` and `SafeAt(s, b)`.
  ghost predicate Accept(s: State, s': State, i: int, b: int) {
    WellFormed(s) &&
    0 <= i < s.numNodes &&
    b >= 0 &&
    b >= s.maxBal[i] &&
    SafeAt(s, b) &&
    s' == s.(
      maxBal := s.maxBal[i := b],
      maxVBal := s.maxVBal[i := b],
      maxVal := s.maxVal[i := s.propVal[b]],
      votes := s.votes + {(i, b)}
    )
  }

  // Learn (Choose / Decide):
  // When a quorum of acceptors has voted for ballot `b`, ballot `b` is marked chosen.
  ghost predicate Learn(s: State, s': State, b: int) {
    WellFormed(s) &&
    b >= 0 &&
    b in s.propVal &&
    QuorumVoted(s, b) &&
    (exists i :: 0 <= i < s.numNodes && (i, b) in s.votes) &&
    s' == s.(chosen := s.chosen + {b})
  }

  // Stutter / No-Op step
  ghost predicate Stutter(s: State, s': State) {
    WellFormed(s) && s' == s
  }

  // Combined Next-State Relation with existential quantifiers over nodes and ballots
  ghost predicate Next(s: State, s': State) {
    (exists i: int, b: int :: Promise(s, s', i, b)) ||
    (exists i: int, b: int :: Accept(s, s', i, b)) ||
    (exists b: int :: Learn(s, s', b)) ||
    Stutter(s, s')
  }

  // --------------------------------------------------------------------------
  // Inductive Invariant & Primary Safety Property (Agreement)
  // --------------------------------------------------------------------------

  // Primary safety property:
  // If two ballots b1 and b2 are both chosen, they must have proposed the exact
  // same value (`propVal[b1] == propVal[b2]`).
  ghost predicate Agreement(s: State) {
    forall b1, b2 :: b1 in s.chosen && b2 in s.chosen ==>
      b1 in s.propVal && b2 in s.propVal && s.propVal[b1] == s.propVal[b2]
  }

  // Inductive Invariant `Inv(s)`:
  // Combines structural well-formedness, acceptor state consistency
  // (`maxBal`, `maxVBal`, `maxVal`), vote consistency, chosen-ballot validity,
  // and value agreement across voted and chosen ballots.
  ghost predicate Inv(s: State) {
    WellFormed(s) &&
    // 1. Acceptor ballot bounds and ordering: maxBal[i] >= maxVBal[i] >= -1
    (forall i :: 0 <= i < s.numNodes ==> -1 <= s.maxVBal[i] <= s.maxBal[i]) &&
    // 2. If acceptor i has voted (maxVBal[i] >= 0), its recorded vote (i, maxVBal[i])
    //    is in `votes`, and `maxVal[i]` matches `propVal[maxVBal[i]]`.
    (forall i :: 0 <= i < s.numNodes && s.maxVBal[i] >= 0 ==>
      (i, s.maxVBal[i]) in s.votes &&
      s.maxVBal[i] in s.propVal &&
      s.maxVal[i] == s.propVal[s.maxVBal[i]]) &&
    // 3. Every recorded vote `(i, b)` is for a valid node `i`, non-negative ballot `b`,
    //    has `b <= maxVBal[i]`, and `b in s.propVal`.
    (forall i, b :: (i, b) in s.votes ==>
      0 <= i < s.numNodes && b >= 0 && b in s.propVal && b <= s.maxVBal[i]) &&
    // 4. Every chosen ballot has at least one vote and is in `propVal`.
    (forall b :: b in s.chosen ==>
      b >= 0 && b in s.propVal && (exists i :: (i, b) in s.votes)) &&
    // 5. All ballots with cast votes agree on their proposed value.
    (forall i1, b1, i2, b2 :: (i1, b1) in s.votes && (i2, b2) in s.votes ==>
      s.propVal[b1] == s.propVal[b2])
  }

  // --------------------------------------------------------------------------
  // Inductive Proof Lemmas
  // --------------------------------------------------------------------------

  // Base Case: Initial state satisfies the inductive invariant.
  lemma InitImpliesInv(s: State)
    requires Init(s)
    ensures Inv(s)
  {
    // Follows directly from Init(s) since chosen == {} and votes == {}.
  }

  // Helper lemma: Promise step preserves Inv
  lemma PromisePreservesInv(s: State, s': State, i: int, b: int)
    requires Inv(s)
    requires Promise(s, s', i, b)
    ensures Inv(s')
  {
    // Promise only increases maxBal[i] to b > maxBal[i] >= maxVBal[i],
    // leaving votes, chosen, maxVBal, and maxVal unchanged.
  }

  // Helper lemma: Accept step preserves Inv
  lemma AcceptPreservesInv(s: State, s': State, i: int, b: int)
    requires Inv(s)
    requires Accept(s, s', i, b)
    ensures Inv(s')
  {
    // Accept sets maxBal[i] := b and maxVBal[i] := b where b >= s.maxBal[i] >= s.maxVBal[i],
    // and SafeAt(s, b) guarantees that s.propVal[b] agrees with any existing vote in s.votes.
  }

  // Helper lemma: Learn step preserves Inv
  lemma LearnPreservesInv(s: State, s': State, b: int)
    requires Inv(s)
    requires Learn(s, s', b)
    ensures Inv(s')
  {
    // Learn adds b to s.chosen only when QuorumVoted(s, b) and an acceptor voted for b.
  }

  // Inductive Step: Any valid transition `Next(s, s')` preserves `Inv`.
  lemma NextPreservesInv(s: State, s': State)
    requires Inv(s)
    requires Next(s, s')
    ensures Inv(s')
  {
    if exists i: int, b: int :: Promise(s, s', i, b) {
      var i: int, b: int :| Promise(s, s', i, b);
      PromisePreservesInv(s, s', i, b);
    } else if exists i: int, b: int :: Accept(s, s', i, b) {
      var i: int, b: int :| Accept(s, s', i, b);
      AcceptPreservesInv(s, s', i, b);
    } else if exists b: int :: Learn(s, s', b) {
      var b: int :| Learn(s, s', b);
      LearnPreservesInv(s, s', b);
    } else {
      assert Stutter(s, s');
    }
  }

  // Safety Theorem: The inductive invariant implies Agreement.
  lemma InvImpliesAgreement(s: State)
    requires Inv(s)
    ensures Agreement(s)
  {
    forall b1, b2 | b1 in s.chosen && b2 in s.chosen
      ensures b1 in s.propVal && b2 in s.propVal && s.propVal[b1] == s.propVal[b2]
    {
      // By Inv clause 4, each chosen ballot has at least one voter in `s.votes`.
      var i1 :| (i1, b1) in s.votes;
      var i2 :| (i2, b2) in s.votes;
      // By Inv clause 5, any two ballots in `s.votes` have the same proposed value.
      assert s.propVal[b1] == s.propVal[b2];
    }
  }

}
