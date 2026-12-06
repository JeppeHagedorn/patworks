%[text] # NIR assay of intact tablets: from raw spectra to a transferred calibration
%[text] This walkthrough develops a PLS calibration for the API content of intact pharmaceutical tablets (IDRC 2002 shootout, public data) and follows it through every decision a method developer makes: look at the data, pick preprocessing and latent variables, triage outliers, try variable selection, screen pipelines, quantify uncertainty, validate on an external test set and transfer the model to a second instrument.
%[text] Each section asks one question, answers it with one or two calls and says what to look for. Data live in a `patworks.SpectralData` object (spectra, wavelength axis, API reference, and a `Samples` table with `Role` and `Instrument`), so the plots label themselves. Every `patworks.plot` function draws one figure and returns a `patworks.plot.Plot` whose `Data` table holds the plotted numbers.
%[text:tableOfContents]{"heading":"Outline"}
%%
%[text] ## 1. Load the study
%[text] `patworks.datasets.load("tablets")` returns all spectra in one `SpectralData`: 155 + 40 calibration tablets on instrument 1, 460 test tablets measured on both instruments, and 40 transfer standards measured on both. `role` and `where` pick subsets by the `Samples` table.
if isempty(which('patworks.Pipeline'))
    addpath(fileparts(fileparts(mfilename('fullpath'))));
end
if exist('gcp', 'file') == 2 && license('test', 'Distrib_Computing_Toolbox') && isempty(gcp('nocreate'))
    parpool('Processes', patworks.internal.parallelWorkerLimit("processes"));   % optional: screenPLS uses it
end

d = patworks.datasets.load("tablets");
cal = d.role("calibration");
test1 = d.role("test").where("Instrument", 1);
test2 = d.role("test").where("Instrument", 2);
standards = d.role("transfer");

groupsummary(d.Samples, ["Role", "Instrument"])
fprintf("Reference uncertainty of the assay: ± %.1f mg\n", d.Info.ReferenceUncertainty);
%%
%[text] ## 2. What do the spectra look like?
%[text] Raw spectra coloured by API content: the large offsets between tablets come from thickness and density (scatter), not from the API. Above about 1720 nm the tablets absorb almost all light and the signal is noise (shaded). SNV removes most of the offset; the correlation spectrum shows where the API signal lives once it has.
noisyWall = [1720 1898];
patworks.plot.spectra(cal, ColorBy="API", Exclude=noisyWall, Title="Raw calibration spectra");
calSNV = patworks.preprocessing.SNV().fitTransform(cal);
patworks.plot.spectra(calSNV, ColorBy="API", Exclude=noisyWall, YLabel="SNV intensity", ...
    Title="After SNV");
patworks.plot.correlation(calSNV, Exclude=noisyWall);
%%
%[text] ## 3. Exploratory PCA: is the API the dominant source of variance?
%[text] No. A PCA on SNV spectra spends its first components on physical variation and the noisy wall; the API appears only in a later component. That is the reason to use a supervised method (PLS) rather than regress on the first principal components.
pcaModel = fit(patworks.Pipeline({patworks.preprocessing.SNV(), patworks.preprocessing.MeanCenter(), ...
    patworks.decomposition.PCA(NumComponents=5)}), cal);
patworks.plot.scree(pcaModel);

pcaScores = transform(pcaModel, cal);
pcaTable = table((1:5).', correlate(pcaScores, cal.Y), correlate(pcaScores, cal.Samples.Weight), ...
    correlate(pcaScores, cal.Samples.Hardness), 'VariableNames', ["PC", "r_API", "r_Weight", "r_Hardness"])
[~, apiPC] = max(abs(pcaTable.r_API));
patworks.plot.scores(pcaModel, cal, Components=[1 apiPC], ColorBy="API");
patworks.plot.loadings(pcaModel, cal, Components=[1 apiPC], Exclude=noisyWall);
%%
%[text] ## 4. Preprocessing and the number of latent variables
%[text] The baseline recipe is a first-derivative Savitzky-Golay filter (removes offsets and slopes), SNV (removes multiplicative scatter) and mean centring. Ten venetian-blind folds estimate the prediction error for 1 to 10 LVs. `ScoreTolerance=0.15` picks the smallest model whose RMSECV is within 0.15 mg of the best (an absolute tolerance, in the response units), and we cap it at 5 LVs.
prepFactory = @(~) patworks.Pipeline({ ...
    patworks.preprocessing.SavGol(Window=15, PolyOrder=2, Derivative=1), ...
    patworks.preprocessing.SNV(), patworks.preprocessing.MeanCenter()});
