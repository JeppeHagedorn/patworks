# GUI Phase 3 and pre-v1.0: status and handover

This page is for an agent (or person) picking up the GUI programme and the
pre-v1.0 work mid-flight. It records what has landed, what is open on which
branch, what the owner has decided, what remains, and the working method
that has proven itself: how to brief subagents, run review workflows, use CI
and land on `main`. Read it together with `CLAUDE.md`, `CONTRIBUTING.md`,
`docs/design/GUI_SPEC.md`, `docs/design/REVIEW_LOOP.md`, `docs/APPS.md` and
the historical design `docs/design/PHASE3_DESIGN.md`.

Status as of 2026-12-13: **v1.0.0 released.** The tag `v1.0.0` is on
`main` at `4a248c6`; the GitHub release "PATworks 1.0.0" carries
`PATworks_MATLAB_1.0.0.mltbx`, built and smoke-tested by the tag's CI run
(49109259274). Every branch of the programme is merged and deleted; only
`main` remains. The run ids and checksum are in `docs/history/RELEASE.md`.

## 1. Resume in ten minutes

1. `git fetch origin`; `main` is the only branch. Work after 1.0.0 goes on
   `main` (or short-lived `claude/*` branches for parallel agents) and lands
   after a full green run (section 6.6).
2. The next work is the backlog (section 8), starting with the items marked
   post-v1.0. Record a new release in `CHANGELOG.md` under `[Unreleased]`.
3. The owner's decisions in section 4 stand unless the owner reopens them.
4. MATLAB Online on MATLAB Drive: command-line `git` crashes there (bus
   errors from memory-mapped files). The owner uses MATLAB's own git
   (`gitrepo`, `fetch`, `merge`) on the checkout `/MATLAB Drive/patworks-v1`;
   a file can arrive empty after an update (twice: `+app/Diagnostics.m`),
   restored with `websave` from raw.githubusercontent.com and `copyfile`.

## 2. Landed (on `main`, or in `claude/v1-release`)

