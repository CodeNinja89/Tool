%% declarations

oracle is_sorted(arr: seq[int], length: int) -> res: bool {
    returns res == (forall i: int . (i < 0) || (i >= length - 1) || (arr[i] <= arr[i+1]));
}

oracle insertSortedArr(arr: seq[int], length: int, x: int) -> new_arr: seq[int] {
    assumes is_sorted(arr, length) == true;
    assumes length >= 0;
    returns is_sorted(new_arr, length + 1) == true;
}

const empty: seq[int];

oracle empty_seq() -> e: seq[int] {
    returns e == empty;
}

env action(ts: timestep) -> act: int;
env values(ts: timestep) -> val: int;

trace list_trace(t: timestep) -> arr: seq[int] {
    init:
        arr == empty_seq();
    step:
        arr == ((action(t) == 1) ? insertSortedArr(list_trace(t-1), t-1, values(t)) : list_trace(t-1));
}

k: timestep;
arr_prev: seq[int];
arr_curr: seq[int];

%% preconditions
k > 0;
is_sorted(empty, 0) == true;

%% postconditions
is_sorted(arr_curr, k) == true;

%% program

arr_prev := list_trace(k-1);
fact is_sorted(arr_prev, k-1) == true;

arr_curr := list_trace(k);