splits = patworks.modelSelection.makeSplits(cal.NumSamples, Method="venetian", NumFolds=10);
patworks.plot.splits(splits, cal);

lvSearch = patworks.modelSelection.plsPathSearch(prepFactory, struct('Name', "SG15 d1 + SNV + MC"), ...
    1:10, cal.X, cal.Y, Splits=splits, ScoreTolerance=0.15, ModelOptions=struct('Scale', false));
patworks.plot.cvCurve(lvSearch, cal);

numLVs = min(5, bestLVs(lvSearch));
basePrep = prepFactory([]);
baseTemplate = patworks.Pipeline([basePrep.Steps, ...
    {patworks.regression.PLS(NumComponents=numLVs, Scale=false)}]);
baseModel = fit(baseTemplate, cal);
patworks.plot.preprocessing(baseModel, cal, Steps=3, ColorBy="API", Exclude=noisyWall);
%[text] Read the pipeline figure left to right: each box is one fitted step with what it learned, the arrows give the number of wavelengths passed on, and the thumbnail under each box shows the calibration spectra after that step, coloured by API, so you can see where the scatter offsets disappear.
patworks.plot.pipeline(baseModel, cal, ColorBy="API");
%%
%[text] ## 5. How good is the baseline model, and what does it use?
%[text] The calibration fit (RMSEC) is optimistic; the pooled cross-validated error (RMSECV) is the honest number. Compare both with the ±1.3 mg reference uncertainty: a model cannot be checked against a reference better than the reference itself. The regression vector and VIP show which bands carry the prediction.
baseCV = patworks.modelSelection.crossValidate(baseTemplate, cal.X, cal.Y, Splits=splits, ...
    Scoring="rmse", Aggregation="pooled");
stats = patworks.metrics.regressionStatistics([cal.Y; cal.Y], ...
    [predict(baseModel, cal); baseCV.OutOfFoldPredictions], ...
    Cohorts=[repmat("Calibration", cal.NumSamples, 1); repmat("10-fold CV", cal.NumSamples, 1)]);
stats.Summary(:, ["Cohort", "N", "RMSE", "SEP", "Bias", "Slope", "Syx", "R2"])

patworks.plot.predicted(baseModel, cal);
patworks.plot.coefficients(baseModel, cal, Exclude=noisyWall);
patworks.plot.importance(baseModel, cal, Exclude=noisyWall);
%%
%[text] ## 6. Which calibration tablets are unusual, and why?
%[text] The outlier map splits samples into four kinds: extreme but well modelled (high T², good leverage), not described by the model (high Q), both, and regular. Cook's distance asks a different question: which tablets change the regression when left out. Contributions show where in the spectrum the worst Q residual comes from, and the inner relation of LV1 shows whether the X-Y relation is linear and which tablets pull on it.
outliers = patworks.plot.outlierMap(baseModel, cal, NumLabels=6);
outliers.Info.Quadrants
patworks.plot.distances(baseModel, cal, Statistic="cooks");

[~, worstQ] = max(outliers.Data.Q);
patworks.plot.contributions(baseModel, cal, outliers.Data.SampleID(worstQ), Exclude=noisyWall);
patworks.plot.innerRelation(baseModel, cal, Component=1);
%%
%[text] ## 7. Does variable selection beat the full spectrum?
%[text] Five selectors run with the same preprocessing (50-channel windows for the interval methods) and at most 5 LVs, each validated inside the same folds: single-interval PLS, forward and backward interval PLS, and VIP or selectivity ratio above 1 refitted inside every fold (`FoldPLSSelector`, so the selection never sees the test fold).
maxLVs = 5;
common = {'Width', 50, 'Step', 50, 'Components', 1:maxLVs, 'Splits', splits, 'PreprocessingFactory', prepFactory, ...
    'PreprocessingCandidates', struct('Name', "base"), 'Aggregation', "pooled", ...
    'ModelOptions', struct('Scale', false), 'Metadata', cal.metadata()};
