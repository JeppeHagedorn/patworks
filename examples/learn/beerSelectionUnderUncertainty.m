%[text] # Beer: is the selected region real, or an artefact of this calibration set?
%[text] Variable selection returns a crisp answer, a set of channels, from a calibration set of 40 beers. Four questions decide how much of that answer belongs to the beer and how much to the particular 40 samples: would other beers select the same channels, does the importance score that drives the selection stand clear of resampling noise, does the model built on the selection predict better than chance, and does selecting help prediction once the selection itself is validated? This lesson asks all four of one selection procedure and collects the answers in a table.
%[text] The procedure: fit a three-LV PLS model, keep the channels whose VIP (variable importance in projection) exceeds 1, and fit a PLS model on those channels with the number of LVs chosen by cross-validation. `beerIntervalSelection` and `beerSelectionStability` study interval selection; VIP selection picks individual channels, which makes its uncertainty easier to see. Data: visible/NIR spectra of 60 beers (400–2250 nm) with original extract in % Plato, from Nørgaard et al., *Applied Spectroscopy* 54 (2000) 413–419, with the authors' 40/20 calibration/test split.
%[text:tableOfContents]{"heading":"Outline"}
%%
%[text] ## 1. Load the study
d = patworks.datasets.load("beer");
cal = d.role("calibration");
test = d.role("test");
%%
%[text] ## 2. Run the selection on all calibration beers
%[text] `FoldPLSSelector` fits its own support PLS model whenever it is fitted, so inside a pipeline the VIP scores are learned from training rows only. `plsPathSearch` uses it as the preprocessing step: in each of five folds it selects channels on the training beers and then scores 1 to 8 LVs on the selected channels. The shaded bands are the channels the procedure keeps when it is refitted on all 40 beers.
supportModel = @() patworks.regression.PLS(NumComponents=3, Scale=false);
vip = patworks.featureSelection.FoldPLSSelector(Method="vip", Threshold=1, ModelFactory=supportModel);
folds = patworks.modelSelection.makeSplits(cal.NumSamples, NumFolds=5, Seed=7301);
search = patworks.modelSelection.plsPathSearch(@(~) vip, struct('Name', "VIP > 1"), 1:8, ...
    cal, Splits=folds, ModelOptions=struct('Scale', false), NJobs=1);
patworks.plot.regions(search.BestEstimator, cal, Title="Channels with VIP > 1");
selected = search.BestEstimator.Steps{1}.SupportMask;
fprintf("VIP > 1 keeps %d of %d channels; %d LVs, RMSECV %.3f\n", nnz(selected), ...
    cal.NumVariables, search.BestNumComponents, search.BestScore);
%%
%[text] ## 3. Would other beers select the same channels?
%[text] `selectionStability` reruns the selection on 50 random subsets of 30 of the 40 calibration beers and counts how often each channel is kept. Channels at the top of the bars are chosen whatever the subset; channels near the bottom were chosen by luck of the draw. The coral line marks 80 %, the conventional threshold for a stable channel. Frequencies describe the procedure; they are not p-values.
selectOnSubset = @(X, y, ~) getSupport(fit(vip, X, y));
stability = patworks.modelSelection.selectionStability(selectOnSubset, cal, ...
    NumResamples=50, SampleFraction=0.75, Threshold=0.8, Seed=7302, ...
    NJobs=1);
patworks.plot.stability(stability, cal);
fprintf("Stable in >= 80 %% of subsets: %d channels; mean pairwise Jaccard %.2f; chance-adjusted stability %.2f\n", ...
    numel(stability.StableIndices), stability.MeanPairwiseJaccard, stability.ChanceAdjustedStability);
