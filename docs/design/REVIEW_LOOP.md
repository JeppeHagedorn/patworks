# GUI review loop

How a reviewer (a person or an agent without a screen) judges the PATworks
app windows. The process around it is `GUI_SPEC.md` §7.

## 1. Find the run

Every push runs the `app-gallery` job of `.github/workflows/matlab.yml`
alongside the tests. For the commit under review:

```bash
SHA=<commit sha>
gh api "repos/JeppeHagedorn/patworks/actions/runs?head_sha=$SHA" \
  --jq '.workflow_runs[] | [.id, .name, .status, .conclusion] | @tsv'
RUN=<id of the "PATworks MATLAB" run>
gh api "repos/JeppeHagedorn/patworks/actions/runs/$RUN/jobs" \
  --jq '.jobs[] | select(.name | contains("ubuntu-24.04 / app gallery")) | [.id, .status, .conclusion] | @tsv'
```

The gallery job runs well within its 30-minute limit; wait for `completed`. If it
failed, read its log (`gh api repos/JeppeHagedorn/patworks/actions/jobs/<job id>/logs`):
the artifact is uploaded anyway, with the failed states marked.

## 2. Download and unpack into a scratch folder

```bash
DIR=$(mktemp -d)/app-gallery
URL=$(gh api "repos/JeppeHagedorn/patworks/actions/runs/$RUN/artifacts" \
  --jq '.artifacts[] | select(.name=="app-gallery") | .archive_download_url')
gh api "$URL" > "$DIR.zip"
mkdir -p "$DIR" && unzip -q "$DIR.zip" -d "$DIR"
ls "$DIR"
```

(`gh run download "$RUN" -n app-gallery -D "$DIR"` does the same.) Keep it
out of the repository: `artifacts/` is git-ignored, but a scratch folder
avoids mixing runs.

A push with `[gallery]` in its head commit message also has the windows as
Windows draws them: `gh run download "$RUN" -p 'app-gallery-windows-*' -D "$DIR-windows"`
([CI.md](../CI.md#the-same-windows-on-windows)). Look at both before a new
window or page is approved.

## 3. Read it

1. `manifest.json`: environment (MATLAB, OS, `rendererinfo`, screen size,
   commit), then per state its `Description` (what to look at), `Status`,
   `Message` and `Notes` (for example a window the runner clamped), and the
   list of captured files.
2. The PNGs, per state: `<state>_1280x800.png` (normal window),
   `<state>_1024x768.png` (small-screen check: nothing clipped, plots not
   below 480×300), `<state>_1280x800_plots.png` (plot area alone, for line
   weight, colour and legends) and, for the classic inspectors,
   `<state>_<NN>-<figure>_<W>x<H>.png` (consistency across the GUI layer).
3. `timings.csv` and `window-timings.csv`: build, start-up, first frame and
   per-change compute/draw times. **Relative only**: hidden windows and
   software rendering understate drawing by about 2×. Use them to compare
   runs (a regression shows as a jump between commits), not against the
   budget.
4. `index.html` shows all of it on one page for a human reviewer.

## 4. Judge against

- `docs/VISUAL_STYLE.md` and `.claude/rules/plotting.md`: palette,
  typography, cohort colours and markers, legends, limits.
- `GUI_SPEC.md` §3 (interaction contract of each window) and §5 (layout,
  chrome, spacing, speed budget).

Report findings per state and file name, so the builder can reproduce them
with `renderAppGallery(States="<state>")`.

## 5. Speed is judged on the owner's machine

CI cannot judge feel or real-GPU speed. The owner's run of
`benchmarkPreprocessingApp` (visible window, real display) is the speed
judge against the budget in §5, together with a short hands-on checklist at
the end of each phase.

The same run covers what a hidden window in CI cannot show. Hidden windows
lay out asynchronously, and setting `Figure.Position` on one does not reflow
its grid in CI, so the tests and the gallery open each window at its size
rather than resizing it. Owner checks on a real display:

- **Resize keeps the layout.** Drag the window from about 1024 x 768 to
  1280 x 800 and back: the plots keep their x axes aligned, fill the plot
  pane (no wide empty gutters) and the colour bar stays beside both.

## Adding a state

Add one `appGallery.entry(...)` line to the window's own file in
`tools/+appGallery/` (`modelStates.m`, `dataStates.m`, ...; a new window
gets its own `<window>States.m`, listed in `tools/appGalleryStates.m`): a name (lower case,
hyphens; it becomes the file name), a one-sentence description of what to
look at, the kind (`"app"` for one window captured at each size, `"figures"`
for every figure a classic inspector opens), a data loader and a `Build`
function of the data and a window position that opens the window with
`Visible="off"` at that position (pass it as `Position=`, so the window is
built at the capture size rather than resized) and drives it to the state
through its public methods. Each window's class name is written once,
in a local opener such as `openPreprocessing`.
