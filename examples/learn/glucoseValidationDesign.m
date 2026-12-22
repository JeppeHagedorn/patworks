%[text] # Glucose: how much does the cross-validation design change the error you report?
%[text] Cross-validation answers the question "how well does the model predict samples it has not seen?", but which samples count as unseen is decided by the design of the folds. Spectra from one bioreactor run share the same broth and optics and look alike. A design that puts some spectra of a run in training and others in test asks an easier question than the one that matters in production, where every new run is entirely unseen.
%[text] This lesson evaluates one PLS pipeline with four common designs on the same calibration runs, lets each design choose its own number of latent variables, and then checks every design against the real test: runs the model has never seen. `glucoseMonitoring` builds and deploys the model; here the subject is the validation itself. (Data: 786 spectra in five batches, called runs here, with off-line glucose references, contributed by the PATworks author.)
%[text:tableOfContents]{"heading":"Outline"}
%%
%[text] ## 1. Calibration runs and new runs
%[text] To keep the lesson fast, every third spectrum is kept. The fingerprint region 400–1800 cm⁻¹ holds the glucose bands. Runs 1–3 calibrate; runs 4 and 5 are new runs, used only in section 6.
%[text] **Runs 1 and 2 are not independent.** Each `SampleID` starts with a code, and all 22 codes of run 1 also occur in run 2; some spectra are even stored in both. So leave-one-run-out leaks between these two runs, and its error is too low. Runs 4 and 5 share nothing with runs 1–3. Keep this in mind when you read the results; the first exercise removes the overlap.
d = patworks.datasets.load("glucose");
d = d.rows(1:3:d.NumSamples);
d = d.window(400, 1800);
cal = d.where("Batch", [1 2 3]);
newRuns = d.where("Batch", [4 5]);
fprintf("Calibration: %d spectra from runs 1-3; new runs: %d spectra; %d channels\n", ...
    cal.NumSamples, newRuns.NumSamples, cal.NumVariables);
%%
%[text] ## 2. Four designs, one picture
%[text] - **Random folds** assign spectra to three folds at random.
%[text] - **Venetian blinds** deal the spectra out in turn (1, 2, 3, 1, 2, 3, ...), so neighbouring spectra always land in different folds.
%[text] - **Contiguous blocks** cut the spectra, in file order, into three consecutive blocks.
%[text] - **Leave one run out** tests each run on a model trained on the other two.
n = cal.NumSamples;
shuffled = patworks.modelSelection.makeSplits(n, Method="random", NumFolds=3, Seed=61);
blinds = patworks.modelSelection.makeSplits(n, Method="venetian", NumFolds=3);
blocks = patworks.modelSelection.makeSplits(n, Method="contiguous", NumFolds=3);
byRun = patworks.modelSelection.makeSplits(n, Method="loo", Groups=cal.Samples.Batch);
designs = struct('Random', shuffled, 'Venetian', blinds, 'Contiguous', blocks, 'ByRun', byRun);
designNames = ["Random folds"; "Venetian blinds"; "Contiguous blocks"; "Leave one run out"];
schemesPlot = patworks.plot.cvSchemes(cal, designs, GroupBy="Batch", Names=designNames);
%[text] Each row is a design, each column a spectrum (grouped by run, runs separated by white lines), and the colour is the fold that tests it. The row labels count the runs that appear in both training and test of some fold: any count above zero means the model is tested on a run it has already seen. Contiguous blocks only approximate runs: unless block and run boundaries coincide, a block straddles two runs.
sharedRuns = schemesPlot.Info.SharedGroups(:);
%%
%[text] ## 3. Choose the preprocessing with the run-wise design
%[text] Before comparing designs, fix the pipeline. Three Savitzky-Golay recipes (smoothing only, first and second derivative), each followed by SNV, are compared with leave-one-run-out for 1 to 12 latent variables. One curve per recipe: the lowest curve wins, and the ringed point is its chosen number of LVs. All preprocessing is refitted inside every training fold.
recipes = struct('Name', {"SG15 smooth + SNV", "SG15 d1 + SNV", "SG25 d2 + SNV"}, ...
    'Window', {15, 15, 25}, 'Derivative', {0, 1, 2});
prepFactory = @(r) patworks.Pipeline({ ...
    patworks.preprocessing.SavGol(Window=r.Window, PolyOrder=2, Derivative=r.Derivative), ...
    patworks.preprocessing.SNV()});
runSearch = patworks.modelSelection.plsPathSearch(prepFactory, recipes, 1:12, cal.X, cal.Y, ...
    Splits=byRun, Aggregation="pooled", ModelOptions=struct('Scale', false), NJobs=1);