fullSpectrum = patworks.modelSelection.plsPathSearch(prepFactory, struct('Name', "Full"), 1:maxLVs, ...
    cal.X, cal.Y, Splits=splits, Aggregation="pooled", ModelOptions=struct('Scale', false));
oneInterval = patworks.modelSelection.intervalPLSSearch(cal.X, cal.Y, common{:});
forward = patworks.modelSelection.multiIntervalPLSSearch(cal.X, cal.Y, common{:}, ...
    Strategy="forward", MaxIntervals=5);
backward = patworks.modelSelection.multiIntervalPLSSearch(cal.X, cal.Y, common{:}, ...
    Strategy="backward", MinIntervals=2, MaxCandidates=120);
vip = foldSelectorSearch("vip", prepFactory, maxLVs, cal, splits);
sr = foldSelectorSearch("sr", prepFactory, maxLVs, cal, splits);

masks = {true(1, cal.NumVariables), oneInterval.SupportMask, forward.SupportMask, ...
    backward.SupportMask, selectedMask(vip), selectedMask(sr)};
selection = table(["Full spectrum"; "iPLS"; "Forward iPLS"; "Backward iPLS"; "VIP > 1"; "SR > 1"], ...
    cellfun(@nnz, masks(:)), ...
    cellfun(@bestLVs, {fullSpectrum; oneInterval; forward; backward; vip; sr}), ...
    [fullSpectrum.BestScore; oneInterval.BestScore; forward.BestScore; backward.BestScore; vip.BestScore; sr.BestScore], ...
    'VariableNames', ["Method", "Channels", "LVs", "RMSECV"]);
sortrows(selection, "RMSECV")

patworks.plot.regions(forward, calSNV, YLabel="SNV intensity");
patworks.plot.regions(masks{6}, calSNV, YLabel="SNV intensity", Title="Selectivity ratio > 1");
%[text] Interval selection that drops the noisy wall usually helps; VIP and SR keep the strongest API bands but can discard useful context. The differences of a few hundredths of a mg are within the CV noise, so they are inputs to the screening below rather than decisions on their own.
%%
%[text] ## 8. Screening preprocessing pipelines
%[text] `screenPLS` crosses four stages (smoothing or derivative, scatter correction, centring or autoscaling, and the variable sets from section 7) with 1 to 6 LVs and cross-validates every combination. Each point in the cloud is one model at (RMSECV, RMSECV/RMSEC): good models sit low and left. The ratio guards against overfitting; the coral lines are the sweet-spot limits.
sgSweep = patworks.modelSelection.stepGrid(@patworks.preprocessing.SavGol, ...
    Window=7:4:31, PolyOrder=1:3, Derivative=0:2);
whittakerSweep = patworks.modelSelection.stepGrid(@patworks.preprocessing.WhittakerFilter, ...
    Lambda=10.^(1:6));
emscSweep = patworks.modelSelection.stepGrid(@patworks.preprocessing.EMSC, Order=1:3);
normSweep = patworks.modelSelection.stepGrid(@patworks.preprocessing.VectorNormalizer, LNorm=[1, 2, Inf]);
setNames = ["Full spectrum", "Forward iPLS", "Backward iPLS", "VIP > 1", "SR > 1"];
setSteps = [{[]}, cellfun(@(m) {patworks.preprocessing.IndexSelector(Features=find(m))}, masks([3 4 5 6]))];
stages = { ...
    [{[]}, sgSweep, whittakerSweep], ...
    [{[]}, emscSweep, {patworks.preprocessing.SNV(), ...
        patworks.preprocessing.VSN(NumIterations=20, RandomState=42)}, normSweep], ...
    {patworks.preprocessing.MeanCenter(), patworks.preprocessing.StandardScaler()}, ...
    setSteps};

screen = patworks.modelSelection.screenPLS(stages, 1:6, cal.X, cal.Y, Splits=splits, ...
    Metadata=cal.metadata(), MaxRatio=1.18, RMSECVTolerance=0.05, TopK=30);
