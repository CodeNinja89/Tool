import os
import subprocess
import sys
import tempfile
import unittest

REPO_ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
VERIFY_SCRIPT = os.path.join(REPO_ROOT, "verify.py")


def run_verify_file(filepath: str, timeout: int = 60) -> subprocess.CompletedProcess:
    env = os.environ.copy()
    env["PYTHONUTF8"] = "1"
    return subprocess.run(
        [sys.executable, VERIFY_SCRIPT, filepath],
        cwd=REPO_ROOT,
        capture_output=True,
        text=True,
        encoding="utf-8",
        errors="replace",
        timeout=timeout,
        env=env,
    )


def run_verify_source(source: str, timeout: int = 60) -> subprocess.CompletedProcess:
    with tempfile.TemporaryDirectory() as tmpdir:
        path = os.path.join(tmpdir, "probe.tool")
        with open(path, "w", encoding="utf-8") as f:
            f.write(source)
        return run_verify_file(path, timeout=timeout)


class TestExistingExamples(unittest.TestCase):
    """Ensure existing working examples do not regress and invalid ones are rejected."""

    def _run_example(self, rel_path: str) -> subprocess.CompletedProcess:
        full_path = os.path.join(REPO_ROOT, rel_path)
        self.assertTrue(os.path.exists(full_path), f"Missing example file: {rel_path}")
        return run_verify_file(full_path)

    @unittest.skipUnless(
        os.path.exists(os.path.join(REPO_ROOT, "example", "hlp.tool")),
        "example/hlp.tool removed for clean-room LLM generation",
    )
    def test_hlp_proved_unconditional(self):
        res = self._run_example("example/hlp.tool")
        self.assertEqual(res.returncode, 0, res.stdout + res.stderr)
        self.assertIn("VERDICT: PROVED (unconditional — 0 facts)", res.stdout)

    def test_linked_list_assertions_proved_conditional(self):
        res = self._run_example("example/linkedList_assertions.tool")
        self.assertEqual(res.returncode, 0, res.stdout + res.stderr)
        self.assertIn("VERDICT: PROVED (conditional on", res.stdout)
        self.assertIn("Assumption Ledger (Facts)", res.stdout)

    def test_linked_list_trace_proved_conditional(self):
        res = self._run_example("example/linkedList_trace.tool")
        self.assertEqual(res.returncode, 0, res.stdout + res.stderr)
        self.assertIn("VERDICT: PROVED (conditional on", res.stdout)
        self.assertIn("Assumption Ledger (Facts)", res.stdout)

    def test_binary_tree_realtime_proved_conditional(self):
        res = self._run_example("example/binaryTree_realTime.tool")
        self.assertEqual(res.returncode, 0, res.stdout + res.stderr)
        self.assertIn("VERDICT: PROVED (conditional on", res.stdout)
        self.assertIn("Assumption Ledger (Facts)", res.stdout)

    def test_loop_proved_unconditional(self):
        res = self._run_example("example/loop.tool")
        self.assertEqual(res.returncode, 0, res.stdout + res.stderr)
        self.assertIn("VERDICT: PROVED (unconditional — 0 facts)", res.stdout)

    def test_better_spec_proved_unconditional(self):
        res = self._run_example("example/better_spec.tool")
        self.assertEqual(res.returncode, 0, res.stdout + res.stderr)
        self.assertIn("VERDICT: PROVED (unconditional — 0 facts)", res.stdout)

    def test_seq_insert_proved_unconditional(self):
        res = self._run_example("example/seq_insert.tool")
        self.assertEqual(res.returncode, 0, res.stdout + res.stderr)
        self.assertIn("VERDICT: PROVED (unconditional — 0 facts)", res.stdout)

    def test_seq_insert_capacity_proved_unconditional(self):
        res = self._run_example("example/seq_insert_capacity.tool")
        self.assertEqual(res.returncode, 0, res.stdout + res.stderr)
        self.assertIn("VERDICT: PROVED (unconditional — 0 facts)", res.stdout)

    def test_vacuous_rejected_contradictory_fact(self):
        res = self._run_example("example/vacuous.tool")
        self.assertNotEqual(res.returncode, 0, res.stdout + res.stderr)
        self.assertIn("Contradictory Mid-Program Fact", res.stdout)

    def test_math_rejected_contradictory_fact(self):
        res = self._run_example("example/test_math.tool")
        self.assertNotEqual(res.returncode, 0, res.stdout + res.stderr)
        self.assertIn("Contradictory Mid-Program Fact", res.stdout)

    def test_always_true_rejected_contradictory_fact(self):
        res = self._run_example("example/test_always_true.tool")
        self.assertNotEqual(res.returncode, 0, res.stdout + res.stderr)
        self.assertIn("Contradictory Mid-Program Fact", res.stdout)

    def test_cycle_rejected_vacuous_preconditions(self):
        res = self._run_example("example/test_cycle.tool")
        self.assertNotEqual(res.returncode, 0, res.stdout + res.stderr)
        self.assertIn("VACUOUS PROOF (Preconditions are contradictory!)", res.stdout)


