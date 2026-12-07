# Completion and release checklist

Work through the items that apply before reporting a change as done.

## Every change

- [ ] Tests added or updated in `tests/`, and CI green (or run by the owner).
- [ ] Code Analyzer: zero errors. In MATLAB:
      `issues = codeIssues("+patworks"); issues.Issues(issues.Issues.Severity=="error",:)`.
      `buildtool check` enforces this over the package, examples, skills,
      tests and build tools.
- [ ] No new `addpath(genpath(...))`, `restoredefaultpath` or global state
      left changed (path, `RandStream`, figures, current folder).

## Public API added, renamed or removed

- [ ] `+patworks/Contents.m` lists it under the right namespace.
- [ ] `functionSignatures.json` has its arguments and name-value options.
- [ ] The relevant `docs/` guide and the README capability table mention it.
- [ ] `CHANGELOG.md` has an entry under the upcoming version.
- [ ] Generated inventories refreshed if they cover it:
      `python3 tools/auditMethods.py` (`docs/METHODS_COVERAGE.*`).

## Demos

- [ ] New public demos are in `examples/+demoSupport/registeredDemos.m` and
      `demos.xml`.
- [ ] Demos run headless (`Visible="off"` option) and load only bundled data.

## Shipped files (`buildUtilities/tbxManifest.m`)

- [ ] Any new non-`.m` resource that must ship (data, figure, doc asset) is
      explicitly allowlisted. Unlisted files are silently left out of the
      `.mltbx`.
- [ ] Developer-only files live in `tests/`, `tools/`, `.github/` or
      `.claude/`, outside the `tbxManifest.m` allowlist.
- [ ] `buildtool package` builds; `tools/smokePackagedToolbox.m` checks the
      installed result.

## Publishing a release

- [ ] The version commit on `main` is green in CI on both platforms.
- [ ] The owner creates tag `vX.Y.Z` and the GitHub release (a cloud session
      cannot push tags or create releases).
- [ ] The tag's CI run builds and smoke-tests the `.mltbx` (job `package`)
      and, once every test job has passed, attaches it to the release (job
      `attach`). If the release did not exist yet, create it and re-run that
      job.

## Third-party material

- [ ] Adapted code keeps its author header and names its source, version and
      licence.
- [ ] A notice exists in `third_party/`, and `LICENSE` lists the component
      if its licence differs from MIT.
- [ ] New datasets have a `studies/catalog.json` entry (source, credit,
      citation, terms, SHA-256) and a section in
      `third_party/PUBLIC_STUDIES_NOTICE.md`.

## Release

- [ ] Version bumped consistently (`CHANGELOG.md`, `docs/INSTALLATION.md`,
      README badge, `version` in `buildUtilities/toolboxSpecification.m`).
- [ ] Full CI including optional profiles (`workflow_dispatch` with
      `parallel_toolbox` and `statistics_toolbox`).