| Area | What |
| --- | --- |
| Phase 1 | `patworks.app.Data`, `patworks.app.Preprocessing` |
| Phase 2 | `CVScheme`, `VariableSelection`, `Model`, `Explore`, `Classification`; shared `+app/+internal` (SettingsForm, SpectraView, ScatterView, defaultSplits, calibrationRows, checkRecipe, scriptName) |
| Phase 3a | Shared base: `EstimatorCatalogue` (one catalogue with a `Diagnostics` field), ScatterView in Model and Classification, `SampleSelection` (SampleID + Occurrence keys), `WindowInput`, `Restore=` in every window, gallery states split per window (`tools/+appGallery/`) |
| Phase 3a numerics | `patworks.diagnostics.sampleDiagnostics` (exact PLS), `RangeSelector(Ranges=[a b; c d])`, `writeModelReport` guard |
| Phase 3 contract | Uniform hand-off (`Estimator=`, `Recipe=`, `Splits=`, typed `Curation=`, `Restore`; result fields `Splits/Scheme`, `Selection`, `PCA/Fitted/Samples`, `TestPredicted/TestProcessed`); full Restore in all windows; scan keys counted over the original data; early-review fixes |
| Phase 3 core | `patworks.app.WorkflowState`, `patworks.app.Validation` (regression and classifiers), `patworks.app.Diagnostics` (every catalogue model, grouped Shapley, PLS triage) |
| CI | Gallery resize flake fixed at the cause (`TileHeader`, see 7.1); Windows harness sizes; test jobs get 210 minutes |
| Pre-v1.0 audit 1 | OSC Wold as published (Wold 1998, Fearn 2000), AsLS/ArPLS/AirPLS without warm start (row-wise), SavGol/MSF `Dimension=1` leakage, relative PLS stopping (also in the batched Lanczos engine), bayesianCLS nonnegative sampling and conjugate prior, DModX pooling, RobustPLS residual covariance, AddNoise Poisson, Whittaker 3-variable penalty |
| Pre-v1.0 audit 2 | BatchMonitor cross-validated limits (`LimitMethod`), reference-run replay on the library support, StudentizedResiduals (calibration vs prediction form, `Workset=`), DModX workset factor, LOD noise dof, designSpaceMC joint draws, XAxisInterpolator other widths |
| Inspectors | `ScreeningInspector.recipeOf(ID)`, `docs/design/INSPECTOR_PARITY.md`, inspector section in `docs/DIAGNOSTICS.md` (`ea43e6f`) |
| Phase 3 review fixes | WorkflowState (7: scheme columns as `cal.Samples.<name>`, selection depends on the task, class-column check, undecided VariableSelection sets no stage, `y` only when needed, recipe/splits checks on hand-back, setters clear `Restores`); Validation (3: reports record their cohort and settings, `TestSeen=` names cohorts, CV point status text) |
| Workbench | `patworks.app.Workbench` with Diagnostics and Validation plugged in, and its review fixes (unique stamps, flags-only proposal, refused hand-offs) |
| Diagnostics numerics | `sampleDiagnostics` for PCR, PLS-DA, RobustPLS and KernelPLS, `sampleDiagnosticsSupport`, one studentized-residual definition, the T² calibration and prediction limits, Cook's distance NaN for new rows |
| Diagnostics window | Triage for every supported model, SIMCA per-class contributions, SIMCA and k-NN class scores, PDP/ALE, Esc for importance and refit Cook's; the four PLSInspector features (explained variance per LV, any score pair with T² ellipses, multi-select, residual Q-Q plot) |
| Metrics | MCC (`matthewsCorrelation`, `Scoring="mcc"`), McNemar (`pairedClassifierComparison`), both in the Validation window; BatchMonitor refits its preprocessing per fold; CVScheme replicate-leak wording |
| Pre-v1.0 review | Final review fixes (`cd442a3`): BatchMonitor fold metadata, rank-deficient PLS triage, Validation CV McNemar, script-area keys |
| Robust cutoff | `RobustPLS` and `sampleDiagnostics`: one orthogonal rounding level (`OrthogonalRoundingLevel`) for the fit, `InlierMask` and the triage; fixes the flaky robust test (`claude/v1-robust-cutoff-fix`) |
| iPad fixes | Owner's iPad check of 2026-12-12 (section 4.1): Cmd shortcuts, Cmd+. and Clear/Stop for Esc, plot toolbars and zoom keys, VariableSelection and Diagnostics layout, MATLAB Online placement (`claude/gui-ipad-fixes`) |
| Release | README for 1.0 with its quick starts run in CI (`ReadmeExamplesTest`); version 1.0.0; CHANGELOG `[1.0.0]` with Highlights; `CITATION.cff`; `docs/history/RELEASE.md`; refreshed plot gallery; the apps no longer labelled experimental |

Every numerical change is listed in `CHANGELOG.md` under "Fixed: numerical
results change".

## 3. Open branches

None. Every branch below is merged into `claude/v1-release`:
`claude/diagnostics-numerics2`, `claude/gui-phase3-diagnostics2`,
`claude/gui-phase3-workbench`, `claude/v1-metrics`,
`claude/gui-validation-mcc`, `claude/gui-diagnostics-parity`,
`claude/gui-ipad-fixes`, `claude/v1-robust-cutoff-fix`,
`claude/v1-readme` and `claude/v1-release-prep`. Earlier superseded
branches: `gui-phase3-base`, `-contract`, `-state`, `-validation`,
`-diagnostics`, `-integration`, `-galleryflake`, `-numerics`,
`core-audit-fixes`, `core-audit2-fixes`, and all Phase 0-2 branches.

### 3.1 Review findings (all fixed)

**diagnostics-numerics2** (some PLS numbers change on purpose; record each):

1. Cook's distance for non-calibration rows becomes NaN with a reason (the
   deletion formula with leverage capped at 0.95 is not Cook's distance).
2. One T² convention: N−1 score variances; calibration rows judged against
   (N−1)²/N·Beta(A/2,(N−A−1)/2), new rows against A(N²−1)/(N(N−A))·F (Tracy,
   Young & Mason 1992); ReducedT2 per cohort, comparable across models.
3. Fixture independence: PLS-DA test leverage from the closed form, T²
   limits pinned from scipy, Jackson–Mudholkar from the published formula.
4. RobustPLS archetypes from the Hubert & Vanden Branden (2003) outlier map
   (vertical outlier, good and bad leverage points).
