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

- [ ] Version bumped in every place; `VersionSourcesTest` and
      `python3 -m pytest tests/python/test_version_sources.py` fail otherwise
      (list: `tests/fixtures/version_sources.json`), and a tag whose package
      has another version is refused by the `attach` job:
      - `buildUtilities/toolboxSpecification.m`: `version` and `releaseStatus`
      - `+patworks/Contents.m`: version and date
      - `CITATION.cff`: `version` and `date-released` (`cff-version` stays)
      - `README.md`: the badge (image address and `alt` text) and the
        citation sentence
      - first sentence of `docs/INSTALLATION.md` and `tools/README.md`
      - `examples/README.md`: "PATworks X.Y.Z lists its demos"
      - `CHANGELOG.md`: the heading of the release with its date
- [ ] `CLAUDE.md` ("Version X.Y.Z."): no test reads it, and the owner edits or
      approves that file.
- [ ] Full CI including the optional profiles and the seed sweep: `[toolboxes]`
      and `[seed-sweep]` in the head message of a commit that will not itself
      land on `main` (`docs/CI.md`, Commit-message flags), or `workflow_dispatch` with `parallel_toolbox` and
      `statistics_toolbox`.