patworks.plot.candidates(runSearch, cal, Labels=[recipes.Name], Title="Preprocessing, leave one run out");
recipe = recipes(runSearch.BestPreprocessingIndex);
fprintf("Chosen recipe: %s\n", recipe.Name);
%%
%[text] ## 4. Let every design choose its model
%[text] With the recipe fixed, each design runs its own search over 1 to 12 LVs, exactly as an analyst trusting that design would. The table lists, per design, how many runs it splits, how many LVs it chooses, and the pooled RMSECV it would report. The last column already looks ahead: the RMSEP of that design's model, refitted on runs 1–3, on the two new runs.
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
    rmsep(k) = patworks.metrics.rmse(newRuns.Y, predict(searches{k}.BestEstimator, newRuns.X));
end
comparison = table(designNames, sharedRuns, lvs, rmsecv, rmsep, ...
    'VariableNames', ["Design", "RunsSplit", "LVs", "RMSECV", "RMSEP_NewRuns"])
%[text] Read the table row by row. A design that splits runs tends to report a small RMSECV and to choose more LVs, because the extra components fit run-specific detail that its test spectra share with their training neighbours. Its RMSECV then sits well below its own RMSEP. Leave-one-run-out asks the question the new runs ask, so with independent runs its RMSECV is the largest of the four and the closest to the RMSEP. Here the overlap of runs 1 and 2 pulls it down towards the other designs.
%%
%[text] ## 5. What the leak looks like
%[text] Out-of-fold predictions show the difference directly. Each spectrum is predicted by the model of the fold that held it out, so the scatter is the cross-validation itself; the card reports it as RMSECV. Compare the run-wise design (whole runs held out) with venetian blinds (every test spectrum has its neighbours in training).
honest = searches{strcmp(names, 'ByRun')};
leaky = searches{strcmp(names, 'Venetian')};
patworks.plot.predicted(honest.BestCV.OutOfFoldPredictions, cal, Names="cross-validation", ...
    Title="Leave one run out: out-of-fold predictions");
patworks.plot.predicted(leaky.BestCV.OutOfFoldPredictions, cal, Names="cross-validation", ...
    Title="Venetian blinds: out-of-fold predictions");
%[text] A tight venetian scatter is not evidence of a good model: it says the model can interpolate within a run it has seen. Any run-level offsets in the leave-one-run-out scatter are the kind of error a new run will also have.
%%
%[text] ## 6. The real test: new runs
%[text] The model chosen with leave-one-run-out, refitted on runs 1–3, now predicts runs 4 and 5. Neither run took part in any choice. An RMSEP above the leave-one-run-out RMSECV is what one expects given the overlap of runs 1 and 2; the comparison table shows how far the other designs were from it.
model = honest.BestEstimator;
newPrediction = predict(model, newRuns.X);
patworks.plot.predicted(newPrediction, newRuns, Names="test", Title="New runs 4 and 5");
fprintf("Leave one run out: RMSECV %.3g with %d LVs; RMSEP on new runs %.3g\n", ...
    honest.BestScore, honest.BestNumComponents, patworks.metrics.rmse(newRuns.Y, newPrediction));
%[text] Two new runs are a small test, and runs 1–3 give only three folds, so both numbers are rough. What generalises is the principle: report the error of a design that mimics how the model will be used, and check that its groups are independent.

learnResult = struct('Name', "glucoseValidationDesign", 'Status', "passed", ...
    'Metrics', struct('CalibrationSpectra', cal.NumSamples, 'NewRunSpectra', newRuns.NumSamples, ...
        'Variables', cal.NumVariables, 'Recipe', string(recipe.Name), ...
        'Designs', designNames.', 'SharedRuns', sharedRuns.', 'NumComponents', lvs.', ...
        'RMSECV', rmsecv.', 'RMSEPNewRuns', rmsep.', ...
        'RMSEPChosenModel', patworks.metrics.rmse(newRuns.Y, newPrediction)));
%%
%[text] ## Recap
%[text] - The fold design decides which samples count as unseen; random folds, venetian blinds and contiguous blocks can all test a model on runs it has already seen.
%[text] - Designs that split runs tend to report a small RMSECV and choose more latent variables, because the extra components fit run-specific detail that test spectra share with their training neighbours.
%[text] - A tight out-of-fold scatter under a leaky design shows only that the model can interpolate within runs it has seen.
%[text] - Report the error of the design that mimics how the model will be used, check that its groups share no material, and check it against runs that took part in no choice.
%%
%[text] ## Try this
%[text] - Group by the sample code: `code = lower(extractBefore(cal.Samples.SampleID, "_"));` and `makeSplits(n, Method="group", Groups=code, NumFolds=5)`. How much larger is RMSECV when no code is on both sides?
%[text] - Give venetian blinds a block size: `Method="venetian", BlockSize=20` keeps 20 neighbouring spectra together. How large must a block be before RMSECV approaches the leave-one-run-out value?
%[text] - Use all 786 spectra (remove the `rows` call). Which numbers change, and does the ranking of the designs?
%[text] - Rotate the roles: calibrate on runs 3–5 and treat runs 1 and 2 as the new runs. Does the leave-one-run-out RMSECV still predict the RMSEP better than the other designs?

%[appendix]{"version":"1.0"}
%---
%[metadata:view]
%   data: {"layout":"inline"}
%---
