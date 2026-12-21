---
name: patworks-dev
description: Workflow for changing the PATworks MATLAB toolbox source - adding or fixing estimators, transformers, plots, inspectors, tests, demos or packaging under +patworks, tests, examples or buildUtilities. Use for any code change, refactor, performance optimisation, new public API or release preparation in this repository. Not for answering how to use PATworks for a chemometric analysis (that is skills/patworks-matlab).
---

# Changing PATworks

Project conventions are in `CLAUDE.md`. This skill is the procedure for a
code change and points to the detail you need for specific kinds of change.

## 1. Orient before editing

- Read [docs/ARCHITECTURE.md](../../../docs/ARCHITECTURE.md) once: the
  value-class contract, the shared internal patterns, the app layer and the
  ordered "Adding a public method" checklist.
- Read the guide for the area in `docs/` (e.g. `docs/MODELS.md`,
  `docs/MODEL_SELECTION.md`) and the existing tests for the class or function
  you are changing (`grep -l "<ClassName>" tests/*Test.m`).
- Find a sibling implementation and mirror it: the same `arguments` style,
  error-ID pattern, help-text layout, and `fit`/`transform`/`predict` return
  contract. PATworks favours consistency over local cleverness.
- Check whether the behaviour is pinned by a reference fixture
  (`tests/fixtures/*.json`). Changing pinned numbers needs a stated reason.

## 2. Implement

- Value classes: every `fit` returns the fitted object, and every method
  returns what it changes.
- Public inputs are validated in `arguments` blocks. Internal kernels under
  `+internal` take plain numeric arrays and do no option parsing.
- Numerical and plotting code picks up `.claude/rules/numerics.md` and
  `.claude/rules/plotting.md` automatically. Follow them.
- Performance changes: follow [references/optimisation.md](references/optimisation.md).
- Plots, inspectors, apps and HTML reports: see
  [references/graphics.md](references/graphics.md) for the shared helpers and
  R2026b pitfalls.

## 3. Test

- Add or update a `matlab.unittest` class in `tests/` in the same change.
  Bug fixes get a test that fails without the fix. Assert error IDs with
  `verifyError(@() ..., "patworks:<area>:<Reason>")`.
- Numerical tests compare to a closed form, a fixture or an independent
  computation with an explicit tolerance (`AbsTol`/`RelTol`). Never compare
  an algorithm with itself. For choosing the independent check, metric
  edge cases and speed claims see
  [references/numerical-tests.md](references/numerical-tests.md).
- Tag Windows-only tests `Windows`. Tests needing optional toolboxes must
  feature-test and use `assumeTrue`, so the base profile records a skip.
- If MATLAB is available locally (`which matlab`), run the focused tests
  first (`runtests("tests/<Name>Test.m")`). CI remains the gate.
- **No MATLAB in a cloud session.** Push to `main` and read the CI run as
  described in `CLAUDE.md` ("Running MATLAB"). Do not report a change as
  working until a CI run (or the owner's `reportPATworksTests`) shows it
  passing.

## 4. Finish

Before calling the change done, work through
[references/release-checklist.md](references/release-checklist.md): Code
Analyzer, `Contents.m`, `functionSignatures.json`, demos, packaging allowlist,
docs and `CHANGELOG.md`.
