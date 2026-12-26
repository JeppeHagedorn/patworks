%[text] # Tablet API calibration: from a fitted model to a report someone else can check
%[text] A calibration is not finished when the cross-validated error looks good. Someone else, a reviewer, a QC lab or you in a year, has to be able to see what the model does to a spectrum, why this recipe and this number of latent variables were chosen, how well it predicts tablets it has never seen, and which checks it passes or fails. This sheet builds an NIR assay for the active ingredient (API) of intact tablets with a small preprocessing search and then documents it: the step table, the pipeline diagram, the search path, out-of-fold predictions, a one-call calibration report whose checks we read and verify by hand, and a one-page summary built from the same pieces.
%[text] Data: the public IDRC 2002 tablet shootout (Foss NIRSystems Multitab spectra, 600–1898 nm, API in mg; distributed via Eigenvector Research). The tablets walkthrough (`examples/tabletsChemometricWalkthrough.m`) develops the chemistry of this calibration in depth; here the model is deliberately simple so that the documentation is the subject.
%[text:tableOfContents]{"heading":"Outline"}
%%
%[text] ## 1. Calibration, test set and folds
%[text] The 195 calibration tablets were measured on instrument 1; 460 other tablets measured on the same instrument are the test set and stay untouched until the model is final. Ten venetian-blind folds (every tenth tablet in turn) are fixed before anything is fitted, so every comparison below is made on the same folds.
d = patworks.datasets.load("tablets");
cal = d.role("calibration");
test = d.role("test").where("Instrument", 1);
splits = patworks.modelSelection.makeSplits(cal.NumSamples, Method="venetian", NumFolds=10);
fprintf("Calibration %d tablets, test %d tablets, API %.1f-%.1f mg in calibration\n", ...
    cal.NumSamples, test.NumSamples, min(cal.Y), max(cal.Y));
%%
%[text] ## 2. A small, honest preprocessing search
%[text] Three recipes, each with 1 to 8 latent variables (LVs): SNV alone; a first-derivative Savitzky-Golay filter before SNV; and the same with the spectrum cut at 1700 nm, where the tablets become almost opaque and the signal turns to noise (the cut comes before SNV, so the noise does not enter the mean and standard deviation SNV divides by). Every recipe ends with mean centring. `plsPathSearch` fits each recipe inside every training fold and scores the pooled out-of-fold RMSE (RMSECV). `ScoreTolerance=0.1` picks the fewest LVs whose RMSECV is within 0.1 mg of the best: an absolute tolerance in the response units, because a model with fewer LVs is easier to defend.
%[text] Passing `cal` itself (not `cal.X, cal.Y`) hands the wavelength axis to the steps in every fold, so `RangeSelector(End=1700)` reads 1700 as nanometres, not as a column index, exactly as in `fit(model, cal)`.
sg = patworks.preprocessing.SavGol(Window=15, PolyOrder=2, Derivative=1);
snv = patworks.preprocessing.SNV();
cut = patworks.preprocessing.RangeSelector(End=1700);
mc = patworks.preprocessing.MeanCenter();
recipes = struct('Name', {"SNV", "SG d1 + SNV", "SG d1 + SNV, to 1700 nm"}, ...
    'Steps', {{snv, mc}, {sg, snv, mc}, {sg, cut, snv, mc}});
factory = @(recipe) patworks.Pipeline(recipe.Steps);

search = patworks.modelSelection.plsPathSearch(factory, recipes, 1:8, cal, ...
    Splits=splits, ScoreTolerance=0.1, NJobs=1);
recipeName = recipes(search.BestPreprocessingIndex).Name;
numLVs = search.BestNumComponents;
fprintf("Chosen: %s with %d LVs, RMSECV %.3f mg (lowest of all: %.3f mg with %d LVs)\n", ...
    recipeName, numLVs, search.BestScore, search.OptimalScore, search.OptimalNumComponents);
