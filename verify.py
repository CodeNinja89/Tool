import sys
import os
import z3
from lark import Lark
from core.toolParser import Z3Transformer
from core.toolSSA import SSATransformer
from core.toolTypes import TypeEnvironment
from core.toolTypeChecker import TypeChecker
from core.toolZ3 import Z3Translator
from core.toolAst import FactStmt, LoopTransition, CallSiteCheck, AssertStmt

def main():
    if hasattr(sys.stdout, "reconfigure"):
        sys.stdout.reconfigure(encoding="utf-8")
    if hasattr(sys.stderr, "reconfigure"):
        sys.stderr.reconfigure(encoding="utf-8")

    if len(sys.argv) < 2:
        print("Usage: python verify.py <filename>")
        return

    filename = sys.argv[1]
    grammar_path = os.path.join(os.path.dirname(os.path.abspath(__file__)), "core", "toolGrammar.lark")
    
    with open(filename, 'r', encoding='utf-8') as f:
        code = f.read()
    with open(grammar_path, encoding='utf-8') as f:
        grammar = f.read()

    bridge_parser = Lark(grammar, start='start', parser='lalr', debug=True)

    try:
        # 1. Parse and Build Environment
        tree = bridge_parser.parse(code)
        ast = Z3Transformer().transform(tree)
        env = TypeEnvironment()
        env.build(ast.declarations)

        # 2. Type Check
        checker = TypeChecker(env)
        checker.check_program(ast)
        checker.enforce_linearity = False
        
        # 3. Initialize Translator and Solver
        translator = Z3Translator(env)
        solver = z3.Solver(ctx=translator.z3_ctx)
        solver.set("timeout", 30000)

        # Track the mathematical timeline for cloned solvers and the explicit fact ledger
        timeline_facts = []
        fact_ledger = []
        added_length_ids = set()

        def sync_length_constraints():
            for c in translator.length_constraints:
                cid = c.get_id()
                if cid not in added_length_ids:
                    added_length_ids.add(cid)
                    solver.add(c)
                    timeline_facts.append(c)

        # 4. SSA Engine & Preconditions
        ssa_engine = SSATransformer(env)
        print("\n--- [STEP 1] SSA-Aligned Preconditions ---")
        for pre in ast.preconditions:
            ssa_pre = ssa_engine.transform_expr(pre)
            z3_pre = translator.translate_expr(ssa_pre, checker)
            
            solver.add(z3_pre)
            timeline_facts.append(z3_pre)
            print(f"Z3_Pre: {z3_pre}")

        sync_length_constraints()

        print("\n--- Precondition Consistency Check ---")
        if solver.check() == z3.unsat:
            print("❌ VERDICT: VACUOUS PROOF (Preconditions are contradictory!)")
            print("The program's initial state is mathematically impossible.")
            sys.exit(1)
        print("✅ Preconditions are satisfiable. Universe created successfully.")

        # 5. Program Transitions
        print("\n--- [STEP 2] SSA Program Formulas ---")
        transition_items = ssa_engine.generate_transition_predicate(ast.specProgram)
        
        for item in transition_items:
            # 1. Check if it's a Loop Wrapper
            if isinstance(item, LoopTransition):
                is_loop_safe = translator.verify_loop_transition(
                    item, checker, solver, fact_ledger=fact_ledger
                )
                if not is_loop_safe:
                    print("❌ Verification Aborted: Loop induction failed.")
                    sys.exit(1)
                
                # The loop verifier implicitly injects these post-loop facts. 
                # We replicate them in timeline_facts for downstream assertions.
                inv_read_z3 = translator.translate_expr(item.inv_read, checker)
                cond_read_z3 = translator.translate_expr(item.cond_read, checker)
                timeline_facts.append(inv_read_z3)
                timeline_facts.append(z3.Not(cond_read_z3))
                sync_length_constraints()
            
            # 2. Check if it's a CallSiteCheck Wrapper
            elif isinstance(item, CallSiteCheck):
                z3_formula = translator.translate_expr(item.formula, checker)
                sync_length_constraints()
                print(f"\n[PROVING CALL-SITE CHECK]: {z3_formula}")
                
                check_solver = z3.Solver(ctx=translator.z3_ctx)
                check_solver.set("timeout", 30000)
                check_solver.add(timeline_facts)
                check_solver.add(z3.Not(z3_formula))

                result = check_solver.check()
                if result == z3.sat:
                    print("❌ VERDICT: INVALID (Precondition Violated at Call Site!)")
                    print("\n--- Counter-Example Model ---")
                    print(check_solver.model())
                    sys.exit(1)
                elif result == z3.unknown:
                    print(f"❓ UNKNOWN (Could not prove call-site check): {z3_formula}")
                    print(f"Reason: {check_solver.reason_unknown()}")
                    sys.exit(1)

                print("✅ Call-Site Check Passed!")
                solver.add(z3_formula)
                timeline_facts.append(z3_formula)

            # 3. Check if it's a Fact
            elif isinstance(item, FactStmt):
                print("\n--- [FACT VERIFIER] Analyzing FactStmt ---")
                z3_formula = translator.translate_expr(item.formula, checker)
                sync_length_constraints()
                
                solver.add(z3_formula)
                timeline_facts.append(z3_formula)
                result = solver.check()

                if result == z3.unsat or result == z3.unknown:
                    print("❌ COMPILATION ERROR: Contradictory Mid-Program Fact!")
                    print(f"The statement '{z3_formula}' contradicts the established state of the program up to this point.")
                    print("Mathematically impossible scenario.")
                    sys.exit(1)
                
                fact_ledger.append(z3_formula)
                print(f"✅ Fact Added to Timeline: {z3_formula}")

            # 4. Check if it's an Assertion
            elif isinstance(item, AssertStmt):
                print("\n--- [ASSERTION VERIFIER] Analyzing AssertStmt ---")
                z3_formula = translator.translate_expr(item.formula, checker)
                sync_length_constraints()
                
                check_solver = z3.Solver(ctx=translator.z3_ctx)
                check_solver.set("timeout", 30000)
                check_solver.add(timeline_facts)
                check_solver.add(z3.Not(z3_formula))

                result = check_solver.check()
                if result == z3.sat:
                    print(f"❌ INVALID (Assertion Violated!): {z3_formula}")
                    print("\n--- Counter-Example Model ---")
                    print(check_solver.model())
                    sys.exit(1)
                elif result == z3.unknown:
                    print(f"❓ UNKNOWN (Could not prove assertion): {z3_formula}")
                    print(f"Reason: {check_solver.reason_unknown()}")
                    sys.exit(1)

                print(f"✅ Assertion Check Passed!: {z3_formula}")
                solver.add(z3_formula)
                timeline_facts.append(z3_formula)
                
            # 5. Otherwise, it's a normal AST formula (Assignments, Frame Axioms)
            else:
                z3_formula = translator.translate_expr(item, checker)
                solver.add(z3_formula)
                timeline_facts.append(z3_formula)
                sync_length_constraints()
                print(f"Z3_ρ: {z3_formula}")

        # 6. Postconditions
        print("\n--- [STEP 3] SSA-Aligned Postconditions ---")
        
        postcondition_exprs = []
        for post in ast.postconditions:
            ssa_post = ssa_engine.transform_expr(post)
            z3_post = translator.translate_expr(ssa_post, checker)
            postcondition_exprs.append(z3_post)
            print(f"Parsed Z3_Post: {z3_post}")

        sync_length_constraints()

        # Post-timeline consistency check: ensure the accumulated timeline is not contradictory
        print("\n--- Post-Timeline Consistency Check ---")
        timeline_check_solver = z3.Solver(ctx=translator.z3_ctx)
        timeline_check_solver.set("timeout", 30000)
        timeline_check_solver.add(timeline_facts)
        if timeline_check_solver.check() == z3.unsat:
            print("❌ VERDICT: VACUOUS PROOF (Program timeline is contradictory!)")
            sys.exit(1)
        print("✅ Program timeline is consistent.")

        if postcondition_exprs:
            if len(postcondition_exprs) > 1:
                combined_postconditions = z3.And(*postcondition_exprs)
            else:
                combined_postconditions = postcondition_exprs[0]

            goal_to_falsify = z3.Not(combined_postconditions)

            # Check whether the postcondition is a tautology (holds without timeline facts)
            taut_solver = z3.Solver(ctx=translator.z3_ctx)
            taut_solver.set("timeout", 30000)
            taut_solver.add(goal_to_falsify)
            if taut_solver.check() == z3.unsat:
                print("⚠️ WARNING: Postcondition is a tautology (holds independently of the program)!")
            
            # Spin up a final cloned solver for the ultimate postcondition check
            post_solver = z3.Solver(ctx=translator.z3_ctx)
            post_solver.set("timeout", 30000)
            post_solver.add(timeline_facts)
            post_solver.add(goal_to_falsify)
            
            print(f"Z3_Combined_Post (Asserted as Not): {goal_to_falsify}")
        else:
            post_solver = solver
            print("No postconditions to verify.")

        # 7. Final Check
        print("\n--- [DEBUG] SOLVER STATE ---")
        for a in post_solver.assertions():
            print(f"Assertion: {a}")

        print("\n--- [STEP 4] Final Verdict ---")
        result = post_solver.check()
        
        if result == z3.unsat:
            if len(fact_ledger) == 0:
                print("✅ VERDICT: PROVED (unconditional — 0 facts)")
            else:
                print(f"✅ VERDICT: PROVED (conditional on {len(fact_ledger)} fact(s))")
                print("\n--- Assumption Ledger (Facts) ---")
                for idx, fact_expr in enumerate(fact_ledger, 1):
                    print(f"  {idx}. {fact_expr}")
        elif result == z3.sat:
            print("❌ VERDICT: INVALID (Counter-example found)")
            print("\n--- Counter-Example Model ---")
            print(post_solver.model())
            sys.exit(1)
        elif result == z3.unknown:
            print(f"❓ Result: UNKNOWN")
            print(f"❓ Reason: {post_solver.reason_unknown()}")
            sys.exit(1)

    except Exception as e:
        import traceback
        traceback.print_exc()
        sys.exit(1)

if __name__ == "__main__":
    main()