%[text] Jaccard agreement is the overlap of two selections divided by their union; the chance-adjusted index (Nogueira et al., 2018) is 0 for selections no more consistent than random subsets of the same size and 1 for identical ones.
%%
%[text] ## 4. Is VIP > 1 above the noise?
%[text] The selection compares a point estimate with 1. The bootstrap refits the support model on 200 resamples of the 40 beers and puts bands around every VIP value: pointwise (dark) and simultaneous (light, covering all channels at once). A channel whose whole simultaneous band lies above the coral line exceeds 1 beyond resampling noise; a channel whose estimate sits above 1 but whose band crosses it could have gone either way.
boot = patworks.modelSelection.bootstrapPLS(supportModel(), cal, NumBootstraps=200, ...
    Quantities="vip", Seed=7303, NJobs=1);
patworks.plot.bootstrap(boot, cal, Quantity="vip");
firm = boot.VIP.SimultaneousLower(:, 1) > 1;
fprintf("VIP > 1 on all beers: %d channels; simultaneous lower bound above 1: %d channels\n", ...
    nnz(boot.VIP.Original(:, 1) > 1), nnz(firm));
%%
%[text] ## 5. Does the selected model beat chance?
%[text] With 926 channels and 40 beers, a selection procedure can find channels that fit noise. The permutation test shuffles the extract values among the calibration beers and reruns the *whole* procedure, selection included, in five-fold cross-validation, 99 times. The histogram is the RMSECV the procedure reaches when spectra and extract are unrelated; the dark line is the real RMSECV. Lower is better, so the real value should lie far to the left of the null distribution.
procedure = patworks.Pipeline({vip, ...
    patworks.regression.PLS(NumComponents=search.BestNumComponents, Scale=false)});
rmsecv = @(X, y) getfield(patworks.modelSelection.crossValidate(procedure, X, y, ...
    Splits=folds, Scoring="rmse", Aggregation="pooled", NJobs=1), 'Score');
nullTest = patworks.modelSelection.permutationTest(rmsecv, cal, ...
    NumPermutations=99, Direction="minimize", Seed=7304, NJobs=1);
patworks.plot.permutation(nullTest, StatisticLabel="RMSECV of the VIP procedure (% Plato)");
%[text] The LV count is held at the value chosen on the real extract values. Passing the test shows that the selected channels carry extract information; it does not show that they are the *right* channels.
%%
%[text] ## 6. Does selecting help, once the selection is validated?
%[text] Section 2 already kept the selection inside the folds, but its RMSECV is the best of eight LV counts scored on the same folds, so it is optimistic. Nested cross-validation repeats the whole procedure (VIP selection and the LV choice, with four inner folds) inside each of five outer folds and scores it on the outer beers. Running the same nested design for a full-spectrum PLS answers whether selection pays for itself.
searchVIP = @(X, y, inner, ~) patworks.modelSelection.plsPathSearch(@(~) vip, ...
    struct('Name', "VIP > 1"), 1:8, X, y, Splits=inner, ModelOptions=struct('Scale', false), NJobs=1);
searchAll = @(X, y, inner, ~) patworks.modelSelection.plsPathSearch(@(~) [], ...
    struct('Name', "All channels"), 1:8, X, y, Splits=inner, ModelOptions=struct('Scale', false), NJobs=1);
nestedVIP = patworks.modelSelection.nestedValidate(searchVIP, cal, Splits=folds, ...
    NumInnerFolds=4, Aggregation="pooled", Seed=7305, NJobs=1);
nestedAll = patworks.modelSelection.nestedValidate(searchAll, cal, Splits=folds, ...
    NumInnerFolds=4, Aggregation="pooled", Seed=7305, NJobs=1);
outerSelected = cellfun(@(s) nnz(s.BestEstimator.Steps{1}.SupportMask), nestedVIP.Searches);
table((1:numel(folds)).', outerSelected, nestedVIP.FoldScores, nestedAll.FoldScores, ...
    'VariableNames', ["OuterFold", "ChannelsKept", "RMSE_VIP", "RMSE_AllChannels"])