%%
%[text] ## 3. The model, and its out-of-fold predictions
%[text] `search.BestEstimator` is the chosen recipe and PLS refitted on all 195 tablets: the model we will document and deploy. Its recipe is itself a `Pipeline`, nested inside the model.
%[text] For the report we also want one cross-validated prediction per calibration tablet. `crossValidate` refits an *unfitted* copy of the same model in each of the same ten folds and returns them in `OutOfFoldPredictions`. Its pooled RMSE must equal the search's RMSECV for the chosen model: same recipe, same folds, same number.
model = search.BestEstimator;
template = patworks.Pipeline({factory(recipes(search.BestPreprocessingIndex)), ...
    patworks.regression.PLS(NumComponents=numLVs)});
cv = patworks.modelSelection.crossValidate(template, cal, Splits=splits, ...
    NJobs=1);
fprintf("RMSECV from crossValidate %.4f mg, from the search %.4f mg\n", cv.PooledScore, search.BestScore);
%%
%[text] ## 4. What does the fitted model contain?
%[text] `summary` lists the fitted steps in the order a new spectrum meets them, with nested pipelines expanded:
%[text] - **Name**: the short name of the step, for example `SG 15 · d1 · poly 2`. A range step is named by the columns it keeps in this table (`Range 1–551`) and by its wavelengths in the pipeline diagram of section 5 (`Range 600–1700 nm`).
%[text] - **Settings**: only the options that differ from the defaults; an empty cell means the step runs with its defaults.
%[text] - **WidthIn**, **WidthOut**: variables in and out. A filter keeps the width, a range selector shrinks it, and PLS turns the spectrum into as many scores as it has LVs.
%[text] - **Learned**: what `fit` estimated from the calibration tablets. "nothing (row-wise)" marks steps such as SNV that treat each spectrum on its own and so cannot leak information between tablets; "mean spectrum" is what centring subtracts from every future tablet.
%[text] - **Group**: the nested pipeline (the recipe) a step belongs to.
steps = summary(model)
%%
%[text] ## 5. Draw how the model was built
%[text] The pipeline diagram reads left to right. The first box is the data (195 spectra, 650 wavelengths, 600–1898 nm); each further box is one fitted step with what it learned, and the last box is the PLS model with the X and Y variance its LVs explain. The faint bracket over the preprocessing boxes is the nested recipe. Arrows carry the number of variables passed on, so a shrinking range is visible at a glance; a selector box also shows the kept fraction as a small bar.
%[text] Under each box a thumbnail shows the calibration spectra at that stage, coloured by API. Look for the stage where the large scatter offsets disappear (SNV) and where the colour order of the spectra becomes visible. The card under the model gives RMSEC and, because we passed the out-of-fold predictions, RMSECV.
pipelinePlot = patworks.plot.pipeline(model, cal, Predictions=cv, ColorBy="API");
%%
%[text] ## 6. How was the recipe chosen, and what were the runners-up?
%[text] The search path has one column per decision: the recipe, then the number of LVs. Each node is coloured by the best RMSECV that any model using that option reached; the thick line is the chosen model and the faint lines the next-best ones. A column whose nodes share one colour is a decision that hardly mattered; a node much darker than its neighbours is one that did.
pathPlot = patworks.plot.searchPath(search, Units="mg");
pathPlot.Data(:, ["StageName", "Option", "BestScore", "NumModels", "OnChosenPath"])
%[text] The table of all 24 models ranks the runners-up by RMSECV alone, so the chosen model can sit below rank 1 when the tolerance preferred fewer LVs. Rows within a few hundredths of a mg of each other are ties for practical purposes: the cross-validated error of 195 tablets is itself uncertain by more than that.
ranking = search.Results(:, ["NumComponents", "PooledScore", "Rank"]);
ranking.Recipe = [recipes(search.Results.PreprocessingCandidate).Name].';
head(sortrows(ranking, "Rank"), 6)
%%
%[text] ## 7. One call: the calibration report
%[text] `patworks.report.calibration` writes everything a reviewer needs into one self-contained HTML file: a summary card and checks, the data, the pipeline and its step table, the preprocessing stages, the model selection, performance on calibration, cross-validation and test, T²/Q diagnostics, interpretation and provenance. It never refits the model: every number comes from the predictions of the model we pass. The report closes the figures it draws and returns a `Report` object, so we can read what it concluded without opening the file.
folder = fullfile(tempdir, "patworks-tablets-report");
[calReport, reportFiles] = patworks.report.calibration(model, cal, test, CrossValidation=cv, ...
    Search=search, Author="Method development", ...
    Notes="Teaching example: IDRC 2002 tablets, instrument 1.", ...
    OutputFile=fullfile(folder, "tablets-api-calibration.html"), Overwrite=true);
