%% declarations

linear struct Task {
    id: int;
}

oracle get_id(refer t: Task) -> id: int {
    returns id == t.id;
}

oracle do_something(refer t: Task) -> res: bool {
    returns res == (t.id == get_id(t));
}

trace tr(t: timestep) -> l: Task {
    init: l == null;
    step: l == null;
}

k: timestep;
t_k: Task;
ok: bool;
%% preconditions
k > 0;
%% postconditions
true == true;
%% program
assert do_something(t_k) == true;
assert get_id(t_k) == get_id(t_k);
ok := destruct(t_k);