%[text] The number of channels kept varies between outer folds: another view of the instability seen in section 3. Compare the two RMSE columns fold by fold; with eight beers per outer fold, a difference that changes sign between folds is not a difference.
%%
%[text] ## 7. Conclusions, and one look at the test set
%[text] Finally the 20 test beers are predicted once by the VIP model and by a full-spectrum model, each refitted on all 40 calibration beers. The table gathers the evidence; every number in it was computed above.
fullSpectrum = searchAll(cal.X, cal.Y, folds, []);
rmsepVIP = patworks.metrics.rmse(test.Y, predict(search.BestEstimator, test.X));
rmsepAll = patworks.metrics.rmse(test.Y, predict(fullSpectrum.BestEstimator, test.X));
question = ["Do other calibration sets select the same channels?"; ...
    "Does VIP exceed 1 beyond resampling noise?"; ...
    "Does the selected model beat chance?"; ...
    "Does selection help, validated as a procedure?"; ...
    "Test set (20 beers)"];
evidence = [compose("%d of %d selected channels are chosen in >= 80 %% of subsets", ...
        numel(intersect(stability.StableIndices, find(selected))), nnz(selected)); ...
    compose("%d of %d selected channels have a simultaneous lower bound above 1", ...
        nnz(firm(:).' & selected), nnz(selected)); ...
    compose("permutation p = %.2f (%d permutations)", nullTest.PValue, nullTest.NumPermutations); ...
    compose("nested RMSE %.3f with VIP selection, %.3f with all channels", ...
        nestedVIP.Score, nestedAll.Score); ...
    compose("RMSEP %.3f with VIP selection, %.3f with all channels", rmsepVIP, rmsepAll)];
table(question, evidence, 'VariableNames', ["Question", "Evidence"])
%[text] A selection deserves to be read as chemistry only if it passes the first two rows; a model deserves to be used only if it passes the last three. The two kinds of evidence are independent: a model can predict well from an unstable selection when many correlated channels carry the same information.

learnResult = struct('Name', "beerSelectionUnderUncertainty", 'Status', "passed", ...
    'Metrics', struct('CalibrationRows', cal.NumSamples, 'TestRows', test.NumSamples, ...
        'Variables', cal.NumVariables, 'SelectedVariables', nnz(selected), ...
        'NumComponents', search.BestNumComponents, 'SelectionRMSECV', search.BestScore, ...
        'StableVariables', numel(stability.StableIndices), ...
        'MeanPairwiseJaccard', stability.MeanPairwiseJaccard, ...
        'FirmVIPVariables', nnz(firm), 'PermutationPValue', nullTest.PValue, ...
        'NestedRMSEVIP', nestedVIP.Score, 'NestedRMSEAll', nestedAll.Score, ...
        'RMSEPVIP', rmsepVIP, 'RMSEPAll', rmsepAll));
%%
%[text] ## Recap
%[text] - A variable selection needs separate evidence for four questions: is it stable across calibration subsets, does the importance score clear resampling noise, does the model beat chance, and does selection help once validated as a procedure?
%[text] - A VIP value above 1 is a point estimate; only channels whose simultaneous bootstrap band lies entirely above 1 exceed the threshold beyond resampling noise.
%[text] - A permutation test must rerun the whole procedure, selection included, on shuffled responses; passing it shows that the selected channels carry information, not that they are the right channels.
%[text] - Reading a selection as chemistry and using a model are separate claims: a model can predict well from an unstable selection when many correlated channels carry the same information.
%%
%[text] ## Try this
%[text] - Raise the VIP threshold to 1.5 in `vip`. Does the selection become more stable, and does the nested RMSE suffer?
%[text] - Build a model from the stable channels only (`stability.StableIndices`). Where would that rule have to run for its error to be validated honestly?
%[text] - Replace VIP with `patworks.featureSelection.FoldPLSSelector(Method="sr", TopK=100, ModelFactory=supportModel)` (selectivity ratio) and repeat sections 3 and 6.

%[appendix]{"version":"1.0"}
%---
%[metadata:view]
%   data: {"layout":"inline"}
%---
