# Inspect cross-validation splits

`patworks.plotting.plotCVSplits` draws one row per split, with original observations along the horizontal axis. Blue indicates training, orange indicates test, and gray indicates unused observations. The lower panel counts **every** test appearance per observation. A complete K-fold partition tests each row once. Repeated holdouts can test some samples several times and leave others untested.

```matlab
splits = patworks.modelSelection.makeSplits(36,Method="time", ...
    NumFolds=4,InitialTrainSize=12,TestSize=4,Gap=2);
[fig,view] = patworks.plotting.plotCVSplits(splits,36);
view.SplitSummary
```

Supply the full sample count for a raw split array. This preserves trailing observations that never appear in training or test. Optional `SampleIDs` label the plot in original row order. `Groups` and `Labels` draw aligned annotation panels. `view.SplitSummary.SharedGroups` counts group identifiers that occur on both sides of a split. For replicate or specimen groups that must stay together, every count should be zero.

```matlab
% batch, materialClass and sampleID have one entry per original row.
[fig,view] = patworks.plotting.plotCVSplits(splits,numel(sampleID), ...
    Groups=batch,Labels=materialClass,SampleIDs=sampleID,Visible="off");
exportgraphics(fig,"cv-splits.png",Resolution=150);
```

Pass a completed `crossValidate` or `nestedValidate` result directly. A saved `Groups` vector supplies the group panel automatically. Repeated designs with stored repeat and fold identifiers label the corresponding plot rows and include both identifiers in the summary. A nested result displays its outer splits by default. `InnerOf=2` displays the inner splits from outer fold 2 on the original sample axis. Outer test rows and other unavailable observations remain gray. Older results that discarded membership require the original split array and row count.

For more than 80 splits, the initial view samples 80 evenly spaced split numbers. `SplitIndices=[1 5 12]` displays those exact splits in the requested order. `view.SplitIndices` identifies the displayed rows. The coverage panel and `view.SplitSummary` describe the complete plan. `view.RoleCodes` uses 0 for unused, 1 for training, 2 for test and 3 (purple) for explicitly excluded gap rows. Whole-batch time designs return these rows in `GapIndices`. `GapCount` counts the embargoed rows and `UnusedCount` counts the remaining gray rows. For a single figure with sample IDs and group boundaries from a `SpectralData`, use `patworks.plot.splits(splits, d, GroupBy="Batch")`; `demoCrossValidationDesigns` uses it on an unequal-replicate example.
