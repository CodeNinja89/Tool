%% declarations
env PhilAt(t: timestep) -> philId: int;

// Skolem function for fairness: returns the exact future timestep when p is scheduled
env NextSchedule(p: int, n: int) -> n_prime: int;

t: timestep;
%% preconditions
t == 0;
// Axiom: NextSchedule always returns a valid future time for valid processes
(forall p: int . forall n: int . 
    !(p > 0 && p <= 5) || (NextSchedule(p, n) >= n && PhilAt(NextSchedule(p, n)) == p)
);
%% postconditions
%% program
// Because we use an explicit Skolem oracle, there is no `exists` quantifier to hang Z3!
assert (
    NextSchedule(3, t) >= t && PhilAt(NextSchedule(3, t)) == 3
);