numReportFigures = sum(cellfun(@(block) block.Kind == "figure", [calReport.Sections.Blocks]));
fprintf("%d sections, %d figures: %s\n", numel(calReport.Sections), numReportFigures, reportFiles.HTMLFile);
%[text] Open it with `web(reportFiles.HTMLFile)`; the file can be e-mailed as it is, because the images and the plotted data (as CSV links) are embedded.
%%
%[text] ## 8. Read the checks, and verify them
%[text] `toStruct` returns the report's JSON summary: per section its texts, metric cards, key-value lists and the captions of its tables and figures. The first metric card of the Summary section holds the headline numbers; RMSEC is the calibration fit (optimistic), RMSECV the cross-validated error and RMSEP the error on the 460 test tablets. SEP, bias, slope, Syx and R² are those of the test set.
summaryJSON = calReport.toStruct();
summarySection = summaryJSON.Sections{1};
card = summarySection.Metrics{1}.Values
%[text] The second text block of the summary holds the checks, one bullet each; failed checks start with **Flag:**. Each states its own rule, so nothing depends on a hidden threshold.
checks = splitlines(summarySection.Text{2});
checks = checks(startsWith(checks, "- "))
numFlags = nnz(contains(checks, "**Flag:**"));
%[text] **Slope and bias.** The slope of predicted on reference should be 1 and the mean residual 0. The report flags them when they differ by more than two standard errors: SE(slope) = Syx / $\\sqrt{\\sum (y - \\bar{y})^2}$ and SE(bias) = SEP / $\\sqrt{n}$. Recomputing both from the card reproduces the verdicts. Note what a flag means with 460 test tablets: the standard errors are small, so a statistically clear bias can still be practically negligible; compare it with the uncertainty of the reference assay (printed below) before acting on it.
slopeSE = card.Syx / sqrt(sum((test.Y - mean(test.Y)).^2));
biasSE = card.SEP / sqrt(test.NumSamples);
table(["Slope"; "Bias (mg)"], [card.Slope; card.Bias], [1; 0], [slopeSE; biasSE], ...
    [abs(card.Slope - 1) > 2*slopeSE; abs(card.Bias) > 2*biasSE], ...
    'VariableNames', ["Statistic", "Value", "Target", "SE", "Flag"])
fprintf("Reference assay uncertainty: ± %.1f mg\n", d.Info.ReferenceUncertainty);
%[text] **T² and Q.** Hotelling T² measures how extreme a tablet is *within* the model's LVs; Q is the part of its spectrum the model does not describe. Both 95 % limits are set on the calibration tablets, so about 5 % of tablets from the same population fall outside each limit by chance, test tablets included: about $1 - 0.95^2$ = 9.75 % fall outside either. The report therefore flags the test set only when more tablets are outside than chance explains, P(X ≥ k) < 0.01 for k of n outside (binomial), and lists every tablet outside either way. The outlier map of the test tablets against the calibration limits shows which tablets they are, and its count reproduces the check.
mapPlot = patworks.plot.outlierMap(model, test, Calibration=cal);
numOutside = nnz(mapPlot.Data.Quadrant ~= "regular");
chanceTail = 1;
if numOutside > 0
    chanceTail = betainc(1 - 0.95^2, numOutside, test.NumSamples - numOutside + 1);
end
fprintf("Test tablets outside the T2 (%.3g) or Q (%.3g) limit: %d of %d (P = %.2g by chance)\n", ...
    mapPlot.Info.T2Limit, mapPlot.Info.QLimit, numOutside, test.NumSamples, chanceTail);
%[text] **Range.** A test reference value outside the calibration range is predicted by extrapolation along the regression line, which the calibration never tested.
fprintf("Calibration API %.2f-%.2f mg; test tablets outside it: %d\n", min(cal.Y), max(cal.Y), ...
    nnz(test.Y < min(cal.Y) | test.Y > max(cal.Y)));
