# Readable, reproducible scripts

The rules behind the template in section 3 of `SKILL.md`, for reviewing or
tidying a script. Whoever opens it in a year must see what was done, on
which data and with which settings, and get the same numbers.

## The rules

1. **Header** (comments): purpose, data (what, how many samples, units), how
   the split was made, outputs, requirements.
2. **Settings at the top.** Every number a reader might change (components,
   folds, seeds, ranges, file names) appears once, in `settings`, with its
   meaning or unit. No unexplained numbers further down.
3. **One `%%` section per step**, titled by what it does: load and split,
   define the model, cross-validate and fit, evaluate, save.
4. **Split before fitting.** The test set is defined when loading and next
   appears in the evaluation, once.
5. **Explicit seeds.** `Seed=settings.Seed` to every function that
   shuffles; random numbers drawn by the script come from its own stream
   (below), not the global one.
6. **Names say what a value is** (`rmsecv`, `calSpectra`, `numComponents`;
   not `r`, `X2`, `tmp`). Errors are named RMSEC, RMSECV or RMSEP for how
   they were computed, printed with units.
7. **Save what is needed to rerun**: `settings`, `results` and the fitted
   `model` in one MAT file; figures as files.
8. **Plain code.** A script, not a function, unless asked. No `clear`,
   `clc` or `close all` (they destroy the caller's work); no `try`/`catch`
   around analysis steps (an error should stop the script); nothing the
   stated purpose does not need.
9. **Comments say why, not what**: `% above 1330 nm water absorbs nearly
   all light`, not `% fit the model`.

## Output folder and seeded random numbers

```matlab
settings.Seed         = 1;
settings.OutputFolder = "results";

if ~isfolder(settings.OutputFolder), mkdir(settings.OutputFolder); end
stream = RandStream("twister", Seed=settings.Seed);
noise  = 0.01 * randn(stream, 5, 3);   % same numbers on every run

provenance = struct("Created", string(datetime("now")), "MATLAB", string(version), ...
    "PATworks", patworks.version);
save(fullfile(settings.OutputFolder, "results.mat"), "settings", "provenance", "noise");
```

## Checklist before handing a script over

- Does every `fit` see calibration samples only, and is everything that
  learns from data inside the cross-validated pipeline?
- Is each error named for how it was computed, with units?
- Same numbers when run twice? Components changeable in ten seconds?
- Any line the stated purpose does not need? Remove it.
