# PREREG — paper 26: allmeta `reverse-bayes` vs ReplicationSuccess 1.3.3 + Matthews (2018) closed forms

Written 2026-10-21 (~07:45 BST), BEFORE any comparison of app output with R. Nothing below may be changed after results exist; any
deviation is appended under "Deviations" with a date and reason.

Disclosure of what was seen before this file: the page source (`reverse-bayes/index.html`, `shared/reverse-bayes.js`, allmeta main
`1cb3f8409c7af75ed41f7e1811f9c502f900fc79`, release v1.8.0) was read, and a 2-configuration harness smoke test (`work/bench/smoke.json`)
was run to check that the Node harness works. That smoke test displayed (a) the statement "SD ≈ ≪ the effect" for an input whose
critical prior SD is about 2.4 × 10⁷ times the effect, and (b) the previous result's statement still on screen after a refused input.
No R value had been computed at that point. Both observations are pre-registered below as checks (S2, R3), so they are tested on the
whole corpus rather than asserted from the smoke test.

## Object under test
The page `reverse-bayes/index.html` with the scripts it loads, in document order: `shared/build-info.js`, `shared/reverse-bayes.js`,
inline script. Harness: `work/bench/harness.js` (Node, vm context, minimal document built from the page's own elements; inputs typed as
strings with `<input type=number>` sanitisation; click `#run`; capture of the displayed text and of the object returned by
`AlmReverseBayes.analyze` through a pass-through spy). Pinned by SHA-256 of every loaded file and the allmeta commit.

## Reference (oracle)
R 4.6.0, ReplicationSuccess 1.3.3, metafor 5.2-1, metadat 1.6-0, jsonlite (version recorded), `R_ENVIRON_USER=NUL`, lane library `Rlib`.
For input (scale, est, lo, hi, α) the oracle applies the page's documented input mapping — θ = est (difference) or log(est) (ratio);
s = (hi − lo)/(2·1.959963984540054) on the same scale — and then, independently of the page code:

| id | quantity | oracle |
|---|---|---|
| N1 | z | θ/s |
| N2 | pObs | 2·pnorm(−\|z\|) |
| N3 | z_α | qnorm(1 − α/2) |
| N4 | significant | \|z\| > z_α (exact) |
| N5 | τ_s (prior SD) | Matthews (2018) scepticism limit from the (1−α) limits L = θ − z_α s, U = θ + z_α s: SL = (U − L)²/(4√(UL)) when L·U > 0 (sign-symmetric form for negative effects), τ_s = SL/z_α |
| N6 | τ_s² | N5 squared |
| N7, N8 | prior 95% interval | ∓1.959963984540054·τ_s (the page labels this the 95% interval at every α; convention, stated) |
| N9 | τ_s/\|θ\| | N5/\|θ\| |
| N10 | z limit | √2·z_α, cross-checked as qnorm(1 − thresholdIntrinsic(α, alternative="two.sided", type="Held")/2) |
| N11 | p limit | ReplicationSuccess `thresholdIntrinsic(α, alternative = "two.sided", type = "Held")` |
| N12 | sceptical p | ReplicationSuccess `pIntrinsic(z = z, alternative = "two.sided", type = "Held")` |
| N13 | sceptical p (2nd oracle) | ReplicationSuccess `pSceptical(zo = z, zr = z, c = 1, alternative = "two.sided", type = "nominal")` (Held 2020: an identical replication) |
| N14 | predictive z | \|θ\|/√(τ_s² + s²) (Held 2019 prior-predictive), null when not significant |
| N15 | credible | \|z\| ≥ √2·z_α (exact), cross-checked against pIntrinsic ≤ α |
Pre-specified fallback (decided now): if a named ReplicationSuccess function does not exist in 1.3.3 with that signature, the closest
documented equivalent in 1.3.3 is used and the substitution is recorded under Deviations; no oracle is chosen by agreement with the app.

## Tolerances
All quantities are closed form: |app − R|/max(1, |R|) ≤ 1e-9 for N1–N3, N5–N14. Booleans N4, N15, existence of the sceptical prior,
null/non-null status: exact. No iterative quantity is involved, so no relaxed tolerance is used.

## Display and behaviour checks (per configuration)
- D1 verdict class and heading exact: "good"/"Intrinsically credible ✓" iff credible; ""/"Significant, but NOT intrinsically credible"
  iff significant and not credible; "warn"/"Not significant" otherwise.
- D2 every number shown in the table (z, p, τ_s, % of |θ̂|, interval limits — exponentiated for ratio — z limit, p limit, sceptical p)
  must equal the R value to the displayed precision: |shown − R| ≤ 0.5 × 10^(−decimals shown) × (1 + 1e-9).
- S1 the statement's numbers (interval half-width, %, |z|, z limit, sceptical p, observed p) to displayed precision, as D2.
- S2 the statement's description of the prior SD relative to the effect must be correct: when τ_s/|θ| ≥ 10 it must not state that
  the SD is smaller than ("≪") the effect.
- Refusal probes R1–R3: inputs violating the page's stated rules (non-finite, lo ≥ hi, α ∉ (0, 0.5), non-positive ratio values,
  sanitised non-numeric text) must give the page's refusal message, hide the table (R1, R2), and (R3) leave no output of a previous
  analysis on screen: statement empty, table hidden, note hidden. Each refusal probe is run after a valid analysis.

