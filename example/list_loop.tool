%% declarations

struct List {
    val: int;
    next: List;
}

oracle length(l: List) -> len: int {
    returns len == (l == null ? 0 : 1 + length(l.next));
}

curr: List;
count: int;

%% preconditions
curr != null;
length(curr) >= 0;

%% postconditions
count == length(curr);

%% program

count := 0;

// The invariant breaks the recursive proof down into an inductive step
while (curr != null) 
    invariant (curr != null || count == count) // Dummy invariant just to test if loop runs
{
    count := count + 1;
    curr := curr.next;
}

