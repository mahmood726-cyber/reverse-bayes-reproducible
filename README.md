# Reverse-Bayes analysis of credibility in the browser: validation against the R package ReplicationSuccess

This archive validates the displayed and computed outputs of the allmeta `reverse-bayes` page against **R 4.6.0, ReplicationSuccess 1.3.3 and independent closed forms**. The comparison covers 1,902 configurations (1,901 corpus configurations plus the page's automatic default), 76,246 checks:

| Page | Pre-registered checks | Assessable checks (PREREG deviation 4) |
|---|---|---|
| original, release v1.8.0 (`1cb3f84`) | 76,110 / 76,246 | 76,110 / 76,201 |
| first correction (`b6b0e07`; log only) | 76,153 / 76,246 | 76,153 / 76,201 |
| corrected (`f25727c`) | 76,208 / 76,246 | **76,201 / 76,201** |

All 38 pre-registered failures of the corrected page lie in three exact-tie inputs (a help-page p tested at α = p, so
|z|/z_α − 1 ≈ 10⁻¹⁶), where the sceptical prior SD τ_s (≈ 5–7 × 10⁷) has no correct digit in double precision in any formula.
PREREG deviation 4 (post hoc, labelled as such) marks those 45 τ_s-dependent checks "not assessable"; the tie set is defined from R.

Upstream repository: https://github.com/mahmood726-cyber/allmeta. The original page is release **v1.8.0**, commit `1cb3f8409c7af75ed41f7e1811f9c502f900fc79`. The corrected page is branch `f1000/p26-reverse-bayes`, commit `f25727cffd8aab2b6d9c12962c141173ae3344a5` (first correction `b6b0e0734adb6221a1012c63a6869d720e114562`), not yet merged at archive preparation time. Each snapshot has its own MANIFEST.json. The corrected page is in allmeta release v1.10.0, https://github.com/mahmood726-cyber/allmeta/releases/tag/v1.10.0; DOI 10.5281/zenodo.24515927.

## What is validated

The oracle independently calculates the observed z and two-sided p, significance threshold, sceptical prior SD and variance, prior 95% interval, prior SD relative to the effect, prior-predictive z and intrinsic-credibility decision. Matthews' sign-symmetric scepticism-limit formula supplies the prior calculation. ReplicationSuccess thresholdIntrinsic and pIntrinsic with type = "Held" supply the intrinsic threshold and p-value; pSceptical for an identical replication with type = "nominal" supplies a second p-value reference. Package calls use the signatures in r/oracle.R; an unavailable signature fails without silently substituting another oracle.

The gate checks numerical results, verdicts, every table number and the statement's numbers and prior-SD description. Refusal probes follow a valid analysis and check refusal text, hidden output and absence of a stale statement. Coverage is keyed: no missing, extra or duplicate configurations, including the automatic page default. Closed-form numerical checks use abs(app - R) / max(1, abs(R)) <= 1e-9; displayed values use half a unit of their last displayed decimal, with the gate's 1 + 1e-9 rounding allowance. Boolean, null-status, text-format and coverage checks are exact.

The corpus is defined in PREREG.md and built by r/build_corpus.R:

- **A:** finite estimate/SE rows from ReplicationSuccess RProjects (original and replication), protzko2020 and SSRP (405 inputs), plus 8 z values from the package help examples (help_examples(); PREREG deviations 1 and 3).
- **B:** pooled estimates from the 18 preregistered metadat datasets, using metafor rma with REML and EE and normal confidence intervals. Ratio estimates and limits are exponentiated for page input; other measures use the analysis scale. Dropped datasets and reasons are recorded in the corpus.
- **C:** zero, signed and extreme z values, probes around significance and intrinsic-credibility thresholds, small/large standard errors, ratio inputs and additional alpha values. The main alpha grid is 0.005, 0.01, 0.05 and 0.1.
- **D:** equal/reversed limits, invalid alpha, nonpositive ratio inputs, nonnumeric/empty estimate and overflowed input, each following the valid baseline. The automatic page default is captured separately.

## Reproduce

Use R **4.6.0**, ReplicationSuccess **1.3.3**, metafor **5.2.1**, metadat **1.6.0**, and the exact jsonlite version recorded in r/versions.R. No packages are installed by validation. Set R_ENVIRON_USER=NUL on Windows (an empty file on other systems) and R_LIBS_USER to the library containing the pinned packages. If R_LIBS is set, ensure it does not select different versions. For example, in Windows Command Prompt, before starting R:

```bat
set "R_ENVIRON_USER=NUL"
set "R_LIBS_USER=C:\path\to\pinned-library"
Rscript validate.R
```

Run from the **assembled archive root**, not the staging folder archive_src/. Node is optional. When present on PATH, it must support the APIs in bench/harness.js (including findLastIndex); the harness uses only Node built-ins and needs no npm install. If Node is found but fails, validation fails. If absent, validation prints:

```text
node not found: re-capture SKIPPED (archived captures used)
```

The validator prints library paths and installed versions and fails closed on any pin mismatch. It verifies every source file's SHA-256 and exact inventory membership, rebuilds the corpus and requires byte equality, recomputes every valid oracle result plus the page default and requires exact equality after JSON parsing. It optionally re-captures both pages and compares their captures objects exactly; Node-version and other wrapper metadata are excluded from this comparison.

Both archived captures are gated against the **fresh** reference, with per-group counts printed. Original and fixed totals (pre-registered and assessable) must match EXPECTED.json, and the fixed page must pass every assessable check. Original-page gate failures are expected findings when their totals match the recorded expectation and coverage is complete. Three independent, in-memory defects in the fixed capture must each fail: P1 multiplies the prior SD of the significant configuration with the largest τ_s by 1 + 1e-8; P2 removes the last valid configuration; P3 appends "x" to the first valid configuration's rz display. A plant that passes stops validation.

The run ends with runtime, the original and fixed gate lines, and VALIDATION PASS. Fresh JSON outputs stay in .validate-work/. An existing .validate-work is refused before validation starts; move it outside the archive before another run. Do not redirect a validation log into an inventoried archive file during verification; use a destination outside the archive.

## Archive assembly and inventory

EXPECTED.json holds the counts of the real run (logs/gate_*.log). Departures from the preregistration are in its Deviations section (1–3 before any result; 4 post hoc).

After finalizing every archive file, generate the inventory, then verify or validate it:

```text
Rscript r/verify_archive.R --write
Rscript r/verify_archive.R
Rscript validate.R
```

The inventory has sorted file keys and includes all files, including hidden files and logs, except .git/, .validate-work/ and SOURCE_SHA256.json itself. No other cache or working files are excluded. Missing, extra, duplicated or hash-mismatched entries fail verification. Generate the inventory only when assembling or deliberately revising the archive; verification never rewrites it.

## Faults found and fixed

| Fault in the original page | Fixed behavior |
|---|---|
| When the sceptical prior SD was at least ten times the effect, the statement described it as `≪ the effect`, reversing its meaning. | Report a three-significant-figure multiple, such as "11.3 times the effect"; below ten times, retain the percentage description. |
| A refused nonpositive ratio input could leave the previous analysis statement visible after the table was hidden. | Route refusals through a common handler that clears the statement and hides the table. |
| The critical value z_α (Acklam approximation + one Halley step with a ~1e-13 erfc) differed from R's qnorm by up to 2.4 × 10⁻¹⁵ (relative; 1–15 ulp) at α = 0.005–0.1 and 1.4 × 10⁻¹⁴ at α = 10⁻⁴: significance flipped at p = α, and near the boundary τ_s² was up to 2.3 × 10⁻⁹ (relative) off. | Wichura's AS241, as in R's qnorm (z_α bit-identical to R on every corpus α). |

The first two were fixed in `b6b0e07`, the third in `f25727c` (tests first: logs/pytest_qnorm_before_fix.log, after_fix.log).

## Limits

- The harness executes page scripts in a Node VM with a minimal simulated DOM, including number-input sanitisation and click handling. It is not a browser test: rendering, accessibility and real browser interactions are outside this validation.
- Calculations use a normal approximation. No MCMC is involved, and these checks do not establish scientific suitability of an input or its underlying meta-analysis.
- The input mapping is the page's convention: s = (hi - lo) / (2 * 1.96), implemented with 1.959963984540054 rather than rounded 1.96. For ratios, estimate and limits are first logged. The supplied interval is treated as a normal 95% interval regardless of the selected alpha.
- The sceptical prior interval is labelled **95% at every alpha**. Alpha controls significance and intrinsic credibility; the prior interval is still 95%.
- Claims concern the two pinned snapshots and exact R/package versions. A later merge or release needs its own snapshot and capture. When Node is absent, current page execution is skipped and the archived observations supply the app outputs.

## Layout and licence

| Path | Contents |
|---|---|
| validate.R | Complete validation and three planted-defect checks. |
| r/versions.R, r/build_corpus.R, r/oracle.R, r/gate.R | Exact pins, corpus construction, independent reference and comparison gate. |
| r/verify_archive.R | Shared inventory writer/verifier used by validation. |
| app/original/, app/fixed/ | Page snapshots and their MANIFEST.json files. |
| bench/harness.js | Node simulated-DOM capture harness. |
| data/corpus.json, data/reference.json | Archived inputs and oracle values. |
| captures/app_original.json, captures/app_fixed.json | Archived page observations. |
| EXPECTED.json | Owner-filled original/fixed check totals. |
| PREREG.md, logs/ | Preregistered rules, deviations and run evidence. |
| SOURCE_SHA256.json | Complete source inventory generated after assembly. |
| README.md, CITATION.cff, .zenodo.json, LICENSE | Documentation, citation/deposit metadata and MIT licence. |
| .validate-work/ | Generated corpus, reference and optional re-captures; excluded from the inventory. |

Archive tooling is licensed under MIT, copyright 2026 Mahmood Ahmad; see LICENSE.
