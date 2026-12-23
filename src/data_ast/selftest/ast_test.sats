#define ATS_DYNLOADFLAG 0

staload "mem.sats"
staload "foundation/arith.sats"
staload "foundation/work_tally.sats"

(* The state of the fuzz generator: a number below 2^31. *)
typedef FuzzState = [n:nat | n <= I32_MAX] int(n)

(* A finding of the AST self test, kept for the shell to print: a golden dump that differed (the
   dump got, the dump wanted, the verifier's count), a fuzz run whose reparse differed (the
   generator state and the step) or a fuzz run refused for its negative step count (the count). *)
datavtype AstFinding =
    | AstGoldenMissed of (Buf, string, [v:nat | v <= 8] int(v))
    | {k:nat} AstFuzzMissed of (FuzzState, int(k))
    | {s:int | s < 0} AstFuzzStepsRejected of int(s)

(* A list of findings: a run collects them latest first and ast_selftest returns them earliest
   first. *)
datavtype AstFindingsOf(int) =
    | AstFindingsNone(0)
    | {n:nat} AstFindingsMore(n + 1) of (AstFinding, AstFindingsOf(n))

vtypedef AstFindings = [n:nat] AstFindingsOf(n)

(* The findings in the order they were found, the earliest first. *)
fun ast_findings_in_order{n:nat}(f: AstFindingsOf(n)):<> AstFindingsOf(n)

(* What a run found, the latest first, and the work of the documents it made. *)
vtypedef AstRun = @{
    findings = AstFindings,
    work = PendingWork
}

fun ast_expect(src: string, want: string, run: &AstRun >> _):<1> bool
(* The seed is a number below 2^31 (0 runs as 12345); a negative step count is rejected visibly (an
   AstFuzzStepsRejected finding) and the run reports false. *)
fun ast_fuzz{s:int}(seed: FuzzState, steps: int(s), run: &AstRun >> _):<1> bool

(* passed: 1 when every check passed, else 0; findings: the failed checks and the refused fuzz run,
   the earliest first; work: the work of the documents the checks made. *)
vtypedef AstSelftest = @{
    passed = [r:int | 0 <= r; r <= 1] int(r),
    findings = AstFindings,
    work = PendingWork
}

fun ast_selftest():<1> AstSelftest