%%
%[text] ## 9. A one-page summary of your own
%[text] The calibration report is complete but long. For a review meeting a single page is often better. `patworks.report.Report` is the builder behind it: add sections, text (with bold, code and bullet lists in a light Markdown), metric cards, figures and key-value lists, then save. A figure is captured as an image when it is added, so `Close=true` closes it straight away; its plotted data travel with it as CSV.
onePage = patworks.report.Report("Tablet API assay: model summary", Author="Method development", ...
    Subtitle=recipeName + " + PLS (" + numLVs + " LV)");
onePage.addSection("Model");
onePage.addText("PLS calibration for **API** (mg) in intact tablets, fitted on " + cal.NumSamples + ...
    " tablets from instrument 1 and tested on " + test.NumSamples + " others. Recipe `" + recipeName + ...
    "`, chosen by 10-fold venetian cross-validation from three candidates.");
onePage.addMetrics(struct('RMSEC', card.RMSEC, 'RMSECV', card.RMSECV, 'RMSEP', card.RMSEP, ...
    'Flags', numFlags), Caption="Errors in mg; flags raised by the calibration report");
onePage.addSection("Test tablets");
testPlot = patworks.plot.predicted(model, cal, test, Visible="off");
onePage.addFigure(testPlot, Caption="Predicted against reference", Width=60, Close=true);
onePage.addText(["**Checks**"; ""; checks]);
onePage.addSection("Decision", 2);
onePage.addKeyValue(["Full report", "Status"], [reportFiles.HTMLFile, "for review"]);
summaryFiles = onePage.save(fullfile(folder, "tablets-api-summary.html"), Overwrite=true);
fprintf("One-page summary: %s\n", summaryFiles.HTMLFile);
%[text] Open the one-page summary with `web(summaryFiles.HTMLFile)`. In MATLAB Online the folder under `tempdir` is not shown in the Files panel: copy it next to your work with `copyfile(folder, fullfile(pwd, "tablets-report"))`, or pass a path on your MATLAB Drive as `OutputFile` (and to `save`) in the first place.
learnResult = struct('Name', "tabletsFromModelToReport", 'Status', "passed", ...
    'Metrics', struct('CalibrationRows', cal.NumSamples, 'TestRows', test.NumSamples, ...
        'Recipe', recipeName, 'NumComponents', numLVs, ...
        'RMSEC', card.RMSEC, 'RMSECV', card.RMSECV, 'RMSEP', card.RMSEP, ...
        'SearchRMSECV', search.BestScore, 'Slope', card.Slope, 'Bias', card.Bias, ...
        'NumFlags', numFlags, 'ReportSections', numel(calReport.Sections), ...
        'ReportFigures', numReportFigures), ...
    'Figures', [pipelinePlot.Figure, pathPlot.Figure, mapPlot.Figure]);
%%
%[text] ## Recap
%[text] - Fix the folds before fitting anything and compare every recipe on the same folds; `ScoreTolerance` trades a little RMSECV for fewer latent variables, which are easier to defend.
%[text] - `summary` and `patworks.plot.pipeline` show what each fitted step learned from the calibration data; row-wise steps such as SNV learn nothing that could leak between samples.
%[text] - `patworks.report.calibration` documents a model without refitting it, and its checks state their own rules, so they can be reproduced by hand from the reported numbers.
%[text] - With a large test set a statistically flagged slope or bias can be practically negligible, so compare it with the reference uncertainty; some samples fall outside 95 % $T^2$ and Q limits by chance.
%%
%[text] ## Try this
%[text] - Pass `Sections=["summary", "performance", "diagnostics"]` to `patworks.report.calibration` for a shorter report, or `OutputFolder=fullfile(tempdir, "tablets-report")` to get `index.html`, `report.json`, every figure as PNG and every plotted number as CSV.
%[text] - Run the report on the instrument-2 test tablets (`d.role("test").where("Instrument", 2)`): which checks flag the instrument change first?
%[text] - Save the one-page summary as Markdown and JSON with `onePage.save(fullfile(folder, "summary.md"), Format=["md" "json"])` and read the JSON back with `jsondecode(fileread(...))`.

%[appendix]{"version":"1.0"}
%---
%[metadata:view]
%   data: {"layout":"inline"}
%---
