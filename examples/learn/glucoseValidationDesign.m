%[text] # Glucose: how much does the cross-validation design change the error you report?
%[text] Cross-validation answers the question "how well does the model predict samples it has not seen?", but which samples count as unseen is decided by the design of the folds. Spectra from one bioreactor batch share the same broth and optics and look alike. A design that puts some spectra of a batch in training and others in test asks an easier question than the one that matters in production, where every new batch is entirely unseen.
%[text] This lesson evaluates one PLS pipeline with five designs on the same calibration batches, lets each design choose its own number of latent variables, and then checks every design against the real test: batches the model has never seen. One of the designs groups the spectra, but by the wrong label. `glucoseMonitoring` builds and deploys the model; here the subject is the validation itself. (Data: 728 spectra of 37 batches with off-line glucose references, contributed by the PATworks author.)
%[text:tableOfContents]{"heading":"Outline"}
%%
%[text] ## 1. Calibration batches and new batches
%[text] Two columns could serve as the group. `Batch` names the bioreactor batch. `Set` (1–5) is the group in which the batches were stored, and it looks like a sensible group too. The fingerprint region 400–1800 cm⁻¹ holds the glucose bands. The batches of sets 1–3 calibrate; those of sets 4 and 5 are new batches, whose errors are looked at only for comparison.
d = patworks.datasets.load("glucose");
d = d.window(400, 1800);
cal = d.where("Set", [1 2 3]);
newBatches = d.where("Set", [4 5]);
fprintf("Calibration: %d spectra of %d batches; new: %d spectra of %d batches; %d channels\n", ...
    cal.NumSamples, numel(unique(cal.Samples.Batch)), newBatches.NumSamples, ...
    numel(unique(newBatches.Samples.Batch)), cal.NumVariables);
%[text] Before you trust a group label, count how many batches the groups share. The table counts the calibration batches that each pair of sets has in common (on the diagonal: the batches in the set). Every batch of set 2 is also in set 1; set 3 shares none.
[batchNames, ~, batchCode] = unique(cal.Samples.Batch);
inSet = accumarray([batchCode, cal.Samples.Set], 1, [numel(batchNames), 3]) > 0;
sharedBySets = array2table(double(inSet).' * double(inSet), ...
    'VariableNames', "Set " + (1:3), 'RowNames', "Set " + (1:3))
%%
%[text] ## 2. Five designs, one picture
%[text] - **Random folds** assign spectra to five folds at random.
%[text] - **Venetian blinds** deal the spectra out in turn (1, 2, 3, 4, 5, 1, 2, ...), so neighbouring spectra always land in different folds.
%[text] - **Contiguous blocks** cut the spectra, in file order, into five consecutive blocks.
%[text] - **Leave one set out** tests each set on a model trained on the other two.
%[text] - **Whole batches** deals complete batches out to five folds. It asks the same question as leaving out one batch at a time, with fewer fits.
n = cal.NumSamples;
shuffled = patworks.modelSelection.makeSplits(n, Method="random", NumFolds=5, Seed=61);
blinds = patworks.modelSelection.makeSplits(n, Method="venetian", NumFolds=5);
blocks = patworks.modelSelection.makeSplits(n, Method="contiguous", NumFolds=5);
bySet = patworks.modelSelection.makeSplits(n, Method="loo", Groups=cal.Samples.Set);
byBatch = patworks.modelSelection.makeSplits(n, Method="group", Groups=cal.Samples.Batch, NumFolds=5, Seed=61);
designs = struct('Random', shuffled, 'Venetian', blinds, 'Contiguous', blocks, 'BySet', bySet, 'ByBatch', byBatch);
designNames = ["Random folds"; "Venetian blinds"; "Contiguous blocks"; "Leave one set out"; "Whole batches"];
schemesPlot = patworks.plot.cvSchemes(cal, designs, GroupBy="Batch", Names=designNames);
%[text] Each row is a design, and the colour is the fold that tests a spectrum (spectra grouped by batch, batches separated by lines). There are more spectra than fit side by side, so every fold has its own lane and each column stands for a few neighbouring spectra: a batch with colour in one lane only is tested as a whole, a batch with colour in several lanes is split. The row labels count the batches that appear in both training and test of some fold: any count above zero means the model is tested on a batch it has already seen. Leaving out a set keeps every set whole, and still splits the batches that sets 1 and 2 share. Only the last design splits none.
sharedBatches = schemesPlot.Info.SharedGroups(:);
%%
%[text] ## 3. Choose the preprocessing with whole batches held out
%[text] Before comparing designs, fix the pipeline. Three Savitzky-Golay recipes (smoothing only, first and second derivative), each followed by SNV, are compared with whole batches held out for 1 to 12 latent variables. One curve per recipe: the lowest curve wins, and the ringed point is its chosen number of LVs. All preprocessing is refitted inside every training fold.
recipes = struct('Name', {"SG15 smooth + SNV", "SG15 d1 + SNV", "SG25 d2 + SNV"}, ...
    'Window', {15, 15, 25}, 'Derivative', {0, 1, 2});