5. Test-row Leverage equals the leverage used in the studentized residual.
6. PLSInspector on a train subset: calibration form only for the model's own
   calibration rows.
7. Support query: report options `sampleDiagnostics` cannot handle (e.g.
   `MissingX="em"`) as unsupported.

**Validation**: reports record their own inputs so `generateCode` always
reproduces them; `TestSeen` per cohort; a clicked CV point reports its
cross-validated prediction.

**Diagnostics**: PLS1 on multi-response data opens; CV of a PLS2 refits the
model inspected; classifier CV toggle works or is disabled with a reason;
permutation importance on training rows says so.

**WorkflowState**: code for categorical/datetime grouping columns; selection
stale when the response changes; Classification keeps `Response`; undecided
selection is not a deliberate "none"; no-Y with labelled schemes; selection
checked against recipe and splits; setters clear stale `Restores`.

**Workbench** (brief): several child windows at once (owner), launched from
the state with `inputStamps(ws, stage)` captured at launch and
`accept(..., InputStamps=t)` inside `transact` (undoable); one window per
stage (focus the existing one); close cascades with a prompt; sidebar in
workflow order with status, summary, Open and Clear; read-only assembled
script; "Review flags in Data" merges a Diagnostics proposal on
original-data keys; Diagnostics and Validation plug in as one registry entry
each; `Curation=` passed to Diagnostics, Explore, Model and Classification
(Model and Classification gain `Curation=` only for scan keys). The
Workbench must not fit, open the next stage, rerun stale stages, choose
hidden defaults or curate outside Data.

## 4. Owner decisions

Made (do not reopen):

- Default CV everywhere: venetian 5; grouped by SampleID when IDs repeat;
  stratified by class for classification; one `defaultSplits` helper.
- Keep every classic inspector; nothing is deprecated.
  `methodPerformanceApp` stays supported for study tables from any method;
  Validation is the route for PATworks models.
- Workbench: several windows at once.
- Diagnostics works for every model (not only PLS); classification support
  is never deferred; Shapley is grouped by contiguous axis intervals by
  default.
- AsLS-family warm start removed; OSC `sjoblom` unchanged with a docs note;
  DModX pools over the rows passed to fit.
- BatchMonitor limits cross-validated by default (resubstitution optional).
- Diagnostics open time: 3 s budget, 6 s allowed on the Windows CI runner;
  the real check is the owner's iPad (Phase 3c).
- Per-scan keys count over the original data everywhere.

Made on 2026-12-11 (all of the previously open questions accepted):

- van der Voet α = 0.05 (the label reads the property).
- Default tuning grids: components 1-10 capped by rank, LS-SVM γ
  1e-2..1e4 in 13 steps, k-NN 1-15.
- Explore: NumComponents min(5), linear scree. RotatedPCA and SparsePCA
  stay **out** of Explore for v1.0 (backlog).
- VariableSelection stability threshold 0.8.
- BatchMonitor refits its `Preprocessing` inside each CV fold.
- Diagnostics gets four PLSInspector features before v1.0: explained
  variance per LV, a selectable component pair with the T² ellipse,
  multi-select, residual Q-Q plot. Other parity gaps go to the backlog.
- Cook's distance is NaN (blank) for non-training rows.
- MCC (Matthews; Gorodkin R_K for K classes) for classifiers, NaN when
  undefined (not sklearn's 0); McNemar paired test (exact and mid-p) in
  v1.0, refusing repeated CV.
- CVScheme replicate-leak wording drafted; the owner edits it at the final
  review.

Made on 2026-12-12:

- The apps drop the "experimental" label for v1.0: window help, `Contents.m`,
  `docs/APPS.md`, the usage skill and the README.
- The README's scripted quick start runs in CI (`ReadmeExamplesTest`; the
  Workbench quick start runs hidden and is closed afterwards).

### 4.1 iPad check 2026-12-12

The owner ran `examples/ipadCheck.m` (main 6003b14) in MATLAB Online on an
iPad with trackpad and Magic Keyboard. Open times (1.5-6.0 s, window
records 0.6-4.2 s) are acceptable to the owner ("it felt fast enough"); the
3 s CI budget stays. Results and what was fixed on
`claude/gui-ipad-fixes`:

