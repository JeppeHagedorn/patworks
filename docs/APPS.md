# Apps

PATworks apps are small windows that each do one job visually and hand back
ordinary PATworks objects, so you return to your script with a result rather
than a session. They are **experimental**: names and layout may change until
they are released.

| App | Job | Returns |
| --- | --- | --- |
| `patworks.app.Preprocessing` | Build a preprocessing recipe on live spectra | the unfitted `Pipeline`, the fitted one and the processed data |

More windows (data curation, CV scheme, variable selection, model) follow the
same rules below.

## The window

<!-- not run -->
```matlab
d = patworks.datasets.load("beer");
app = patworks.app.Preprocessing(d.role("calibration"));
```

Every app window has the same layout: inputs and settings in the sidebar on
the left, plots on the right, and a status bar at the bottom. The status bar
shows the last action (or, in coral, why a change was not applied) and how
long the last update took: compute (fits and transforms) and draw (bringing
the window up to date). At the bottom of the sidebar, **Copy as code** puts
the script that reproduces the result on the clipboard, and the primary
button (**Use recipe**) hands the result back.

## Every action is a method

Every control calls a public method, so a session can be scripted, tested or
replayed without clicking. `Visible="off"` creates the window hidden.

```matlab
d = patworks.datasets.load("beer");
cal = d.role("calibration");
app = patworks.app.Preprocessing(cal, Steps=["SNV" "SavGol"], Visible="off");
setOption(app, 2, "Window", 21);    % what editing Window in the window does
undo(app);                          % Window is 15 again
redo(app);
r = result(app);                    % Recipe, Fitted, Processed
code = generateCode(app);           % the same as Copy as code
close(app)
```

- `result(app)` returns value objects. Pressing the primary button also
  fires the `Committed` event with the same value, for code that waits on
  the window: `addlistener(app, 'Committed', @(~, e) disp(e.Result))`.
- A change is tried first and kept only when it runs. A setting that a step
  rejects (for example `PolyOrder` not below `Window`) is reported in the
  status bar, and the recipe stays as it was. From code, the same change
  raises the step's error.
- `undo` and `redo` (Ctrl+Z, Ctrl+Shift+Z) step through the last 50
  changes. Selecting an item is not a change.
- `app.Timings` has one row per update: `Action`, `ComputeMs`, `DrawMs`,
  `TotalMs`.
- `close(app)` or `delete(app)` closes the window. Closing it with its close
  button asks first when changes were not handed back with the primary
  button.

## The GUI is optional

A window only calls the public API, the same functions a script would. Its
result is identical (`isequal`) to running its generated code on the same
inputs, so anything you do in a window you can also do, or redo, in a script:

```matlab
eval(code);                % defines recipe, fitted and pre from cal
isequal(fitted, r.Fitted)  % true
isequal(pre, r.Processed)  % true
```

The test suite checks this for every window. No function outside the apps
and plots needs a window, and closing a window leaves no timers or listeners
behind.

## Keyboard

Shortcuts work while the focus is not in a text field (keys typed into a
field are the field's own). F1 lists them in the window.

| Key | Action |
| --- | --- |
| Ctrl+Z (Cmd+Z) | Undo |
| Ctrl+Shift+Z or Ctrl+Y | Redo |
| ↑ ↓ | Select the previous or next item (a step in Preprocessing) |
| Delete | Remove the selected item |
| Ctrl+C | Copy as code |
| F1 | Show or hide the shortcuts |
| Esc | Hide the shortcuts |

## Every spectrum stays visible

Speed never hides a spectrum, because an outlier or an odd shape is what you
want to see. Spectra plots draw every spectrum as a line as long as the stack
has at most `LineBudget` values (spectra × points, default 2e5; the beer data,
60 × 576, is always drawn in full). Above the budget, while you edit:

- a density image shows **all** spectra (log count per pixel, so a single
  spectrum on its own is still visible as a faint track);
- the 20 spectra farthest from the median spectrum, and any selected
  spectra, are drawn as lines on top of it;
- 0.3 s after the last edit the full line stack replaces the image.

The header of each plot says which view is shown. Tick **Draw every line
while editing** (`showAllLines(app, true)`) to keep lines on at all times, or
pass a larger `LineBudget`. Plots pan (drag) and zoom (scroll) along the
axis; the vertical range follows the visible part.

`tools/benchmarkPreprocessingApp.m` times start-up, edits and drawing on 500
× 2000 generated spectra in both views. Draw times depend on the graphics
hardware: measure with a visible window on the computer you work on.

## Preprocessing

`patworks.app.Preprocessing(cal)` opens calibration spectra with the raw
spectra above and the preprocessed spectra below; see
[Preprocessing](PREPROCESSING.md#try-recipes-interactively-experimental) for
what it does and `help patworks.app.Preprocessing` for every method.

## See also

- [Preprocessing](PREPROCESSING.md), [Plotting](PLOTTING.md),
  [Visual style](VISUAL_STYLE.md).
