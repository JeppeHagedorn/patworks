# Cross-validation designs

Choose the unit of independence before choosing the fold pattern. Replicate scans of one specimen usually belong in one fold. A material type, product class or concentration stratum can be represented in every fold even when each specimen stays intact.

| Goal | Call to `patworks.modelSelection.makeSplits(n,...)` | Test set |
| --- | --- | --- |
| Contiguous blocks | `Method="contiguous",NumFolds=4` | Four consecutive segments, with sizes differing by at most one unit. Training includes the other segments on both sides. |
| Venetian blinds | `Method="venetian",NumFolds=4,BlockSize=1` | Fold 1 tests every fourth unit starting at 1. With width 2 it tests consecutive pairs starting at 1, 9, 17 and so on. |
| Leave one out | `Method="loo"` | One observation per fold, or one whole physical unit when `Groups` is supplied. |
| Random K-fold | `Method="random",NumFolds=4,Seed=42,Repeats=3` | Three reproducible partitions from a local random stream. Fold and repeat numbers are retained. |
| Use an existing fold column | `Method="predefined",FoldIDs=foldName` | Each distinct supplied value defines one test fold in order of first appearance. Strings and categoricals are supported. |
| Validate on future rows | `Method="time",NumFolds=3,InitialTrainSize=10,TestSize=4,Gap=2` | Expanding past-only training, an unused gap, and a future test block. Inputs must already be chronological. |
| Validate on future batches | `Method="group-time",Groups=batch,NumFolds=3,InitialTrainSize=5,TestSize=2,Gap=1` | Start with five batches, set aside the next batch, then test two future batches. Each subsequent training window expands by two batches. |
| Random holdout | `Method="holdout",TestFraction=.2,Repeats=10` | Independent draws, with per-row test counts retained. Labels stratify and groups stay intact. |

`kfold`, `group` and `stratified` remain available. Repeats apply to randomized designs. LOO and predefined plans infer their fold counts. For `group-time`, order the data by acquisition and keep all scans of a batch in one run. Batch names need no chronological encoding. `TrainIndices`, `GapIndices` and `TestIndices` identify original scan rows even when batches have unequal numbers of scans. Use the same identifiers in `crossValidate` or `nestedValidate` for an independent overlap check.

## Combine predefined information with a pattern

```matlab
% 12 physical specimens, two readings each, from three material classes.
specimen = repelem((1:12)',2);
material = repelem(["A";"B";"C"],8);
locked = zeros(24,1);
locked(1) = 3;
s = patworks.modelSelection.makeSplits(24,Method="venetian", ...
    NumFolds=3,Groups=specimen,Labels=material,FoldIDs=locked);
[fig,view] = patworks.plotting.plotCVSplits(s,24,Groups=specimen,Labels=material);
view.SplitSummary
```

- **Groups** are indivisible. In ordered designs their first appearance determines unit order. Contiguous blocks refer to those units, so interleaved replicate rows can look noncontiguous on the sample axis.
- **Labels** are strata. The selected pattern starts again within each class. Each class needs enough distinct units or blind blocks for all folds. A group must belong to a single class. For randomly assigned strata use `Method="random"` or `"stratified"`.
- **FoldIDs** encode a whole predefined plan when `Method="predefined"`. In a mixed K-fold plan, zero means automatic and 1 through K fix named units. Locking one replicate locks the whole group. Locks take precedence over balance and acquisition order. If a lock empties a fold, the last unlocked unit in the most populated eligible fold repairs that gap within the stratum. Contradictory locks raise an error.

When a supplied class should be **held out whole**, use it as a group or as the complete predefined fold column. When all folds should **contain that class**, use it as a label. Ordered designs use the supplied observation order. Do any ordering by acquisition outside the function and retain the corresponding original sample IDs.

The direct `FoldIDs` shortcut in CV, grid and component-path searches also
accepts text or categorical fold names in first-appearance order. Legacy
positive integer fold IDs retain their sorted order on that shortcut.
Explicit LOO plans store a train index vector per test unit, so their
index storage grows quadratically in the number of single-row folds.

## Score and inspect the actual held-out predictions

```matlab
cv = patworks.modelSelection.crossValidate(model,X,y,Splits=s, ...
    Groups=specimen,Scoring="rmse",Aggregation="pooled");
cv.MeanScore
cv.PooledScore
patworks.plotting.plotCVSplits(cv,Labels=material,Groups=specimen);
```

The mean fold score gives each fold one vote. The pooled score evaluates all held-out appearances together, including their weights. With LOO, the mean of single-row RMSEs is mean absolute error for a single response. Pooled RMSE gives the usual RMSECV. For pooled R², singleton fold scores are undefined while the complete held-out predictions can define the coefficient.

The default `Aggregation="mean-fold"` preserves existing scoring and ranking. Direct and imputed CV, grid and random searches, PLS and PLS-DA component paths, and single- and multi-interval PLS searches accept `Aggregation="pooled"`. Choose a named metric or a scoring callback for pooled comparison. Search results rank by `SelectionScore` and retain `MeanScore` and `PooledScore` for comparison.

Each completed CV result retains the actual train/test split, per-fold predictions, original test row indices and repeat counts. `OutOfFoldPredictions` is populated only when every observation was tested exactly once. When coverage repeats or is partial, use `PooledSampleIndices`, `PooledTruth` and `PooledPredictions`. Passing `Groups` alongside an external plan rejects within-fold train/test group leakage before fitting.

## Nested selection

```matlab
inner = struct('Method',"venetian",'NumFolds',2,'Labels',material);
r = patworks.modelSelection.nestedValidate(searchFcn,X,y, ...
    OuterSplits=s,Groups=specimen,InnerDesign=inner,Scoring="rmse");
patworks.plotting.plotCVSplits(r,InnerOf=1);
```

`InnerDesign` accepts the options of `makeSplits`. Supply full-length original `Labels` and `FoldIDs`. PATworks slices them to each outer training set before constructing local folds. Set the seed and physical groups on `nestedValidate`. Outer order does not implicitly set the inner strategy. Ordered inner designs use original sample order even when an explicit outer training vector was permuted. Use an explicit time design for temporal tuning, with window sizes that fit the smallest outer training set. Both levels check any supplied groups for train/test crossings. The existing `InnerSplitsFcn` interface supports custom designs.

Run `demoCrossValidationDesigns` from the examples folder for two plots of the same observations. [Split visualization](CV_PLOTS.md) · [Validation reporting](VALIDATION_REPORTS.md) · [Nested selection](NESTED_CV.md)