| Window | Owner's note | Fixed |
| --- | --- | --- |
| Data | zoom did not work on the iPad | axes toolbar buttons (zoom in/out, pan, reset) on every data plot; + - 0 and Shift+arrows on the plot under the pointer |
| Preprocessing | Ctrl/Cmd+Z did not undo; no Esc key | Cmd (also `meta`) is Ctrl in every shortcut; Cmd+. (Ctrl+.) is Esc; **Clear** in the status bar |
| CVScheme | Cmd+Z did not undo | as Preprocessing |
| VariableSelection | frequency and per-run plots squeezed; "needs rework, direction and idea is great" | frequency plot is half the upper stack; the per-run heat map is a lower-plot choice (Compare the runs by; V) with at most 7 rows of about 16 px and a note naming the rows shown; colour bar beside it; regions panel 280 px |
| Model | cannot zoom with the trackpad | as Data |
| Explore | drag pans the lower plot only | as Data, both scatter tiles included (pan up and down too) |
| Classification | Cmd+Z did not switch back from SIMCA | as Preprocessing |
| Diagnostics | clutter in the upper legends | legends inside each tile (the clearest corner, chosen in MATLAB), limit values in the info line; Explain buttons in two rows; sample text wraps; sidebar scrolls; **Stop** in the status bar for importance, Shapley and refit Cook's (its CV is one call) |
| Validation | fine | toolbar and keys as Data |
| Workbench | fine | - |

Windows in MATLAB Online leave about 170 px on their right for MATLAB
Online's figure list (the screenshots showed Redo and the regions buttons
cut off). Why Cmd+Z failed is not known for certain: AppWindow already
took `command`; the window now also takes `meta`, and
`ipadCheck(Windows="Keys")` lists what the iPad sends, for the next check.
Pinch is Safari's page zoom and never reaches MATLAB. The adversarial review of 82c0251 found the keys
aimed at the last-clicked plot (fixed: a persistent empty motion callback
keeps CurrentPoint at the pointer), editable tables not treated as text
entry, the new keys missing from every window's F1 help, Validation's
performance plots losing their toolbar after `cla reset`, the MATLAB
Online window still centred under the figure list, stale reset limits and
a clipped heat-map note; all fixed on the same branch.

### 4.2 iPad check 2026-12-13