screen.Models.VarSelection = setNames(screen.ChoiceMatrix(screen.Models.PipelineID, 4)).';
fprintf("%d models from %d pipelines\n", screen.NumModels, screen.NumPipelines);
top = sortrows(screen.Models(screen.Models.Rank <= 10, :), "Rank");
top(:, ["Rank", "ModelID", "Recipe", "VarSelection", "NumComponents", "RMSEC", "RMSECV", "Ratio"])

patworks.plot.screening(screen, Units="mg");
patworks.plot.screening(screen, ColorBy="selection", Units="mg", Title="Pipeline screening by variable set");
%[text] The search path shows how the top-ranked recipe was reached: one column per stage, one node per option coloured by the best RMSECV any model with that option achieved, the chosen model as a thick line and the next ten as faint lines; a column whose nodes share one colour is a stage that hardly mattered.
patworks.plot.searchPath(screen, Units="mg");
%%
%[text] ## 9. Choose a candidate and quantify its uncertainty
%[text] The top-ranked model is not automatically the one to deploy. Here we pick a parsimonious 3-LV pipeline from the sweet spot (change `chosenID` to inspect any other row of `screen.Models`). `reconstructScreenedPipeline` rebuilds it as an ordinary `Pipeline`, and refitting it must reproduce the screened numbers exactly.
chosenID = 14151;
if ~ismember(chosenID, screen.Models.ModelID)   % grid changed: take the smallest sweet-spot model
    sweet = sortrows(screen.Models(screen.Models.InSweetSpot, :), ["NumComponents", "Rank"]);
    chosenID = sweet.ModelID(1);
end
chosenRow = screen.Models(screen.Models.ModelID == chosenID, :);
template = patworks.modelSelection.reconstructScreenedPipeline(screen, chosenID);
model = fit(template, cal);
rebuiltCV = patworks.modelSelection.crossValidate(template, cal.X, cal.Y, Splits=splits, ...
    Scoring="rmse", Aggregation="pooled", Metadata=cal.metadata(), NJobs=1);
table(chosenID, chosenRow.Recipe, chosenRow.NumComponents, chosenRow.RMSECV, rebuiltCV.PooledScore, ...
    'VariableNames', ["ModelID", "Recipe", "LVs", "ScreenedRMSECV", "RebuiltRMSECV"])
%[text] 200 bootstrap refits give confidence bands on the regression vector (pointwise, and the wider simultaneous band that holds for all wavelengths at once), an out-of-bag error, and jackknife+-after-bootstrap (JaB+) 95 % prediction intervals for 40 test tablets the model has not seen.
query = test1.rows(1:40);
boot = patworks.modelSelection.bootstrapPLS(template, cal.X, cal.Y, NumBootstraps=200, ...
    Method="percentile", QueryX=query.X, Metadata=cal.metadata(), RandomState=2026);
patworks.plot.bootstrap(boot, Quantity="coefficients");
patworks.plot.intervals(model, query, Lower=boot.QueryPrediction.Lower, ...
    Upper=boot.QueryPrediction.Upper, Coverage=0.95);
refSigma = d.Info.ReferenceUncertainty;
fprintf("OOB RMSE %.2f mg; with ± %.1f mg reference noise removed: %.2f mg\n", ...
    boot.OOBPrediction.RMSE, refSigma, sqrt(max(0, boot.OOBPrediction.RMSE^2 - refSigma^2)));
%%
%[text] ## 10. External validation on 460 test tablets
%[text] The test tablets were never used for any decision above, so their RMSEP is the honest estimate of future performance. Look for a slope near 1 and a bias near 0 in the card, structure in the residuals, and whether the limits of agreement in the Bland-Altman plot are acceptable for the intended use.
patworks.plot.predicted(model, cal, test1);
patworks.plot.residuals(model, test1, Versus="reference");
patworks.plot.blandAltman(model, test1);
%[text] Did cross-validation rank the screened models correctly? Refit the Pareto-front models and compare their RMSECV with the test error.
pareto = screen.Models(screen.Models.IsPareto, :);
pareto.RMSEP = arrayfun(@(id) patworks.metrics.rmse(test1.Y, ...
    predict(fit(patworks.modelSelection.reconstructScreenedPipeline(screen, id), cal), test1)), pareto.ModelID);
