# Contributing to PATworks

PATworks is a native MATLAB R2026b toolbox. This guide covers how to set up a
checkout, the conventions the code follows, and the checks a change must pass
before it is merged. [Architecture](docs/ARCHITECTURE.md) maps the code (the
base classes, the shared internal patterns and the app layer) and has the
step-by-step checklist for [adding a public method](docs/ARCHITECTURE.md#adding-a-public-method).

## Setup

1. Use **MATLAB R2026b**. Parallel Computing Toolbox and Statistics and Machine
   Learning Toolbox are optional for users. `runPATworksTests` exercises them,
   so without them use the base CI profile in [`docs/CI.md`](docs/CI.md),
   which reports their tests as expected skips.
2. Open the repository root and run:

   ```matlab
   patworks.setup        % adds only the repository root to the path
   ```

   Never add `+patworks` to the path, never use
   `addpath(genpath(...))`, and never save a `pathdef.m`. Tests and tools
   restore the caller's path themselves.

## Code conventions

- **Data layout.** Samples in rows, variables in columns. All sample, variable
  and component indices are 1-based.
- **Value classes.** Transformers, estimators, selectors and `Pipeline` are
  value classes. `fit` returns the fitted object
  (`fitted = template.fit(X,y)`); nothing is mutated in place.
- **Inputs.** Validate public inputs in `arguments` blocks. Use name-value
  options (`NumComponents=3`), and end every function with `end`.
- **Errors.** Raise errors and warnings with three-part identifiers,
  `patworks:<area>:<Reason>` (for example `patworks:io:FileNames`), so tests
  can assert on them. One area per namespace: a file in `+patworks/+<ns>/`
  (including `+<ns>/+internal`) uses `<ns>` as the area; `Pipeline` uses
  `pipeline`, `SpectralData` `data` and `Curation` `curation`. Only the cross-cutting areas
  `estimator` (`NotFitted`, `FeatureMismatch`, `MissingResponses`), `data`,
  `arguments`, `parallel`, `robust`, `missing` and `deprecated` may be raised from any
  namespace. No two-part `patworks:<Reason>` IDs. Run
  `python tools/auditErrorIds.py --check` after adding identifiers; the rule
  and its exceptions are in
  [`docs/design/ERROR_IDS.md`](https://github.com/JeppeHagedorn/patworks/blob/main/docs/design/ERROR_IDS.md).
- **Help text.** Start each public file with an H1 line (`%Name - summary`),
  then the usage, an `Options:` block that names every option, an
  `Example:` block that runs headless on bundled or generated data, a
  `See also` line and, for a published method, a `References:` block.
  `HelpContractTest` enforces this in the gated namespaces and runs every
  example.
- **No vendor runtimes.** Do not call PLS_Toolbox, `DataSet`, Python or other
  external engines from toolbox code. Python is allowed only in `tools/` and
  `tests/python/` for generating reference fixtures.
- **Leakage.** Anything that learns from data, including centering, scaling,
  scatter correction, wavelength selection and hyperparameter search, must be
  fitted inside training splits only.

Path-scoped rules in [`.claude/rules/`](https://github.com/JeppeHagedorn/patworks/tree/main/.claude/rules) load automatically
when Claude Code edits matching files, and apply to human contributors too:

- [Numerics](https://github.com/JeppeHagedorn/patworks/blob/main/.claude/rules/numerics.md): no
  reflection (`isprop`, `isa`, option parsing) inside per-fold or per-LV
  loops, vectorized component-path metrics, `rcond`/Cholesky guards on
  normal-equation shortcuts, and reproducible `RandStream` substreams in
  `parfor`.
- [Plotting and reports](https://github.com/JeppeHagedorn/patworks/blob/main/.claude/rules/plotting.md):
  viridis and tab10 palettes, coral red (`#E15759`) for limits, shared helpers
  (`styleAxes`, `metricsBox`, `enableInteractiveLegend`, `attachDataTips`) and
  an explicit light theme. See [`docs/VISUAL_STYLE.md`](docs/VISUAL_STYLE.md).

For performance work, measure before and after with `timeit`, confirm
numerical agreement (≤ `1e-13` where the algorithm is deterministic), and
record results in [`docs/history/PERFORMANCE_BENCHMARKS.md`](https://github.com/JeppeHagedorn/patworks/blob/main/docs/history/PERFORMANCE_BENCHMARKS.md); [`docs/PERFORMANCE.md`](docs/PERFORMANCE.md) is the user guide.

## Tests

- Tests are `matlab.unittest` classes named `tests/<Name>Test.m`. Shared
  numeric references live in `tests/fixtures/`.
- Add or update tests in the same change as the code. Bug fixes need a test
  that fails without the fix.
- Tag Windows-only tests with `Windows`; they are skipped elsewhere.
- Interactive demo walkthroughs pause for input in a desktop session. Run the
  full suite in batch mode (`matlab -batch ...`) or through `buildtool`.

```matlab
runtests("tests/DatasetsTest.m")   % one class while iterating
runPATworksTests                   % full suite, strict discovery
```

### Conformance suite

`tests/ConformanceTest.m` runs one contract against every estimator,
transformer, selector and detector. It scans `+patworks` (outside
`+internal`) for concrete value classes with a public `fit` method, so a new
class is tested as soon as it exists. What every class must pass, on tiny
seeded data (`testSupport.conformanceData`, 24-by-40):

- **Value semantics.** `fit` leaves the template unfitted and unchanged;
  fitting it again does not change an earlier fitted object.
- **SpectralData.** Fitting and predicting on a `SpectralData` gives the
  numbers of the matrix call.
- **Width.** `predict`/`transform` with one variable fewer raises
  `patworks:estimator:FeatureMismatch` (or the documented identifier listed
  in the recipe).
- **Non-finite input.** `NaN` or `Inf` in X, and `NaN` in y, raise a clean
  error at fit, unless the class accepts missing values (`acceptsMissingX`,
  `MissingY="omit"`, or `missingX`/`missingY` in the recipe).
- **Degenerate shapes.** One and two samples, one variable, n < p, too many
  components, a constant column or response, a row-vector y, an unused
  category and a one-member class either work (finite output of the right
  size; `NaN` only with a `patworks:` warning) or raise a clean error.
- **Save/load, determinism, side effects, sizes.** A reloaded object
  predicts identically; two fits agree and leave `rng` untouched; no figure
  stays open and every warning has an identifier; `predict` returns
  n-by-q and `transform` n-by-k, consistent with `NumFeaturesOut`,
  `getFeatureNamesOut` and `transformMetadata`.

A *clean* error has an identifier starting with `patworks:` or one from
argument validation (`MATLAB:validators:*`, ...). MATLAB's internal errors
(`MATLAB:badsubscript`, `MATLAB:index:*`, `MATLAB:nonExistentField`,
dimension mismatches, errors without an identifier, ...) must never reach a
user; the list is in `tests/+testSupport/isCleanError.m`, shared with
`OptionContractTest`. Fix such a crash in the source with an input check or
a guard (`patworks:<namespace>:<Reason>`), not in the test.

**Adding a recipe.** A class without an entry is built with `Class()` and
fitted on the default data of its namespace: classification on X and class
labels, regression and featureSelection on X and y, multiway on a 3-way
array, everything else on X alone. If that is not enough, add an entry to
`tests/fixtures/conformance_recipes.json`:

```json
{"class": "patworks.featureSelection.VIPSelector", "fit": "X",
 "construct": "patworks.featureSelection.VIPSelector(fit(patworks.regression.PLS(NumComponents=2), X, y))"}
```

`construct` is a MATLAB expression in the training data `X` and `y`;
`fit` is the data kind (`X`, `X,y`, `X,labels`, `tensor`, `tensor,y`,
`paired`), `fitExpression` and `apply` are expressions in `obj`/`fitted`,
`X`, `y` and `M` (X as a matrix) for calls that need metadata. Use
`NJobs=1` and small iteration counts; mark a slow class `"slow": true`
(value semantics, SpectralData, width and save/load only) and say why in
`"slowReason"`. `exclude` drops
one check and `knownBugs` records a real bug left for later (reported with
`assumeFail("Known bug: ...")`); both need a reason. A class that cannot run
the contract at all goes under `skipped` with its reason. The comment at the
top of the JSON file lists every field.

## Quality gates

From the repository root:

```matlab
buildtool                % check -> discovery -> test -> coverage
buildtool package        % also builds the .mltbx under release/
addpath('tools'); ciValidate(Profile="local-base", Mode="base-path")   % what CI runs
```

| Gate | Requirement |
| --- | --- |
| `check` | Code Analyzer reports **zero errors** over the package, examples, skills, tests and build tools. Warnings are recorded in `artifacts/build/code-issues.sarif`. |
| `discovery` | Every `tests/**/*Test.m` file loads and produces at least one test case. |
| `test` | All test cases pass. JUnit and coverage reports are written to `artifacts/build/`. |
| `coverage` | `buildtool` reports line coverage. CI enforces it: in the base profile each `+patworks` namespace must stay at or above its floor in `tools/coverageFloors.json` (`patworks:ci:CoverageFloor`). |

CI ([`.github/workflows/matlab.yml`](https://github.com/JeppeHagedorn/patworks/blob/main/.github/workflows/matlab.yml))
runs the same analysis, discovery and tests through `tools/ciValidate.m` on
Windows and Ubuntu (base profile, `Mode="base-path"`) for every push and
pull request, and also checks the per-namespace coverage floors. A change
that lowers a namespace below its floor fails CI even though `buildtool`
passes; add tests, and raise a floor when coverage improves (lower one only
with a reason in the commit message). See [`docs/CI.md`](docs/CI.md) for the
optional-toolbox profiles, the coverage floors and the app gallery.

## Adding or renaming public API

The ordered checklist for a new public class or function, with the test
that fails for each missed step, is in
[Architecture: adding a public method](docs/ARCHITECTURE.md#adding-a-public-method).
In short, when a public function, class or demo is added or renamed, also update:

- [`+patworks/Contents.m`](+patworks/Contents.m), the package index.
- [`functionSignatures.json`](functionSignatures.json), for tab completion.
- [`tests/fixtures/minimal_calls.json`](https://github.com/JeppeHagedorn/patworks/blob/main/tests/fixtures/minimal_calls.json),
  the minimal inputs `OptionContractTest` calls it with.
- [`tools/methodCatalogue.json`](https://github.com/JeppeHagedorn/patworks/blob/main/tools/methodCatalogue.json),
  for a new file in `preprocessing`, `regression` or `modelSelection`.
- [`examples/+demoSupport/registeredDemos.m`](examples/+demoSupport/registeredDemos.m)
  and [`demos.xml`](demos.xml), for new demos.
- [`buildUtilities/tbxManifest.m`](https://github.com/JeppeHagedorn/patworks/blob/main/buildUtilities/tbxManifest.m), if a new
  resource file (data, figure, doc asset) must ship in the toolbox. Files not
  on the allowlist are left out of the `.mltbx`. Developer-only files belong in
  `tests/`, `tools/` or `.github/`.
- The relevant guide in `docs/` and the README capability table.
- [`CHANGELOG.md`](CHANGELOG.md), under the upcoming version.

Renaming a released option or property keeps the old name for at least one
minor release:

- Option: declare the new name with its default and the old name *without* a
  default (it is then absent unless passed), and resolve it right after the
  `arguments` block with
  `options = patworks.internal.deprecatedOption(options, "Old", "New", "Owner", default)`.
  It warns `patworks:deprecated:Old` once per session and raises
  `patworks:arguments:AliasConflict` when both names disagree. Name the alias
  in a help Notes line (the help contract requires every option to be named).
- Fitted property: rename it and add the old name as a
  `properties (Dependent, Hidden)` alias whose getter returns the new value
  (no warning, so loops stay quiet).
- Add the case to `tests/ApiAliasTest.m` and a line under "Deprecated" in the
  CHANGELOG. Names added in the current, unreleased cycle are renamed without
  an alias.
- Keep internal struct fields (e.g. `Metadata.XAxis`) and stored result
  fields when the user-facing option is renamed; a function that echoes the
  option may add the new field next to the old one.
- Removing an alias later: delete the old option, property and help Notes
  line, replace its `ApiAliasTest` case with one that checks the old name is
  rejected, and list it under "Removed" in the CHANGELOG with the migration
  (the old → new table for users is in `docs/INSTALLATION.md`, "Upgrading").

`docs/METHODS_COVERAGE.md` and `docs/METHODS_COVERAGE.json` are generated by
`tools/auditMethods.py` (an audit of the original method port, which needs
the cached upstream snapshots and demo reports); regenerate them rather than
editing by hand. They stay in the repository and are not shipped in the
toolbox; users have the method catalogue (`docs/methods/`).

### Teach one task across Learn, guides and help

Begin with a question someone can answer from a result. For example,
"Can I still predict with a lost wavelength band?" has three entry points.

| Surface | Author here | Verify |
| --- | --- | --- |
| Learn | [Lesson checklist](https://github.com/JeppeHagedorn/patworks/blob/main/examples/learn/README.md#add-a-learn-lesson) and the [curriculum](docs/LEARN_CURRICULUM.json) | Run the lesson, inspect `learnResult` and test the decision independently. |
| Documentation browser | A guide such as [Missing values](docs/MISSING_DATA.md) plus a link in [the guide index](docs/README.md) | Run the guide's examples in order, rebuild and check the page and its section links. |
| Command Window | The public function or class help | Include the syntax, defaults, a small runnable example, failure guidance and related methods. Check `help` and `HelpContractTest`. |
| Portable skill | [Task modules](skills/patworks-matlab/references) | Keep the example standalone and run `SkillExamplesTest`. Use `python3 tools/skillContext.py` to check reading size. |

The lesson finder in `docs/LEARN.md` is generated. Edit the lesson questions
in `examples/learn/README.md` or the starting paths in `tools/learnCatalogue.py`.
The build checks that every lesson file appears exactly once in the table
and in the curriculum. In a checkout, run `python3 tools/buildDocs.py`,
then `python3 tools/buildDocs.py --check`.
Run the fast maintenance checks from the repository root with
`python3 -m unittest discover -s tools -p "test_*.py"`.

`doc/html/` (the guides in MATLAB's documentation browser) is generated from
`docs/*.md` by `tools/buildDocs.py` (Python 3, standard library only). After
editing a guide, run `python3 tools/buildDocs.py` and commit `doc/html` with
it; `DocumentationBrowserTest` fails when the two disagree. Never edit the
HTML.

`GuideExamplesTest` runs every guide's ```` ```matlab ```` blocks in order in
one workspace. Write examples that run on a bundled dataset where you can. A
block written for the reader's own data (`X`, `y`, `cube`, ...) gets the line
`<!-- not run: template for your own data -->` directly above its fence; the
comment is invisible on GitHub and in the documentation browser. A block that
needs the Statistics and Machine Learning Toolbox gets `<!-- needs Statistics -->`
instead and runs only where the toolbox is licensed. The same
test fails when a public class or function is named in no guide or concept
page.
`ReadmeExamplesTest` runs the quick starts in `README.md` the same way (the
Workbench with `Visible="off"`, closed afterwards); its Testing block is
marked `<!-- not run -->`.

The method catalogue (`docs/methods/`) is generated by the same command from
the first help line and the `Options:` block of every public file, grouped by
`tools/methodCatalogue.json`. A new public class or function must be placed in
a group there when its namespace has groups (preprocessing, regression,
modelSelection), and the pages rebuilt; `MethodCatalogueTest` fails until both
are done. Edit help text or the JSON, never the catalogue pages.

## Third-party code and data

PATworks' own code is MIT-licensed ([`LICENSE`](LICENSE)). Code, palettes or
data adapted from elsewhere keep their original terms:

- Keep the original author header in adapted files and name the source,
  version and licence.
- Add or update the matching notice in [`third_party/`](third_party/), and the
  *Components under other terms* list in `LICENSE` if the licence differs
  from MIT.
- Do not add code whose licence forbids redistribution or restricts
  commercial use. The robust estimators (`+patworks/+internal/+robust/`) are
  independent implementations written from the published papers; keep them
  that way and do not port code from other robust-statistics libraries.
- New datasets need an entry in
  [`studies/catalog.json`](+patworks/+datasets/data/studies/catalog.json)
  (source, credit, citation, terms, SHA-256) and a section in
  [`third_party/PUBLIC_STUDIES_NOTICE.md`](third_party/PUBLIC_STUDIES_NOTICE.md).

## Commits and pull requests

There are two workflows, and both end with a green full CI run on `main`:

- **External contributors** work on a branch (or fork) and open a pull
  request against `main`. CI runs the full suite on the pull request; it
  must pass before the maintainer merges.
- **The maintainer and the coding agents** work directly on `main`, using
  branches only for parallel work. A commit reaches `main` only after a full
  CI run of that commit passed on every job (it is then fast-forwarded).

Two CI conventions matter for both:

- Pushes to `claude/gui-*` branches use the GUI fast lane: Ubuntu only, Code
  Analyzer on everything but only the app tests and the app coverage floor.
  Put `[full-ci]` in the head commit message to run the full suite on such a
  branch; every other branch, pull request and manual run is always full.
- `[package]` in the head commit message also builds and smoke-tests the
  `.mltbx`.

Further:

- Keep commits focused, with a summary line in the imperative mood
  ("Add GLSW alpha search").
- Push fixes in batches: GitHub keeps one running and one pending run per
  branch, and a newer push replaces the pending one. A full run takes 60-90
  minutes.
- Do not commit generated output (`artifacts/`, `release/`, `outputs/`); it is
  ignored by `.gitignore`.
