# Readable, reproducible scripts

The script template is in section 3 of `SKILL.md`. This module gives the
rules behind it, for reviewing or tidying a script. A script is written for
the person who opens it in a year: they must see what was done, on which
data and with which settings, and get the same numbers when they run it.

## The rules

1. **Header.** Purpose, data (what, how many samples, units), how the split
   was made, outputs, requirements. Comment lines only.
2. **Settings at the top.** Every number a reader might change (components,
   folds, seeds, ranges, file names) appears once, in `settings`, with a
   comment giving its meaning or unit. No unexplained numbers further down.
3. **One section per step**, each starting with `%%` and a title that says
   what the step does: load and split, define the model, cross-validate and
   fit, evaluate, save.
4. **Split before fitting.** The test set is defined in the loading section
   and next appears in the evaluation section, once.
5. **Explicit seeds.** Pass `Seed=settings.Seed` to every function that
   shuffles. If the script itself draws random numbers, use its own stream
   (below), not the global one.
6. **Names say what a value is.** `rmsecv`, `calSpectra`, `numComponents`;
   not `r`, `X2`, `tmp`. Errors are named RMSEC, RMSECV or RMSEP for how
   they were computed and printed with units.
7. **Save what is needed to rerun.** `settings`, `results` and the fitted
   `model` in one MAT file; figures as files, not only on screen.
8. **Plain code.** A script, not a function, unless asked. No `clear`,
   `clc` or `close all` (they destroy the caller's work). No `try`/`catch`
   around analysis steps: an error should stop the script. Nothing the
   stated purpose does not need.
9. **Comments say why, not what.** `% above 1330 nm water absorbs nearly
   all light` is useful; `% fit the model` is not.

## Outputs in their own folder, random numbers from a seeded stream

```matlab
settings.Seed         = 1;
settings.OutputFolder = "results";

if ~isfolder(settings.OutputFolder), mkdir(settings.OutputFolder); end
stream = RandStream("twister", Seed=settings.Seed);
noise  = 0.01 * randn(stream, 5, 3);               % same numbers on every run

provenance = struct("Created", string(datetime("now")), "MATLAB", string(version), ...
    "PATworks", patworks.version);
save(fullfile(settings.OutputFolder, "results.mat"), "settings", "provenance", "noise");
```

## Checklist before handing a script over

- Does every `fit` see calibration samples only?
- Is everything that learns from data inside the cross-validated pipeline?
- Is each error named for how it was computed, with units?
- Does the script give the same numbers when run twice?
- Could a colleague find and change the number of components in ten seconds?
- Is there a line the stated purpose does not need? Remove it.
