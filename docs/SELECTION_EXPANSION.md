# Calibration design, interval selection and outer validation

This extension follows the 13 November PLS_Toolbox review. It builds on
the native pipeline and PLS component-path evaluator rather than adding
a second model engine. The three APIs below are native companions, not
claims of identical behavior to every vendor option. Production readiness
is recorded separately in the executed validation reports.

## Representative sample selection

```matlab
[calRows,design] = patworks.modelSelection.selectSamples(X,20);
testRows = design.TestIndices;
```

Rows are returned in original input order. `SelectionOrder` additionally
retains the deterministic coverage sequence. The default `Method` is
`"kennard-stone"`: begin with the farthest pair, then add the row whose
nearest selected neighbor is farthest away. Equal distances select the
lowest original row, and pair ties use lexicographic row order. A request
for zero rows returns an empty selection; one selects the point farthest
from the eligible centroid; all selects every eligible row. Duplicate
spectra remain distinct original observations and deterministic ties fill
the requested count.

`Method="duplex"` begins by allocating the farthest pair to calibration,
the farthest remaining pair to test, then alternates nearest-set coverage
additions while respecting the requested calibration and complement
counts. Degenerate one-element sides have an explicit centroid/farthest
rule. This defines the native tie policy rather than reproducing accidental
vendor tie behavior.

`IncludedRows` restricts the eligible observations without renumbering the
returned rows. `Groups` makes a group indivisible: **the requested count
then counts groups**, and geometry is calculated on group centroids. Group
size can therefore make the resulting calibration row count differ from
the requested group count. Partially excluding a group is rejected.
`Scale=true` standardizes eligible selection-unit columns using sample
deviations, with constant columns left at scale one. Scaling is explicit
because it changes spectral distance. Default selection uses raw geometry.

Selection itself never consumes the global random stream. Selection is a
designed split, not a random prospective estimate. Preserve separate,
scientifically appropriate external validation when comparing models.

## Interval PLS with component-path reuse

```matlab
choice = patworks.modelSelection.intervalPLSSearch(Xcal,ycal, ...
    Width=50,Components=1:10,FoldIDs=foldIDs, ...
    PreprocessingFactory=@(~) patworks.preprocessing.SNV());
yhat = choice.BestEstimator.predict(Xtest);
```

`Width` and optional `Step` are positive channel counts. Step defaults to
Width. Windows start at the first channel and include the final partial
window. `MandatoryFeatures` are always included; `ExcludedFeatures` are
always removed. Their intersection is an error. Selection retains original
column coordinates and order. Physical axes can decrease or be nonuniform;
the search width remains a channel count rather than a physical interval.

For each interval/preprocessing candidate and training split, one maximum
feasible PLS fit supplies all leading component predictions. `Work`
reports actual prefix/model fit counts, including the final refit. No
fitted state is shared across folds. Candidate selection uses the existing
stable ranking, scoring, weights and error handling of `plsPathSearch`.

`PreprocessingFactory(settings)` returns an unfitted transformer or `[]`;
`PreprocessingCandidates` defaults to one empty settings structure.
Preprocessing is fitted and applied **before** interval cutting, so filters
can use neighboring channels outside the selected interval. Preprocessing
must preserve the original number, order and meaning of columns. Width is
checked programmatically, and selection/interpolation that changes width
is rejected. Equal width alone cannot prove that a custom transform kept
the spectral coordinates: do not supply PCA scores, reordered variables or
same-width resampling as a wavelength-selection prefix. Preserving those
semantics is part of the caller's preprocessing contract. Row metadata is sliced by the existing evaluator
and selected feature metadata propagates through `IndexSelector`.

The result contains `SelectedIndices`, `SupportMask`, `Intervals`,
`BestIntervalIndex`, native search results, and the fitted original-input
pipeline. `Refit=false` retains the selected specification but leaves
`BestEstimator` empty. Save the fitted pipeline using ordinary MAT
persistence. Its subsequent prediction does not rerun variable selection.

The minimum selection CV error is not an independent post-selection error.
Use the outer driver to evaluate the complete selection workflow.

## Outer validation of a complete search

For a complete repeated hyperparameter/preprocessing example, final-model
refitting, split policy and primary literature, see [nested CV](NESTED_CV.md).

```matlab
outer = patworks.modelSelection.makeSplits(size(X,1),NumFolds=5,Seed=42);
search = @(Xt,yt,inner,ctx) ...
    patworks.modelSelection.intervalPLSSearch(Xt,yt, ...
        Width=50,Components=1:6,Splits=inner, ...
        Metadata=ctx.Metadata,SampleMetadata=ctx.SampleMetadata);
evaluation = patworks.modelSelection.nestedValidate(search,X,y, ...
    OuterSplits=outer,NumInnerFolds=4,Seed=2300);
```

The callback receives exactly `(Xtrain,ytrain,innerSplits,context)` and
must return a search structure whose `BestEstimator` is fitted on those
outer training rows. Outer test predictors/responses are not supplied to
the callback. `context` contains sliced training `SampleMetadata`, optional
training `SampleWeights`, static `Metadata`, training `Groups`, and original
training row identities. Static metadata remains the caller's
responsibility: do not hide validation-dependent learned state in it or
capture outer data in a callback closure.

Default inner partitions are deterministic native folds, respecting
`Groups` when provided. Optional `InnerSplitsFcn(Xtrain,ytrain,context)`
can supply explicit local indices; both outer and inner group separation
are validated. Results retain local and original-row inner splits, each
search result, each fixed outer prediction, and coverage counts.

`MeanScore` is the unweighted mean outer split score. `PooledScore` scores
concatenated outer test appearances, including explicit repeated rows for
repeated splits. `PooledSampleIndices` makes that multiplicity visible.
`OutOfFoldPredictions` is populated only for a complete partition in which
every original row is tested once. There is no implicit averaging of
repeated predictions or filling of uncovered rows.

## Test-first acceptance

Three dedicated class suites precede the implementation:
`SampleSelectionExpansionTest`, `IntervalSelectionExpansionTest` and
`NestedSelectionExpansionTest`. Their analytical masks, independent CV,
held-out predictions, refit/persistence contracts, explicit group integrity,
metadata mapping and outer-test perturbation checks are distinct from
merely confirming that output arrays have a plausible shape. The existing
optional vendor reference cases remain separate comparisons.

Work counters establish reuse, not a speed claim. Any performance claim
requires paired timing at realistic sample/variable counts, with startup,
coverage instrumentation and graphics excluded from algorithm timing.