## Corpus (fixed now; row counts follow from the data, not from results)
A. ReplicationSuccess 1.3.3 datasets `RProjects`, `Protzko2020`, `SSRP`: every row with finite original estimate and SE, and every row
   with finite replication estimate and SE (Fisher-z / analysis scale → page scale "Difference / SMD"), est = estimate,
   lo/hi = estimate ∓ 1.959963984540054·SE. Plus the numeric examples on the help pages of `pIntrinsic`, `thresholdIntrinsic` and
   `pSceptical` that supply a z or p (converted to θ = z, s = 1).
B. metadat 1.6-0 pooled estimates, each fitted with metafor 5.2-1 `rma(method = "REML")` and `rma(method = "EE")`, test = "z":
   dat.bcg (RR: tpos, tneg, cpos, cneg), dat.hackshaw1998 (yi, vi; log OR), dat.normand1999 (MD), dat.raudenbush1985 (yi, vi),
   dat.molloy2014 (ZCOR: ri, ni), dat.egger2001 (OR: ai, n1i, ci, n2i), dat.li2007 (OR), dat.curtis1998 (ROM), dat.mcdaniel1994 (ZCOR),
   dat.nielweise2007 (OR), dat.nielweise2008 (IRR: x1i, t1i, x2i, t2i), dat.bangertdrowns2004 (yi, vi), dat.hart1999 (IRR),
   dat.laopaiboon2015 (RR), dat.axfors2021 (OR; hydroxychloroquine trials), dat.konstantopoulos2011 (yi, vi), dat.gibson2002 (SMD),
   dat.lehmann2018 (yi, vi). Ratio measures are entered as exp(b), exp(ci.lb), exp(ci.ub) on scale "ratio"; others as b, ci.lb, ci.ub
   on scale "diff". All values are passed as 17-significant-digit strings. A dataset whose columns differ from those listed is
   dropped and recorded (no replacement chosen after results).
C. Boundary probes (scale "diff", s = 1 unless stated): z ∈ {0, ±1, ±z_α(1 ± 1e-6), ±z_α(1 ± 1e-3), ±√2 z_α(1 ± 1e-6), ±2.5, ±4, ±8,
   ±20, ±37}; s ∈ {1e-6, 1e3} at z = 3; ratio-scale probes est ∈ {0.5, 2} with symmetric log intervals at z = 3; α ∈ {1e-4, 0.2, 0.4999}
   at z = 3.
Every input of A–C is run at α ∈ {0.005, 0.01, 0.05, 0.10} (C probes with their own α additionally at that α).
D. Refusal probes: lo = hi; lo > hi; α ∈ {0, 0.5, −0.1, 1}; ratio with est ≤ 0, lo ≤ 0; est = "abc", "" ; lo = "1e999".

## Gate
The gate prints `N/N checks pass` and PASSES only if every check passes and the configuration set equals the corpus (keyed coverage:
no configuration missing, none extra, none duplicated). Planted defects, each of which MUST make the gate FAIL (recorded):
P1 one app τ_s value perturbed by 1e-8 relative; P2 one configuration dropped from the app capture; P3 one display string altered.

## Fix policy
Any failing check that reflects a page defect: write a failing test first (pytest file in allmeta `tests/` plus the gate), fix the root
cause on branch `f1000/p26-reverse-bayes`, re-capture, and report original-page vs fixed counts.

## Deviations
All three recorded 2026-10-21 23:55 BST on BASEIMAGE, after inspecting dataset columns and Rd files only — before any corpus was
built, any oracle value computed or any app output compared (log: `work/logs/inspect.log`, `work/logs/inspect2.log`).
1. ReplicationSuccess 1.3.3 ships the Protzko et al. dataset as `protzko2020` (lowercase); `Protzko2020` does not exist. The
   documented dataset `protzko2020` (80 rows: experiment, type, lab, smd, se, n; long format) is used, every row once.
2. dat.axfors2021 columns were not listed above. Its documented columns are used: rows with `hcq_cq == "hcq"` (the
   hydroxychloroquine trials named above; 28 of 33 rows), ai = hcq_arm_event, n1i = hcq_arm_total, ci = control_arm_event,
   n2i = control_arm_total, measure OR (escalc defaults).
3. Help-page examples that supply a z or p (converted with ReplicationSuccess `p2z(p)`, two-sided default): `pIntrinsic`
   p ∈ {0.005, 0.01, 0.05} and z = 2; `pSceptical` p ∈ {0.01, 0.02} (its `zo`/`zr` arguments); `zSceptical` (same Rd page)
   z ∈ {2, 3}. `thresholdIntrinsic` examples supply only α values and add no input.
4. POST HOC — recorded 2026-10-22 ~00:40 BST, AFTER results. The pre-registered count is still reported as the primary result.
   Three corpus inputs are exact ties: the help-page p equals the α it is tested at (A:help:2 and A:help:5 at α = 0.01,
   A:help:3 at α = 0.05), so |z|/z_α − 1 < 10⁻¹² (from R; ≈ 10⁻¹⁶). There θ² − z_α²s² is a few ulp and τ_s (≈ 5–7 × 10⁷) has
   no correct digit in double precision in any formula (the page's z_α²s⁴/(θ² − z_α²s²) and Matthews' (U − L)²/(4√(UL)) differ by
   ~1%). For these 3 configurations only, the τ_s-dependent checks (N5–N9, N14, the τ_s numbers of rtau/rint, and the statement's
   half-width and SD description: 45 checks) are reported as "not assessable"; every other check, including the significance
   decision and verdict of the same inputs, must pass. The tie set is defined from R alone (gate.R), not by agreement with the app.
