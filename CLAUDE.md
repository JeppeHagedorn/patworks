# PATworks

Native MATLAB R2026b toolbox for chemometrics and process analytical
technology (PAT): spectral preprocessing, PLS/PCA-family models, leak-free
validation, method performance, monitoring and interactive diagnostics.
Version 1.4.0. Public repository of the owner's personal project. Never commit internal,
employer or third-party restricted material (see CONTRIBUTING.md).

## Where things are

| Path | What |
| --- | --- |
| `+patworks/` | The package. Namespaces: `preprocessing`, `regression`, `classification`, `decomposition`, `featureSelection`, `modelSelection`, `validation`, `metrics`, `outliers`, `monitoring`, `detection`, `multiway`, `doe` (plans, and which run next: `suggestRuns`), `io`, `datasets`, `diagnostics`, `plot`, `plotting`, `report`, `app` (the windows), `inspector`, `explain`, `augmentation`, `adaptation`, `compose`, `utils`, `internal` |
| `tests/` | `matlab.unittest` classes (`*Test.m`), fixtures in `tests/fixtures/`, Python tooling tests in `tests/python/` |
| `examples/` | Demos (`demo*.m`, registered in `examples/+demoSupport/registeredDemos.m`) and `learn/` Live Scripts |
| `docs/` | One guide per capability; `docs/VISUAL_STYLE.md` is the plotting contract |
| `buildfile.m`, `buildUtilities/` | `buildtool` gates and the packaging allowlist (`tbxManifest.m`) |
| `tools/` | CI validation (`ciValidate.m`), audits, benchmarks, packaging helpers |
| `third_party/` | Upstream licences and provenance notices |
| `skills/` | User-facing skills for *using* PATworks (shipped): the `patworks-matlab` router and stand-alone companions |

## Non-negotiable conventions

- Samples in rows, variables in columns. All indices are 1-based.
- Estimators, transformers, selectors and `Pipeline` are **value classes**:
  `fitted = template.fit(X,y)`. Never rely on in-place mutation.
- Validate public inputs in `arguments` blocks; name-value options
  (`NumComponents=3`); error IDs `patworks:<area>:<Reason>`.
- No runtime dependency on PLS_Toolbox, `DataSet`, Python or other vendor
  engines. Base MATLAB must run every serial algorithm; Parallel Computing and
  Statistics toolboxes are optional and must be feature-tested, not assumed.
- Anything that learns from data (centering, scaling, scatter correction,
  variable selection, tuning) is fitted inside training splits only.
- Path discipline: `patworks.setup` adds only the repository root. Never use
  `addpath(genpath(...))`, never add `+patworks`,
  never call `restoredefaultpath`, never save `pathdef.m`.
- Public API changes also update `+patworks/Contents.m`,
  `functionSignatures.json`, the relevant `docs/` guide, `CHANGELOG.md`, and
  `buildUtilities/tbxManifest.m` for new shipped resource files.
- Adapted third-party code keeps its author header and gets a notice in
  `third_party/`. Do not add code under non-commercial or non-redistributable
  terms; the robust estimators in `+patworks/+internal/+robust/` are
  clean-room implementations from the published papers.

Path-scoped rules in `.claude/rules/` load automatically for numerical
(`numerics.md`) and plotting/report (`plotting.md`) code. For substantial code
changes use the `patworks-dev` skill.

## Running MATLAB

**Cloud sessions have no MATLAB.** Do not install Octave as a substitute; it
cannot run this code base.

The repository is **public**, so MathWorks licenses MATLAB for GitHub Actions
automatically and every push and pull request runs the full suite
(`.github/workflows/matlab.yml`: `tools/ciValidate.m`, Windows + Ubuntu, base
profile; optional-toolbox profiles via `workflow_dispatch` inputs).

Verification loop:

1. Commit and push to `main`.
2. Find the run: `gh api "repos/JeppeHagedorn/patworks/actions/runs?head_sha=<sha>"`.
3. Read failures: `gh api repos/JeppeHagedorn/patworks/actions/jobs/<id>/logs`.
4. Never report a change as working before a CI run (or the owner's run of
   `reportPATworksTests`) shows it passing.

A full run takes about an hour (four test shards per OS; longer with `[toolboxes]`). Pushes to
`claude/gui-*` branches use the fast lane (Ubuntu, analysis + app tests + app
gallery only; see `docs/CI.md`); a commit only goes to `main` after a full
run, so push the commit to land with `[full-ci]` in its message. GitHub keeps one running and one pending run
per branch: a push during a run queues, and a newer push replaces the pending
one (so batch fixes rather than pushing one at a time).

The owner can also run `patworks.setup; reportPATworksTests` in MATLAB Online
and paste the summary (saved to `artifacts/test-report.txt`).

Local MATLAB (if `which matlab` finds one): run the focused tests first and
iterate with `runtests("tests/<Name>Test.m")`; CI remains the gate. Run full
gates with `matlab -batch "runPATworksTests"` or `buildtool`. Set
`PATWORKS_DEMO_STEPS=echo` to stop demo walkthroughs pausing for input.

## Repository facts

- Work directly on `main`. Use branches only for parallel sub-agents.
- `.claude/settings.json` allows `git push origin <commit>:main` without a
  prompt. Use it only to fast-forward `main` to a commit whose CI run passed
  on every job; never with `--force`, and never for an untested commit.
- `artifacts/`, `release/` and `outputs/` are generated and git-ignored.
- `docs/history/METHODS_COVERAGE.*` and `docs/history/API_STATUS.json` are
  historical; do not edit them. The scripts that made them
  (`tools/auditMethods.py`, `tools/auditPort.py`) need files that are not in the
  repository. The current list of methods is `docs/methods/`.
- `doc/html/` (MATLAB documentation browser, registered by `info.xml`) is
  generated from `docs/*.md`: after editing any guide run
  `python3 tools/buildDocs.py` and commit both. The same command regenerates
  the method catalogue `docs/methods/` from help text; a new public file in
  `preprocessing`, `regression` or `modelSelection` also needs a group in
  `tools/methodCatalogue.json`.

See `CONTRIBUTING.md` for the full contributor checklist and quality gates.