The owner preferred MATLAB's own plot navigation to the push buttons and
zoom keys of section 4.1 ("the native matlab plotting functionality is
better. please revert to that"), and Cmd+. closed the window in MATLAB
Online. On `claude/v1-native-nav`:

- `PlotNavigation`, the + - 0 and Shift+arrow keys, `navigatePlot`,
  `keyTarget` and the persistent empty motion callback are gone. Every
  data plot of every window has MATLAB's default axes toolbar and default
  interactions (`patworks.app.internal.nativeNavigation`; AppWindow
  applies it to every axes once the window is built). The places that
  hid the toolbar, set `Interactions` or called
  `disableDefaultInteractivity` (ScatterView, SpectraView, CVScheme,
  Model, Classification, Explore, Diagnostics, VariableSelection,
  Validation) use it instead; Validation applies it again after
  `drawPerformance` (`cla reset`).
- Selection: the axes `ButtonDownFcn` still receives a click with the
  interactions on; a click acts on release without movement. A Shift
  press turns the interactions off until the release, so Shift+drag
  draws a box; Brush to cut turns them off while it is on.
- Ctrl+. is Esc (the key probe showed it as `period` with `control`); Cmd+.
  has no meaning in PATworks and the docs say MATLAB Online closes the
  figure on it.
- `ipadCheck(Windows="Keys")` keeps the events outside the probe figure,
  so closing it first no longer errors with "Invalid or deleted object".

## 5. Remaining work, in order

Nothing for 1.0.0: it is released. Post-v1.0 work is the backlog in
section 8, in the order the owner chooses.

Rough cost from the work so far: a builder or fixer run is 300-700k subagent
tokens; a review workflow (3 reviewers + 3 verifiers) is 0.5-0.8M and 5-10
minutes; a full CI run is about 50 minutes including queueing since the
suite was sharded (3 shards per OS; Windows shard 1 is the slowest job;
the shard-job limit is 120 minutes).

## 6. Working method

### 6.1 Roles

- **Coordinator** (the main session): decides, briefs, merges, verifies CI
  itself and lands. Keeps its context small: delegates code, CI-log triage
  and long reads. Never relays a subagent's claim without checking CI.
- **Builder**: one per disjoint area, on its own `claude/gui-*` branch in an
  isolated worktree, branched from the commit it needs (often another
  branch, not `main`).
- **Fixer**: resumes the original builder (it has the context) with the
  confirmed findings; otherwise a new agent with the findings file.
- **Integrator** (optional): merges several green branches and resolves
  registry conflicts; the coordinator can do this itself (section 6.5).
- **Review workflow**: read-only reviewers per dimension, each followed by
  an adversarial verifier (section 6.4).
- **Owner**: decisions, GitHub actions this session cannot do (re-running
  jobs), the iPad check.

Run independent builders in parallel, but mind CI capacity: GitHub gives a
public repository about 20 concurrent jobs and a full run uses 3-4, so more
than five or six branches on full CI at once mostly queues.

### 6.2 Briefing a subagent

A brief is the agent's only context. Include:

- Branch name, the exact base commit, and which branches to merge when they
  move. "Never push to main."
- What to read first: the design section, the docs section, the closest
  existing window to copy, the helpers to reuse.
- The scope as a numbered list, with the owner decisions that apply.
- The invariants (section 7) spelled out, not referenced.
- Tests and docs expected: test class, gallery state file under
  `tools/+appGallery/`, `Contents.m`, `functionSignatures.json`,
  `minimal_calls.json`, `docs/APPS.md` then `python3 tools/buildDocs.py`,
  CHANGELOG (own entries only).
- CI: fast lane on `claude/gui-*` pushes, final push with `[full-ci]`,
  "done" means every job of a full run succeeded; before every push
  `git diff origin/main --name-only` must list only its area.
- Report: head sha, run id, per item done or why not, shared-helper
  changes, measured numbers, anything deferred, and decisions for the owner.

When a review or the owner adds scope mid-flight, send it to the running
agent (it keeps its context) rather than starting a new one.

### 6.3 Branches, merges and safety

- Builders merge other branches in; history is never rewritten
  (force-push is refused anyway).
- After a merge, run `git diff --name-only --diff-filter=U` before
  `git add`; resolve registry files by keeping both sides, then check JSON
  parses, gallery lists are valid MATLAB, and no `<<<<<<<` remains.
- A plain union of conflict hunks can split a section in `docs/APPS.md`:
  check where each `##` section lands and rebuild the file if needed.
- Regenerate `doc/html` and `docs/methods` with `python3 tools/buildDocs.py`
  after any guide or help change, and commit both.
- If the coordinator pushes a merge onto a builder's branch, tell the
  builder to `git fetch && git reset --hard origin/<branch>` before it
  commits again. Incident: a builder committed its stale tree on top of such
  a merge and silently reverted 51 files of audit fixes; it was caught only
  because the commit touched 68 files for an app-only change.
- Before landing any branch, check its scope:

  ```bash
  git diff --name-only origin/main <sha> | grep -vE \
    '^(\+patworks/\+app/|tests/App|docs/|doc/html/|CHANGELOG|tools/|skills/|functionSignatures|\+patworks/Contents|tests/fixtures/minimal|SKILLS|README|\.github/|examples/)'
  ```

  (adapt the pattern to the branch's intended area; anything listed must be
  explained).

### 6.4 Review workflows

Each phase, each numerical fix branch and each pre-release audit gets a
review workflow before landing (owner-approved). Pattern: one reviewer per
dimension, piped into one verifier per reviewer, structured output, no
barrier between stages. Verifiers are told to default to "refuted" when a
claim rests on an unverified assumption: with that instruction they refute
20-40 % of findings; without it they refuted none. Every review so far has
found real defects, including majors, so do not skip them.

Template (pass inline as the Workflow script; adjust `BASE` and `DIMS`):

```js
export const meta = {
  name: 'phase-review',
  description: 'Review <scope> with adversarial verification',
  phases: [{ title: 'Review' }, { title: 'Verify' }],
}
const BASE = `Repository /home/user/patworks (no MATLAB here; review by reading code and maths).
READ-ONLY: no edits, checkouts, commits or pushes. Code: <ref and diff command>.
Owner rules: <section 7 invariants>. Report only real defects (wrong numbers, leakage,
broken invariant, contract mismatch, stale Restore, MATLAB errors, misleading UI text),
with file, line and a concrete scenario. No style nits.`
const DIMS = [ {key:'a', focus:'...'}, {key:'b', focus:'...'}, {key:'c', focus:'...'} ]
const F = {type:'object', properties:{findings:{type:'array', items:{type:'object', properties:{
  id:{type:'string'}, severity:{type:'string', enum:['blocker','major','minor']}, file:{type:'string'},
  line:{type:'number'}, claim:{type:'string'}, evidence:{type:'string'}},
  required:['id','severity','file','claim','evidence']}}}, required:['findings']}
const V = {type:'object', properties:{verdicts:{type:'array', items:{type:'object', properties:{
  id:{type:'string'}, verdict:{type:'string', enum:['confirmed','refuted','uncertain']},
  reason:{type:'string'}}, required:['id','verdict','reason']}}}, required:['verdicts']}
return await pipeline(DIMS,
  d => agent(`${BASE}\nFocus: ${d.focus}\nPrefix ids with '${d.key}-'.`,
             {label:`review:${d.key}`, phase:'Review', schema:F}),
  (r, d) => (r && r.findings.length)
    ? agent(`${BASE}\nAdversarially verify each finding by reading the code yourself; try to refute.
Default to refuted when the claim rests on an unverified assumption. Findings: ${JSON.stringify(r.findings)}`,
            {label:`verify:${d.key}`, phase:'Verify', schema:V})
        .then(v => ({area:d.key, findings:r.findings, verdicts:v ? v.verdicts : null}))
    : ({area:d.key, findings:[], verdicts:[]}))
```

Afterwards read every verdict from the run's `journal.jsonl`, save the
findings to a file the fixer can read, and send the confirmed ones (and the
uncertain ones that are cheap) to the fixer with a concrete fix direction.
Tell the owner which numbers will change before a numerical fix lands.

Dimensions that worked: GUI phase review (Restore and staleness;
contract vs `docs/APPS.md`; shared helpers and leakage; one per new window);
numerical review (one per namespace or per model family, with "cite the
published method" in the brief).

### 6.5 Integration branch

When several branches are green or nearly so, build one
`claude/gui-phase3-integration`-style branch from `origin/main` and merge
them in order (fixes first, then dependants). One full run then lands all
of them, instead of one run per branch each needing a fresh merge of the
moving `main`. Push it; if a component later changes, merge again.

### 6.6 Landing

`main` only moves to a commit whose CI run passed on every job:

```bash
git fetch origin
gh api repos/JeppeHagedorn/patworks/actions/runs/<run>/jobs --jq '.jobs[]|"\(.name) \(.conclusion)"'
git merge-base --is-ancestor origin/main <sha> && git push origin <sha>:main
```

Skipped jobs (plot gallery, package, release attach) are normal on
branches. A job cancelled by a GitHub internal error or by the timeout has
not passed: the owner can press "Re-run failed jobs" (this session's token
cannot), or push a new `[full-ci]` commit. A re-run attempt that passes
makes the run pass.

### 6.7 CI reference

- `.github/workflows/matlab.yml` with `tools/ciValidate.m`. Pushes to
  `claude/gui-*` use the fast lane (Ubuntu, app tests, about 8 minutes)
  unless the head commit message contains `[full-ci]`; other branches
  always run the full suite: Windows and Ubuntu base, each in three shards
  (`tools/ciShards.m`, Code Analyzer in shard 1), a `Coverage floors
  (merged shards)` job that merges the shards' coverage and enforces
  `tools/coverageFloors.json` (`tools/mergeCoverage.py`), and the app
  gallery. See `docs/CI.md`, "Shards".
- GitHub keeps one running and one pending run per branch; batch fixes.
- Read failures: `gh api repos/JeppeHagedorn/patworks/actions/jobs/<id>/logs`;
  the MATLAB test summary is between "Failure Summary:" and "Totals"; code
  analysis errors are in the SARIF of the `matlab-*` artifacts.
- `gh api` REST only (no GraphQL, no `gh pr`).
- A small poll loop on `actions/runs?head_sha=<sha>` until every run is
  `completed` is enough to wait for CI; keep it under the background time
  limit and check by hand if it stops.

## 7. Conventions established in Phase 3

### 7.1 Invariants every window keeps

- `result(app)` minus `Restore` is `isequal` to `eval(generateCode(app))`
  (`isequaln` where NaN can occur); `Restore` is compared with `isequaln`.
- Nothing automatic: no computation, opening or rerun the user did not ask
  for; expensive views (CV, importance, Shapley, PDP/ALE, assessments) run
  on an explicit action, with an explicit seed, and Esc stops them where
  the work can be chunked without changing the result.
- Anything learned from data is fitted on calibration rows only.
- Per-scan exclusion; the original X is kept; scan keys (SampleID +
  Occurrence) count over the original data.
- Never hide spectra for speed (SpectraView line budget then density view).
- Trackpad and keyboard: every action has a key, clicks act on release
  within 3 px, every public method calls `requireWindow()`.
- Open budget 3 s (Diagnostics: 6 s on the Windows CI runner); edits about
  300 ms; timing tests print their breakdown.
- Text that changes inside a tiled-layout tile goes through
  `patworks.app.internal.TileHeader` or `ScatterView(..., FixedHeader=true)`,
  never `ax.Title`/`ax.Subtitle`: the tiled layout sometimes keeps a stale
  measurement when such text changes while a hidden window gets its real
  size (the gallery resize flake). `AppLayoutStabilityTest` opens each
  registered state several times; add new windows to it.
- A `WordWrap` label in a sidebar gets a fixed row,
  `AppTheme.wrappedHeight(text)`, set with the text (Diagnostics model
  text, Explore selection text, Preprocessing summary), not a `'fit'` row
  sized by the browser's measurement.
- Nothing hidden sizes the plots: the help overlay spans the plot area's
  rows and scrolls; a window whose tiles need room sets
  `minimumPlotHeight` (Diagnostics, VariableSelection: 640 px; at most
  654 px, the plot area of the default window on a 768 px screen) and its
  plot area scrolls below that.
- App legends are placed by MATLAB: a named corner, `northoutside`, or
  `ScatterView(..., LegendLocation="corner")` (the clearest corner from
  `chooseCorner`, set when the data or the limits change), never `"best"`, which the
  browser places. A legend is made once and updated through
  `PlotChildren`, not by calling `legend` again on every draw.
- Error IDs `patworks:app:<Reason>`; options in `arguments` blocks.

### 7.2 Hand-off contract

See `docs/APPS.md`, "Handing results from one window to the next". The
Workbench drives windows only through it and `WorkflowState`:
`t = inputStamps(ws, stage)` at launch, `Restore=ws.Restores.<stage>`,
`ws = accept(ws, window, result(app), InputStamps=t)` on Committed.

### 7.3 Numerical work

- Cite the published method in the help; test against an independent
  reference (closed form, NumPy/scipy fixture computed independently, or a
  fixed-seed simulation with a tolerance that cannot flake).
- Leakage: preprocessing steps that learn across rows are never hoisted
  out of CV folds.
- One definition per statistic across the library (e.g. studentized
  residuals: calibration rows e/(s√(1−h)), new rows e/(s√(1+h)),
  s² = SSE/(n−A−1), h = 1/n + centred score leverage).
- Departures from chemotools are recorded in
  `third_party/CHEMOTOOLS_LICENSE.txt`.

## 8. Backlog

Post-v1.0 (owner decisions of 2026-12-12 and 2026-12-13):

- Intermittent layout checks on Windows: `AppLayoutStabilityTest` for the
  Diagnostics states (triage, simca, qq, scores) differs by 7-11 % in about
  one open in 140 while every MATLAB-side property is the same (limits,
  ticks, texts, legend positions, components, grid rows, scroll
  positions). In the captures of run 49337089377 (artifact
  `matlab-R2026b-windows-2022-base`, `layout/`) the opened window matches
  MATLAB (legend 162 px wide, as its Position; toolbars at the axes'
  corners; titles at the axes' left edges). The resized one does not: its
  legends are drawn wider (longer item tokens), and the toolbars, the
  right tile's TileHeader text and the lower legend sit 45-95 px left of
  their axes, by about what the 100 px narrower detour size (800x600)
  moved them. The browser kept part of the plots' decorations from the
  detour size while it redrew the axes at the final size. The legends now
  have corners chosen in MATLAB (no "best"), the lower legend is no longer
  rebuilt on every draw, and the probe saves the detour capture
  (`-detour.png`); the captures keep the toolbars, as users see them.
  Open until runs show that the decorations no longer differ (run
  49415728683 passed, but so did 49377025574 before the change). Run
  49592728179 (Windows) failed it once more, on `diagnostics-simca` (open 3
  differed by 5.7 %, no MATLAB property moved).
- `exportapp` on Windows sometimes fails with
  `MATLAB:ui:figure:ExportUnsuccessful` in the probe's settle step (runs
  49470081275, 49551441824, 49590240367). Now retried: `probeAppLayout` and
  `renderAppGallery` export through `tools/exportAppRetrying.m`, which on
  that error ID alone calls drawnow, pauses 0.5 s and exports again, at
  most twice, printing `exportAppRetrying: ... retry k of 2` in the CI log,
  then rethrows. The image comparisons and layout checks are not retried.
  Open until the logs show whether a retry succeeds (the export helpers
  local to the app tests are not covered).
- MATLAB Online: whether Shift+drag selection also pans there (native
  navigation) was not reported in the last iPad check.

- Explore's scatter tiles stay side by side below GUI_SPEC's 480 px (about
  250 px each at 1024x768, 370 px at 1280x800); their info lines are now
  broken into lines of at most 36 characters so they no longer collide. A
  layout that stacks them below a width was not taken: it would change the
  tiled layout while a hidden window gets its size
  (`AppLayoutStabilityTest`). Owner decision if 480 px is to hold there.
- PLSInspector views still left out (reasons in `INSPECTOR_PARITY.md`): the
  several-component inner-relation grid, the 3-D triage, statistics by
  batch with bootstrap intervals (a Validation window feature) and the
  one-call figure export.
- 2-D tuning: left out for now: components × preprocessing, LW-PLS and
  KernelPLS grids, SIMCA components × confidence.
- Missing calibration data, "PCA-EM imputation, then PLS": estimate only
  the missing training cells by PCA-EM (observed training values kept),
  then fit PLS on the completed training data with a stored covariance
  factor for TSR of gapped test rows. An external review measured pooled
  RMSECV 0.044 against 0.479 for PLS with `MissingX="em"` (3 LVs, 4 folds;
  0.343 against 0.569 with 2 LVs, 3 folds; complete-training control 0.043
  and 0.250) on the synthetic 30×12 fixture of `MissingDataFitTest` only.
  Before it becomes an option or a default it needs a comparison on real
  spectra with gaps under nested validation, against PLS-EM with a PCA
  start and a bounded iteration. Model selection now rejects non-converged
  EM folds (`patworks:modelSelection:EMNotConverged`), which is the
  current safeguard.
  On real spectra the beer lesson shows no difference either way: in
  `beerImputationCheck` (40 calibration beers, one cell in nineteen hidden,
  five folds, three-component PLS with TSR on gapped validation rows) the
  PCA fill reconstructed the hidden training absorbances about 21 times
  better than the column mean (RMSE 0.00185 against 0.0381), and the pooled
  out-of-fold extract RMSEs (0.931 PCA fill, 0.891 mean fill, 0.935 on
  complete spectra, °Plato) show that these gaps do not measurably worsen
  prediction. That is no evidence against PCA-EM-then-PLS, and none for it:
  it needs a nested comparison on real spectra with larger gaps before it
  becomes an option or a default.
- Cleanup left from the external Learn review (`CandidateFutures` and
  `mustBeNJobs` were removed in wave 5): migrate `candidatePool`
  (`ParallelPolicyTest`, `tools/benchmarkSearchExecution.m`) to the shared
  scheduler, keeping the open-pool and no-pool tests; decide which
  `+internal/+learn` helpers stay supported and replace the arity checks of
  `verifyInstalledLearn` with checks of installed lesson behaviour; move
  the shared `score` body of `LinearRegressor`, `NativeRegressorBase`,
  `GaussianProcess`, `LSSVM`, `RobustPLS` and `SVR` into one internal
  helper (compare old and new results first: row vectors, weights, missing
  responses); share the tuning-control mapping of the Model and
  Classification windows; and only with tests of axes, names, sample IDs
  and row order, consolidate the repeated `transformMetadata` methods.