sortrows(pareto(:, ["ModelID", "Recipe", "NumComponents", "RMSECV", "Ratio", "RMSEP"]), "RMSECV")
%%
%[text] ## 11. Transfer the calibration to instrument 2
%[text] The same 460 tablets measured on instrument 2 show how much a model suffers on a second instrument. The 40 transfer standards, measured on both, are all we may use to correct it, so the primary model is refitted without them. The transfer plot shows the mean spectral difference between instruments before and after a spectral-space transform (SST).
isStandard = ismember(cal.SampleID, standards.SampleID);
primaryCal = cal.rows(~isStandard);
primaryModel = fit(template, primaryCal);
std1 = standards.where("Instrument", 1);
std2 = standards.where("Instrument", 2);

sst = patworks.adaptation.SpectralSpaceTransform(NumComponents=4).fit(std2.X, ...
    Metadata=struct('XSource', std1.X));
patworks.plot.transfer(std1, std2, std2.withX(sst.transform(std2.X)), ...
    Names=["instrument 1" "instrument 2"]);
%[text] EPO takes the other route: it removes the directions in which the instruments differ from the calibration spectra before the model is fitted, so the model becomes blind to them.
epoModel = fit(patworks.Pipeline([{patworks.preprocessing.EPO(NumComponents=2)}, template.Steps]), ...
    primaryCal, Metadata=struct('XExternal', std2.X - std1.X));
test2SST = test2.withX(sst.transform(test2.X));
patworks.plot.predicted(primaryModel, test2, test2SST, Names=["instrument 2", "instrument 2 + SST"]);

scenarios = ["Instrument 1"; "Instrument 2, no correction"; "Instrument 2 + SST"; "Instrument 2, EPO model"];
rmsep = [patworks.metrics.rmse(test1.Y, predict(primaryModel, test1)); ...
    patworks.metrics.rmse(test2.Y, predict(primaryModel, test2)); ...
    patworks.metrics.rmse(test2.Y, predict(primaryModel, test2SST)); ...
    patworks.metrics.rmse(test2.Y, predict(epoModel, test2))];
table(scenarios, rmsep, 'VariableNames', ["Scenario", "RMSEP_mg"])
%%
%[text] ## 12. Report
%[text] One call collects the chosen model, its cross-validation, the screening, the bootstrap and the instrument-1 test set into a single self-contained HTML report (summary card and flags, diagnostics, interpretation, provenance) without refitting the model.
reportFile = fullfile(tempname, "tablets-calibration.html");
[~, reportFiles] = patworks.report.calibration(model, cal, test1, CrossValidation=rebuiltCV, ...
    Search=screen, Bootstrap=boot, Units="mg", OutputFile=reportFile);
fprintf("Report written to %s\n", reportFiles.HTMLFile);
%%
%[text] ## Local functions
function search = foldSelectorSearch(method, prepFactory, maxLVs, cal, splits)
    % CV search for a VIP or SR selector refitted inside every training fold.
    prep = prepFactory([]);
    factory = @(~) patworks.Pipeline([prep.Steps, ...
        {patworks.featureSelection.FoldPLSSelector(Method=method, Threshold=1.0, ...
            ModelFactory=@() patworks.regression.PLS(NumComponents=maxLVs, Scale=false))}]);
    search = patworks.modelSelection.plsPathSearch(factory, struct('Name', upper(method)), ...
        1:maxLVs, cal.X, cal.Y, Splits=splits, Aggregation="pooled", ModelOptions=struct('Scale', false));
end

function lvs = bestLVs(search)
    % Number of LVs of the chosen model of a path or interval search.
    if isfield(search, 'BestNumComponents')
        lvs = search.BestNumComponents;
    else
        lvs = search.Results.NumComponents(search.BestIndex);
    end
end

function r = correlate(A, b)
    % Pearson correlation of each column of A with the vector b (base MATLAB).
    A = A - mean(A, 1);
    b = b - mean(b);
    r = (A.' * b) ./ (vecnorm(A).' * norm(b));
end

function mask = selectedMask(search)
    % Variables kept by the selector of the refitted best pipeline.
    mask = search.BestEstimator.Steps{1}.Steps{end}.getSupport();
end

%[appendix]{"version":"1.0"}
%---
%[metadata:view]
%   data: {"layout":"inline"}
%---