prepFactory = @(r) patworks.Pipeline({ ...
    patworks.preprocessing.SavGol(Window=r.Window, PolyOrder=2, Derivative=r.Derivative), ...
    patworks.preprocessing.SNV()});
recipeSearch = patworks.modelSelection.plsPathSearch(prepFactory, recipes, 1:12, cal.X, cal.Y, ...
    Splits=byBatch, Aggregation="pooled", ModelOptions=struct('Scale', false), NJobs=1);
patworks.plot.candidates(recipeSearch, cal, Labels=[recipes.Name], Title="Preprocessing, whole batches held out");
recipe = recipes(recipeSearch.BestPreprocessingIndex);
fprintf("Chosen recipe: %s\n", recipe.Name);
%%
%[text] ## 4. Let every design choose its model
%[text] With the recipe fixed, each design runs its own search over 1 to 12 LVs, exactly as an analyst trusting that design would. The table lists, per design, how many batches it splits, how many LVs it chooses, and the pooled RMSECV it would report. The last two columns look ahead: the RMSEP of that design's model, refitted on all calibration batches, on the new batches, and the RMSECV as a fraction of it. A fraction well below 1 is a promise the model does not keep.
names = fieldnames(designs);
searches = cell(numel(names), 1);
lvs = zeros(numel(names), 1);
rmsecv = zeros(numel(names), 1);
rmsep = zeros(numel(names), 1);
for k = 1:numel(names)
    searches{k} = patworks.modelSelection.plsPathSearch(prepFactory, recipe, 1:12, cal.X, cal.Y, ...
        Splits=designs.(names{k}), Aggregation="pooled", ModelOptions=struct('Scale', false), NJobs=1);
    lvs(k) = searches{k}.BestNumComponents;
    rmsecv(k) = searches{k}.BestScore;
    rmsep(k) = patworks.metrics.rmse(newBatches.Y, predict(searches{k}.BestEstimator, newBatches.X));
end
comparison = table(designNames, sharedBatches, lvs, rmsecv, rmsep, rmsecv ./ rmsep, ...
    'VariableNames', ["Design", "BatchesSplit", "LVs", "RMSECV", "RMSEP_NewBatches", "Ratio"])
%[text] Read the table row by row. Compare how much the RMSECV column varies with how much the RMSEP column does: when the designs choose similar models, what they change is mainly the error you report. A design that splits batches tends to report a small RMSECV, because its test spectra have neighbours from their own batch in training. Holding out whole batches asks the question the new batches ask.
%[text] Read the LVs column with the search range in mind. A value of 12 is the largest number on offer (`AtUpperComponentLimit` of that search is true), so the design might have asked for more. Part of the agreement between the designs is this limit. In your own work, extend the range when the choice lands on it.
%%
%[text] ## 5. What grouping by set hides
%[text] Leave one set out looks strict: it holds out large groups, and no set is on both sides. Split its error by the set that was tested, and compare it with the error of the same spectra when their whole batch was held out.
setSearch = searches{strcmp(names, 'BySet')};
honest = searches{strcmp(names, 'ByBatch')};
setError = zeros(3, 2);
for k = 1:3
    rows = cal.Samples.Set == k;
    setError(k, 1) = patworks.metrics.rmse(cal.Y(rows), setSearch.BestCV.OutOfFoldPredictions(rows));
    setError(k, 2) = patworks.metrics.rmse(cal.Y(rows), honest.BestCV.OutOfFoldPredictions(rows));