class TestSoundnessProbes(unittest.TestCase):
    """Regression suite for Priority 1 soundness bugs and Priority 2 hardening."""

    def test_loop_array_write_havoced(self):
        src = """
%% declarations
a: seq[int];
i: int;

%% preconditions
a[0] == 0;
i == 0;

%% postconditions
a[0] == 0;

%% program
while (i < 1)
    invariant (i >= 0 && i <= 1)
{
    a[0] := 5;
    i := i + 1;
}
"""
        res = run_verify_source(src)
        self.assertNotEqual(res.returncode, 0, res.stdout + res.stderr)
        self.assertIn("VERDICT: INVALID", res.stdout)

    def test_loop_struct_field_write_havoced(self):
        src = """
%% declarations
struct Pair {
    x: int;
    y: int;
}
s: Pair;
i: int;

%% preconditions
s != null;
s.x == 0;
i == 0;

%% postconditions
s.x == 0;

%% program
while (i < 1)
    invariant (i >= 0 && i <= 1)
{
    s.x := 5;
    i := i + 1;
}
"""
        res = run_verify_source(src)
        self.assertNotEqual(res.returncode, 0, res.stdout + res.stderr)
        self.assertIn("VERDICT: INVALID", res.stdout)

    def test_dead_branch_fact_does_not_leak(self):
        src = """
%% declarations
x: int;
z: int;

%% preconditions
x == 0;

%% postconditions
z == 7;

%% program
if (x > 0) {
    fact z == 7;
}
"""
        res = run_verify_source(src)
        self.assertNotEqual(res.returncode, 0, res.stdout + res.stderr)
        self.assertIn("VERDICT: INVALID", res.stdout)

    def test_guarded_assert_in_if_proved(self):
        src = """
%% declarations
x: int;

%% preconditions

%% postconditions
true;

%% program
if (x > 0) {
    assert x > 0;
}
"""
        res = run_verify_source(src)
        self.assertEqual(res.returncode, 0, res.stdout + res.stderr)
        self.assertIn("VERDICT: PROVED (unconditional — 0 facts)", res.stdout)
        self.assertIn("WARNING: Postcondition is a tautology", res.stdout)

    def test_guarded_oracle_call_in_if_proved(self):
        src = """
%% declarations
oracle pos(n: int) -> r: int {
    assumes n > 0;
    returns r == n;
}
x: int;
y: int;

%% preconditions

%% postconditions
true;

%% program
if (x > 0) {
    y := pos(x);
}
"""
        res = run_verify_source(src)
        self.assertEqual(res.returncode, 0, res.stdout + res.stderr)
        self.assertIn("VERDICT: PROVED (unconditional — 0 facts)", res.stdout)

    def test_violated_oracle_assumes_inside_while_rejected(self):
        src = """
%% declarations
oracle pos(n: int) -> r: int {
    assumes n > 0;
    returns r == n;
}
i: int;
s: int;
y: int;

%% preconditions

%% postconditions
s == 0;

%% program
i := -5;
s := 0;
while (i < 0)
    invariant (s == 0)
{
    y := pos(i);
    s := s + 1;
    i := i + 1;
}
"""
        res = run_verify_source(src)
        self.assertNotEqual(res.returncode, 0, res.stdout + res.stderr)
        self.assertIn("INVALID", res.stdout)

    def test_nested_oracle_call_in_assign_violates_assumes(self):
        src = """
%% declarations
oracle pos(n: int) -> r: int {
    assumes n > 0;
    returns r == n;
}
y: int;

%% preconditions

%% postconditions
y == -2;

%% program
y := 1 + pos(0 - 3);
"""
        res = run_verify_source(src)
        self.assertNotEqual(res.returncode, 0, res.stdout + res.stderr)
        self.assertIn("VERDICT: INVALID", res.stdout)

    def test_nested_oracle_call_in_assert_violates_assumes(self):
        src = """
%% declarations
oracle pos(n: int) -> r: int {
    assumes n > 0;
    returns r == n;
}

%% preconditions

%% postconditions
true;

%% program
assert pos(0 - 7) == 0 - 7;
"""
        res = run_verify_source(src)
        self.assertNotEqual(res.returncode, 0, res.stdout + res.stderr)
        self.assertIn("VERDICT: INVALID", res.stdout)

    def test_guarded_ternary_and_short_circuit_oracle_call_proved(self):
        src = """
%% declarations
oracle pos(n: int) -> r: int {
    assumes n > 0;
    returns r == n;
}
x: int;
y: int;
ok: bool;

%% preconditions

%% postconditions
y >= 0;

%% program
y := (x > 0) ? pos(x) : 0;
ok := (x > 0 && pos(x) > 0);
assert !(x > 0) || pos(x) == x;
"""
        res = run_verify_source(src)
        self.assertEqual(res.returncode, 0, res.stdout + res.stderr)
        self.assertIn("VERDICT: PROVED (unconditional — 0 facts)", res.stdout)

    def test_seq_length_non_negative_proved(self):
        src = """
%% declarations
a: seq[int];

%% preconditions

%% postconditions
a.length >= 0;

%% program
"""
        res = run_verify_source(src)
        self.assertEqual(res.returncode, 0, res.stdout + res.stderr)
        self.assertIn("VERDICT: PROVED (unconditional — 0 facts)", res.stdout)
        self.assertNotIn("WARNING: Postcondition is a tautology", res.stdout)

    def test_type_error_inside_quantifier_body_rejected(self):
        src = """
%% declarations

%% preconditions
forall i: int . i + true;

%% postconditions
true;

%% program
"""
        res = run_verify_source(src)
        self.assertNotEqual(res.returncode, 0, res.stdout + res.stderr)
        combined = res.stdout + res.stderr
        self.assertTrue(
            "Operation + cannot be used with non-numeric types" in combined
            or "Type Error" in combined,
            combined,
        )

    def test_non_bool_quantifier_body_rejected(self):
        src = """
%% declarations

%% preconditions
forall i: int . i + 1;

%% postconditions
true;

%% program
"""
        res = run_verify_source(src)
        self.assertNotEqual(res.returncode, 0, res.stdout + res.stderr)
        self.assertIn("Quantifier body must be 'bool'", res.stdout + res.stderr)

    def test_bitwise_operator_rejected(self):
        src = """
%% declarations
x: int;
y: int;
z: int;

%% preconditions

%% postconditions
z == z;

%% program
z := x & y;
"""
        res = run_verify_source(src)
        self.assertNotEqual(res.returncode, 0, res.stdout + res.stderr)

    def test_cast_expression_rejected(self):
        src = """
%% declarations
x: int;
y: int;

%% preconditions

%% postconditions
y == x;

%% program
y := <int> x;
"""
        res = run_verify_source(src)
        self.assertNotEqual(res.returncode, 0, res.stdout + res.stderr)

    def test_while_inside_if_rejected_cleanly(self):
        src = """
%% declarations
x: int;
i: int;

%% preconditions
i == 0;

%% postconditions
true;

%% program
if (x > 0) {
    while (i < 1)
        invariant (i >= 0)
    {
        i := i + 1;
    }
}
"""
        res = run_verify_source(src)
        self.assertNotEqual(res.returncode, 0, res.stdout + res.stderr)
        self.assertIn("While loop inside if-branch not yet supported", res.stdout + res.stderr)

    def test_assert_and_fact_inside_while_loop(self):
        src = """
%% declarations
i: int;
n: int;

%% preconditions
n == 3;
i == 0;

%% postconditions
i == 3;

%% program
while (i < n)
    invariant (i >= 0 && i <= n)
{
    assert i >= 0;
    fact i < 100;
    i := i + 1;
}
"""
        res = run_verify_source(src)
        self.assertEqual(res.returncode, 0, res.stdout + res.stderr)
        self.assertIn("VERDICT: PROVED (conditional on 1 fact(s))", res.stdout)

    def test_failing_assert_inside_while_loop_rejected(self):
        src = """
%% declarations
i: int;

%% preconditions
i == 0;

%% postconditions
true;

%% program
while (i < 5)
    invariant (i >= 0 && i <= 5)
{
    assert i == 0;
    i := i + 1;
}
"""
        res = run_verify_source(src)
        self.assertNotEqual(res.returncode, 0, res.stdout + res.stderr)
        self.assertIn("Assertion Violated inside loop", res.stdout)

    def test_loop_condition_oracle_assumes_checked(self):
        src = """
%% declarations
oracle pos(n: int) -> r: int {
    assumes n > 0;
    returns r == n;
}
i: int;

%% preconditions
i == -1;

%% postconditions
true;

%% program
while (pos(i) > 0)
    invariant (i >= -1)
{
    i := i - 1;
}
"""
        res = run_verify_source(src)
        self.assertNotEqual(res.returncode, 0, res.stdout + res.stderr)
        self.assertIn("Precondition Violated at Loop Condition Call Site", res.stdout)


if __name__ == "__main__":
    unittest.main(verbosity=2)