end
table((1:3).', setError(:, 1), setError(:, 2), 'VariableNames', ["Set", "SetHeldOut", "BatchesHeldOut"])
%[text] When set 1 or set 2 is held out, the other one keeps spectra of the same batches in training (all batches of set 2, and all but one small batch of set 1). The error of these two sets is then the error of filling gaps in known batches. Set 3 shares no batch with the others, so for it both columns are honest; they still differ, because leaving out the whole set also leaves out every batch of its kind. One pooled RMSECV mixes these two questions, and nothing in it tells you so. The label decides what is tested, so check it against the material, as in section 1.
%%
%[text] ## 6. What the leak looks like
%[text] Out-of-fold predictions show the difference directly. Each spectrum is predicted by the model of the fold that held it out, so the scatter is the cross-validation itself; the card reports it as RMSECV. Compare whole batches held out with venetian blinds (every test spectrum has its neighbours in training).
leaky = searches{strcmp(names, 'Venetian')};
patworks.plot.predicted(honest.BestCV.OutOfFoldPredictions, cal, Names="cross-validation", ...
    Title="Whole batches held out: out-of-fold predictions");
patworks.plot.predicted(leaky.BestCV.OutOfFoldPredictions, cal, Names="cross-validation", ...
    Title="Venetian blinds: out-of-fold predictions");
%[text] A tight venetian scatter is not evidence of a good model: it says the model can interpolate within a batch it has seen. Offsets of whole batches in the first scatter are the kind of error a new batch will also have.
%%
%[text] ## 7. The real test: new batches
%[text] The model chosen with whole batches held out, refitted on all calibration batches, now predicts the new ones. None of them took part in any choice. Compare its RMSEP with its RMSECV, and with the RMSECV of the other designs in the comparison table.
model = honest.BestEstimator;
newPrediction = predict(model, newBatches.X);
patworks.plot.predicted(newPrediction, newBatches, Names="test", Title="New batches (sets 4 and 5)");
fprintf("Whole batches held out: RMSECV %.3g with %d LVs; RMSEP on new batches %.3g\n", ...
    honest.BestScore, honest.BestNumComponents, patworks.metrics.rmse(newBatches.Y, newPrediction));
%[text] The new batches are few, and another seed of the folds moves the RMSECV, so read both numbers as rough. Cross-validation also speaks only for batches like those in the calibration set: if new batches differ in a way that no calibration batch does, no fold design can warn you. What generalises is the principle: report the error of a design that mimics how the model will be used, and check that its groups are independent.

learnResult = struct('Name', "glucoseValidationDesign", 'Status', "passed", ...
    'Metrics', struct('CalibrationSpectra', cal.NumSamples, 'NewBatchSpectra', newBatches.NumSamples, ...
        'Variables', cal.NumVariables, 'Recipe', string(recipe.Name), ...
        'Designs', designNames.', 'SharedBatches', sharedBatches.', 'NumComponents', lvs.', ...
        'RMSECV', rmsecv.', 'RMSEPNewBatches', rmsep.', 'SetErrors', setError, ...
        'RMSEPChosenModel', patworks.metrics.rmse(newBatches.Y, newPrediction)));
%%
%[text] ## Recap
%[text] - The fold design decides which samples count as unseen; random folds, venetian blinds and contiguous blocks can all test a model on batches it has already seen.
%[text] - Grouping helps only when the label names the independent unit. Leaving out one set looks strict here, and still tests on known batches, because two sets share them.
%[text] - A tight out-of-fold scatter under a leaky design shows only that the model can interpolate within batches it has seen.
%[text] - Report the error of the design that mimics how the model will be used, check that its groups share no material, and check it against batches that took part in no choice.
%%
%[text] ## Try this
%[text] - Repeat section 4 with other seeds for the whole-batch folds, or leave out one batch at a time (`Method="loo", Groups=cal.Samples.Batch`). How much does the RMSECV move compared with the gap between the designs?
%[text] - Give venetian blinds a block size: `Method="venetian", BlockSize=20` keeps 20 neighbouring spectra together. Does any block size up to 140 bring the RMSECV near the value for whole batches, and how many batches does it still split? (Sets 1 and 2 store the same batches far apart in the file.)
%[text] - Keep every third spectrum only (`cal = cal.rows(1:3:cal.NumSamples)` after section 1). Does the gap between the designs widen or narrow when the spectra of a batch lie further apart in time?
%[text] - Rotate the roles: calibrate on the batches of sets 3–5 and treat those of sets 1 and 2 as new. Is the RMSECV of any design still near the RMSEP? What does that say about how well these calibration batches represent the others?

%[appendix]{"version":"1.0"}
%---
%[metadata:view]
%   data: {"layout":"inline"}
%---
