%[text] # End-to-End Chemometric Model Development & Calibration Transfer on Intact Pharmaceutical Tablets
%[text] This live walkthrough showcases the complete **PATworks** (`R2026b`) modeling, diagnostics, variable-selection, combinatorial-screening, bootstrap, and calibration-transfer workflow on the **IDRC 2002 (Chambersburg) Pharmaceutical Tablet NIR Shootout** study (`patworks.datasets.loadStudy("tablets")`). Diffuse near-infrared transmission spectra ($600\\text{--}1898\\text{ nm}$, $2\\text{ nm}$ increment, $650$ channels) were acquired on intact tablets across two Foss NIRSystems Multitab spectrometers (`Instrument 1` primary and `Instrument 2` secondary unit). Each tablet carries an active pharmaceutical ingredient (API) reference assay between $152$ and $239\\text{ mg}$ (nominal $200\\text{ mg}$) with a laboratory wet-chemistry reference precision of $\\pm 1.3\\text{ mg}$.
%[text:tableOfContents]{"heading":"Walkthrough Outline"}
%[text] - Parallel Pool Initialization & Dataset Provenance
%[text] - Raw vs. SNV Spectral Inspection & High-Absorbance Edge Behavior
%[text] - Exploratory Data Analysis: `PCA` & `PCAInspector`
%[text] - Baseline PLS Calibration (`SavGol` + `SNV` + `MeanCenter`), `PLSInspector`, 3-Way Outlier Triage & Linked Outlier Migration
%[text] - Variable Selection Shootout (`iPLS`, `Forward iPLS`, `Backward iPLS`, `VIP` & `SR`) vs. `PCA` Loadings & `PLS` Coefficients
%[text] - High-Throughput Combinatorial Preprocessing Screening (`screenPLS`) Across Static Variable Subsets
%[text] - Candidate Selection (`Auto Rank-1` vs. `#14151`), Standalone Recalculation & Bootstrap (`OOB` + `JaB+`) vs. $\\pm 1.3\\text{ mg}$
%[text] - External Holdout Validation on All 460 Primary Tablets & True `RMSEP` Ratio-Plot Overlay
%[text] - Cross-Instrument Calibration Transfer (`Primary Instrument 1` $\\rightarrow$ `Secondary Instrument 2` via `SST` & `EPO`) \
%%
%[text] ## 1. Initialize the `Processes` Parallel Pool & Load the Bundled Tablets Study
%[text] Connect to the local `Processes` parallel pool (up to 20 CPU workers in R2026b) and record wall-clock timings (`timings`) for every stage of the workflow. The bundled `"tablets"` study preserves all $195$ calibration tablets on Primary Instrument 1 (`X`, `y`), all $460$ external test tablets on both Primary Instrument 1 (`XTest`, `yTest`) and Secondary Instrument 2 (`XTest2`), plus the $40$ paired transfer standards (`TransferStandards.Primary` and `TransferStandards.Secondary`).
workflowClock = tic;
timings = struct();
if isempty(which('patworks.Pipeline'))
    if isfile(fullfile(pwd, '+patworks', 'Pipeline.m'))
        addpath(pwd);
    elseif isfile(fullfile(fileparts(pwd), '+patworks', 'Pipeline.m'))
        addpath(fileparts(pwd));
    end
    patworks.setup;
end
tStage = tic;
activePool = gcp('nocreate');
if isempty(activePool)
    maxProcWorkers = patworks.internal.parallelWorkerLimit("processes");
    activePool = parpool('Processes', maxProcWorkers);
end
timings.PoolSetupSeconds = toc(tStage);
tStage = tic;

% Load data
tablets = patworks.datasets.loadStudy("tablets");

timings.LoadStudySeconds = toc(tStage);

% Extract X, y for test and train
XCal = tablets.X;
yCal = tablets.y;
XTest = tablets.XTest;
yTest = tablets.yTest;
XTest2 = tablets.XTest2;
stdPrimary = tablets.TransferStandards.Primary;
stdSecondary = tablets.TransferStandards.Secondary;

% Get WL axis
wl = tablets.XAxis;

refSigma = tablets.ReferenceUncertainty;

% Get an overview of the study
studyOverview = table( ...
    ["Calibration (Primary Inst 1)"; "Transfer Standards (Paired Inst 1 & 2)"; "External Test (Primary Inst 1 & Secondary Inst 2)"], ...
    [size(XCal, 1); size(stdPrimary, 1); size(XTest, 1)], ...
    [min(yCal); min(tablets.TransferStandards.y); min(yTest)], ...
    [max(yCal); max(tablets.TransferStandards.y); max(yTest)], ...
    repmat(numel(wl), 3, 1), ...
    repmat(refSigma, 3, 1), ...
    'VariableNames', {'Cohort', 'NumTablets', 'MinAssay_mg', 'MaxAssay_mg', 'Channels', 'RefSigma_mg'});
disp(studyOverview)
%%
%[text] ## 2. Raw vs. SNV-Corrected Calibration Spectra Colored by API Assay
%[text] Plotting the $195$ raw diffuse-transmission calibration spectra alongside row-wise `SNV` normalization colored by API assay ($\\text{mg}$, `Viridis` continuous scale) immediately highlights what jumps out spectroscopically:
%[text] - **Strong pathlength/thickness baseline offsets** across $600\\text{--}1650\\text{ nm}$ (driven by physical tablet weight and hardness variation) completely obscure the API concentration gradient in the raw absorbance traces.
%[text] - **Severe detector noise and photon starvation above** $\\sim 1720\\text{ nm}$ where intact-tablet C--H combination bands become optically thick, plus visible/electronic roll-off below $660\\text{ nm}$. When `SNV` is applied across all $650$ channels, that noisy $\>1720\\text{ nm}$ tail contaminates every spectrum's row standard deviation! \
tStage = tic;

% Preprocess 
[XCalSNV, ~] = patworks.preprocessing.SNV().fitTransform(XCal);

timings.RawAndSNVSeconds = toc(tStage);

% Plot raw and prepro'd data
tlSpec = tiledlayout(2, 1, 'TileSpacing', 'compact', 'Padding', 'compact');
axRaw = nexttile(tlSpec, 1);

patworks.plotting.SpectraPlot(wl, XCal, ColorBy=yCal, ColorbarLabel="API Assay (mg)").render( ...
    axRaw, Title="Raw Calibration Diffuse Transmission Spectra (195 Intact Tablets, Inst 1)", ...
    XLabel="Wavelength (nm)", YLabel="Apparent Absorbance");
xregion(axRaw, 1720, 1898, 'FaceColor', [0.8824, 0.3412, 0.3490], 'FaceAlpha', 0.12);

axSNV = nexttile(tlSpec, 2);
patworks.plotting.SpectraPlot(wl, XCalSNV, ColorBy=yCal, ColorbarLabel="API Assay (mg)").render( ...
    axSNV, Title="SNV-Normalized Calibration Spectra (Notice Noisy High-Absorbance Wall > 1720 nm)", ...
    XLabel="Wavelength (nm)", YLabel="SNV Intensity");
xregion(axSNV, 1720, 1898, 'FaceColor', [0.8824, 0.3412, 0.3490], 'FaceAlpha', 0.12);
%%
%[text] ## 3. Exploratory Data Analysis: `SNV + MeanCenter + PCA` (`PCAInspector`)
%[text] Fit a 5-component `PCA` pipeline (`SNV -> MeanCenter -> PCA`) to explore the dominant spectral variance directions before fitting any regression model. Wrapping `pcaPipe` in `patworks.inspector.PCAInspector` exposes component variance thresholds, Hotelling's $T^2$ and $Q$-residual limits, and correlations against physical tablet properties (`weight`, `hardness`, and `assay`).
tStage = tic;

% Build PCA pipeline
pcaPipe = patworks.Pipeline({ ...
    patworks.preprocessing.SNV(), ...
    patworks.preprocessing.MeanCenter(), ...
    patworks.decomposition.PCA(NumComponents=5)}).fit(XCal);

% Call PCAInspector and get summary
pcaInsp = patworks.inspector.PCAInspector(pcaPipe, XCal, yCal, XAxis=wl);
pcaSummary = pcaInsp.summary();

timings.ExploratoryPCASeconds = toc(tStage);

% Extract scores
pcaScores = pcaInsp.getScores("train");

% Find correlation coeff
corrMat = corr(pcaScores, tablets.Responses);

% Tabularize explained var vs Y matrix
pcaTable = table((1:5).', 100 * pcaSummary.ExplainedVarianceRatio(:), ...
    100 * pcaSummary.CumulativeVariance(:), ...
    corrMat(:, 1), corrMat(:, 2), corrMat(:, 3), ...
    'VariableNames', {'PC', 'ExplainedVar_Pct', 'CumulativeVar_Pct', 'r_Weight', 'r_Hardness', 'r_APIAssay'});

disp(pcaTable)
%%
%[text] ## 3b. Visualizing `PCAInspector` Scores (Colored by API) & Spectral Loadings
%[text] Notice how `PC1` and `PC2` capture $>76\\%$ of total spectral variance—heavily weighted toward the noisy $>1720\\text{ nm}$ wall and physical tablet weight/hardness—while `PC4` ($r = -0.64$ with API assay) and `PC3` ($r = +0.37$) resolve clean aromatic/C--H overtone bands around $1120\\text{--}1380\\text{ nm}$ and $1540\\text{--}1690\\text{ nm}$.
% Plot PCA scores, explained variance, and wide landscape loadings
[figPCA, axPCASeed] = patworks.plotting.setupFigure(FigSize=[11.4, 6.6]);
delete(axPCASeed);
tlPCA = tiledlayout(figPCA, 2, 2, 'TileSpacing', 'compact', 'Padding', 'compact');
axP1 = nexttile(tlPCA, 1);
[~, topTwoPCs] = maxk(abs(corrMat(:, 3)), 2);
topTwoPCs = sort(topTwoPCs(:).');

% Plot top API-correlated PCs
patworks.plotting.ScoresPlot(pcaScores, Components=topTwoPCs, ColorBy=yCal, ...
    ColorbarLabel="API Assay (mg)", ExplainedVariance=pcaSummary.ExplainedVarianceRatio).render( ...
    axP1, Title=sprintf("PCA Scores (PC%d vs. PC%d Colored by API mg)", topTwoPCs(1), topTwoPCs(2)));

% Plot explained variance
axP2 = nexttile(tlPCA, 2);
patworks.plotting.ExplainedVariancePlot(pcaSummary.ExplainedVarianceRatio, Threshold=0.95).render( ...
    axP2, Title="PCA Cumulative Explained Variance");

% Plot PCA loadings across full width (LoadingsPlot auto-places legend in open upper-left corner)
axP3 = nexttile(tlPCA, [1, 2]);
patworks.plotting.LoadingsPlot(pcaInsp.getLoadings(), ...
    FeatureNames=wl, Components=1:4, ExplainedVariance=pcaSummary.ExplainedVarianceRatio).render( ...
    axP3, Title="PCA Loadings PC1–PC4 (PC1 Dominated by >1720 nm Noise; PC4 Captures API Overtones)", ...
    XLabel="Wavelength (nm)");
%%
%[text] ## 4. Baseline PLS Calibration (`SavGol(15,2,1) -> SNV -> MeanCenter`) & Parsimonious LV Selection
%[text] Now fit our first supervised PLS model on the $195$ calibration tablets using `SavGol(Window=15, PolyOrder=2, Derivative=1) -> SNV -> MeanCenter`. Evaluating $1\\text{--}10\\text{ LVs}$ with 10-fold Venetian-blind cross-validation (`plsPathSearch`) confirms that `RMSECV` bottoms out around $4\\text{--}5\\text{ LVs}$ (`~4.5 mg`) and degrades above $6\\text{ LVs}$ as extra components fit detector noise. Keeping $\\le 5\\text{ LVs}$ matches the simple two-component physical chemistry (API vs. excipient matrix).
% Make CV splits
splits10 = patworks.modelSelection.makeSplits(size(XCal, 1), Method="venetian", NumFolds=10);

% PLS pipeline
basePrepFactory = @(~) patworks.Pipeline({ ...
    patworks.preprocessing.SavGol(Window=15, PolyOrder=2, Derivative=1), ...
    patworks.preprocessing.SNV(), ...
    patworks.preprocessing.MeanCenter()});

tStage = tic;

% Search for optimal LVs
lvSearch = patworks.modelSelection.plsPathSearch( ...
    basePrepFactory, struct('Name', "SavGol15d1+SNV+MC"), 1:10, XCal, yCal, ...
    Splits=splits10, ScoreTolerance=0.15, ModelOptions=struct('Scale', false));
timings.BaselineLVSearchSeconds = toc(tStage);

% Display optimal LV table
lvCurve = lvSearch.Results(:, {'NumComponents', 'MeanScore', 'PooledScore', 'Rank'});
disp(lvCurve)
% Choose 5 LVs
chosenLVs = min(5, lvCurve.NumComponents(lvSearch.BestIndex));

% Rebuild PLS model using 5 LVs
baseModel = patworks.Pipeline({ ...
    patworks.preprocessing.SavGol(Window=15, PolyOrder=2, Derivative=1), ...
    patworks.preprocessing.SNV(), ...
    patworks.preprocessing.MeanCenter(), ...
    patworks.regression.PLS(NumComponents=chosenLVs, Scale=false)}).fit(XCal, yCal);

% Plot PLS component selection (legend and summary callout auto-place in open upper-right space)
[figLV, lvView] = patworks.plotting.plotPLSComponentSelection( ...
    lvSearch, Names="SavGol(15,2,1) + SNV + MC", ScoreLabel="RMSECV (mg API)");
%%
%[text] ## 5. Full `PLSInspector` Diagnostics: Calibration & Out-of-Fold CV Parity, `SEP`, `Syx` & `Slope`
%[text] Inspect the fitted `baseModel` with `patworks.inspector.PLSInspector` alongside out-of-fold CV predictions (`regressionStatistics`), reporting `RMSE`, bias-corrected `SEP`, `Syx`, `Bias`, and `Slope`:
tStage = tic;

% Engage PLS inspector
plsInsp = patworks.inspector.PLSInspector(baseModel, XCal, yCal, XAxis=wl);
calPredBase = plsInsp.getPredictions("train");

% Cross-validate PLS model
baseCV = patworks.modelSelection.crossValidate( ...
    patworks.Pipeline({ ...
        patworks.preprocessing.SavGol(Window=15, PolyOrder=2, Derivative=1), ...
        patworks.preprocessing.SNV(), ...
        patworks.preprocessing.MeanCenter(), ...
        patworks.regression.PLS(NumComponents=chosenLVs, Scale=false)}), ...
    XCal, yCal, Splits=splits10, Scoring="rmse", Aggregation="pooled");

% Get regression stats
baseStats = patworks.metrics.regressionStatistics( ...
    [yCal; yCal], [calPredBase; baseCV.OutOfFoldPredictions], ...
    Cohorts=[repmat("Calibration (195)", numel(yCal), 1); repmat("10-Fold CV (195)", numel(yCal), 1)], ...
    ResponseNames="Assay (mg)");

timings.PLSInspectorSeconds = toc(tStage);

% Display regression stats
disp(baseStats.Summary(:, {'Cohort', 'N', 'RMSE', 'SEP', 'Syx', 'Bias', 'Slope', 'R2'}))
% Plotting act vs pred and residuals
tlPLS = tiledlayout(1, 2, 'TileSpacing', 'compact', 'Padding', 'compact');

% Plot Act vs Pred
axParity = nexttile(tlPLS, 1);
patworks.plotting.PredictedVsActualPlot(yCal, calPredBase, Label="Calibration", ...
    NumComponents=chosenLVs, CVRMSE=baseCV.PooledScore, Units="mg").render(axParity);
patworks.plotting.PredictedVsActualPlot(yCal, baseCV.OutOfFoldPredictions, Label="10-Fold CV", ...
    Color="#F28E2B", Marker="s", AddIdealLine=true, ShowMetrics=false, Units="mg").render( ...
    axParity, Title=sprintf("%d-LV Baseline PLS (RMSEC=%.2f, RMSECV=%.2f mg)", ...
        chosenLVs, plsInsp.RMSETrain, baseCV.PooledScore));
legend(axParity, 'Location', 'northwest');

% Plot y residuals
axResid = nexttile(tlPLS, 2);
patworks.plotting.YResidualsPlot(baseCV.OutOfFoldPredictions - yCal, ...
    XValues=yCal, ColorBy=abs(baseCV.OutOfFoldPredictions - yCal), ...
    ColorbarLabel="|CV Error| (mg)", Label="10-Fold CV Residuals").render( ...
    axResid, Title="Cross-Validated Residuals vs. Reference Assay", ...
    XLabel="Reference Assay (mg)", YLabel="CV Prediction Error (mg)");
%%
%[text] ## 6. 3-Way Outlier Triage ($Q$, Hotelling's $T^2$, Cook's $D$)
%[text] Running `OutlierTriagePlot` separates calibration tablets into four chemometric archetypes: **good high-leverage anchors** (low/high dose extremes around $152\\text{ mg}$ and $239\\text{ mg}$ with high $T^2$, low $Q$, and low Cook's $D$ that anchor the calibration slope), **unmodeled spectral-**$Q$ **scans**, and **influential assay suspects** ($D \> 4/N$).
tStage = tic;

% Compute and classify outliers
triageView = patworks.plotting.OutlierTriagePlot( ...
    baseModel, XCal, yCal, SampleIDs=tablets.SampleIDs);

timings.OutlierTriageSeconds = toc(tStage);

% Display summary of outliers
archetypeSummary = groupsummary(triageView.TriageTable, "Archetype");
disp(archetypeSummary(:, {'Archetype', 'GroupCount'}))
% Plot triage view of outliers
[~, ~] = triageView.show(FigSize=[9.6, 5.4], AnnotateFlagged=true);
%%
%[text] ## 7. Outlier Migration Across `(Reduced T^2, Reduced Q)` Space (Cook's D Bubbles) & Linked Inner Relations
%[text] How do the most extreme tablets flagged in `triageView` move through `(Reduced T^2, Reduced Q)` space—and how does their Cook's $D$ influence grow or shrink—as latent variables `LV1 -> LV5` are added to the calibration? Using `latentDiagnostics` and `regressionInfluence`, we trace the two most extreme observations from each non-inlier archetype (`influential-assay-suspect`, `spectral-residual`, and `good-leverage`) with **bubble area scaled to Normalized Cook's** $D / (4/N)$, and link those exact tablets directly onto the `InnerRelationsPlot` ($t\_a$ vs. $u\_a$) panels!
TT = triageView.TriageTable;
extremeScore = max([TT.ReducedT2, TT.ReducedQ, TT.NormalizedCooksD], [], 2);
trackedRows = zeros(0, 1);

% Find and track triage-outliers
for arch = ["influential-assay-suspect", "spectral-residual", "good-leverage"]
    subIdx = find(TT.Archetype == arch);
    [~, topLocal] = maxk(extremeScore(subIdx), min(2, numel(subIdx)));
    trackedRows = [trackedRows; subIdx(topLocal)];
end
disp(TT(trackedRows, {'OriginalRow', 'SampleID', 'Archetype', 'ReducedT2', 'ReducedQ', 'NormalizedCooksD'}))

% Compute cumulative LV 1..chosenLVs Reduced T^2, Reduced Q, and Normalized Cook's D paths
latPath = patworks.inspector.latentDiagnostics(baseModel, XCal, Components=1:chosenLVs);
infPath = patworks.inspector.regressionInfluence(baseModel, XCal, yCal, Components=1:chosenLVs);
redT2Path    = latPath.Calibration.T2 ./ max(latPath.T2Limit, realmin);
redQPath     = latPath.Calibration.Q  ./ max(latPath.QLimit, realmin);
normCookPath = reshape(infPath.CooksDistance(:, 1, :), size(XCal, 1), chosenLVs) ./ infPath.Threshold;

% Bubble plot of LV 1 -> 5 trajectories in (Reduced T^2, Reduced Q) space on a fresh landscape figure
[figTraj, axTrajSeed] = patworks.plotting.setupFigure(FigSize=[11.4, 5.0]);
delete(axTrajSeed);
tlTraj = tiledlayout(figTraj, 1, 2, 'TileSpacing', 'compact', 'Padding', 'compact');
axTraj = nexttile(tlTraj, 1);
patworks.plotting.internal.styleAxes(axTraj, Mode="scatter");
hold(axTraj, 'on');
tab10 = patworks.plotting.internal.colorMap('tab10');

% Faint background cloud at final LV count (bubble size = Normalized Cook's Distance)
inlierRows = setdiff((1:size(XCal, 1)).', trackedRows);
bgSizes = 22 + 32 * min(normCookPath(inlierRows, end), 12);
scatter(axTraj, redT2Path(inlierRows, end), redQPath(inlierRows, end), bgSizes, ...
    [0.68, 0.73, 0.79], 'filled', 'MarkerFaceAlpha', 0.35, 'DisplayName', 'Inliers (at LV5)');

% Plot LV 1 -> 5 trajectory + Cook's D bubbles for each tracked outlier
for k = 1:numel(trackedRows)
    r = trackedRows(k);
    col = tab10(mod(k - 1, 10) + 1, :);
    t2Trace = redT2Path(r, :);
    qTrace  = redQPath(r, :);
    ckTrace = normCookPath(r, :);
    bubSz   = 28 + 38 * min(ckTrace, 15);
    lbl     = sprintf('%s (%s)', TT.SampleID(r), TT.Archetype(r));

    plot(axTraj, t2Trace, qTrace, '-', 'Color', [col, 0.65], 'LineWidth', 1.5, 'HandleVisibility', 'off');
    scatter(axTraj, t2Trace(1:end-1), qTrace(1:end-1), bubSz(1:end-1), col, ...
        'LineWidth', 1.1, 'MarkerFaceColor', 'white', 'HandleVisibility', 'off');
    scFinal = scatter(axTraj, t2Trace(end), qTrace(end), bubSz(end), col, 'filled', ...
        'MarkerEdgeColor', [0.15, 0.15, 0.15], 'LineWidth', 1.1, 'DisplayName', lbl);
    patworks.plotting.internal.attachDataTips(scFinal, ...
        {'Sample', TT.SampleID(r); 'Archetype', TT.Archetype(r); 'Cook D / (4/N)', ckTrace(end)}, ...
        XLabel="Reduced T^2", YLabel="Reduced Q");
    txt = text(axTraj, t2Trace(end), qTrace(end), "  " + TT.SampleID(r) + " (LV" + chosenLVs + ")", ...
        'FontName', 'Helvetica', 'FontSize', 9.5, 'Color', [0.12, 0.16, 0.21], 'Interpreter', 'none');
    txt.Units = 'data';
end

xline(axTraj, 1.0, '-.', 'Color', [0.8824, 0.3412, 0.3490], 'LineWidth', 1.3, 'HandleVisibility', 'off');
yline(axTraj, 1.0, '-.', 'Color', [0.8824, 0.3412, 0.3490], 'LineWidth', 1.3, 'HandleVisibility', 'off');
xlabel(axTraj, 'Reduced Hotelling T^2 (T^2 / T^2_{lim})');
ylabel(axTraj, 'Reduced Q Residual (Q / Q_{lim})');
title(axTraj, sprintf('LV 1 -> %d Outlier Migration (Bubble Area = Cook''s D)', chosenLVs));
patworks.plotting.internal.enableInteractiveLegend(axTraj, 'Location', 'southeast');

% Right panel: Cook's D evolution across LVs 1..5 for those same tracked tablets
axCookPath = nexttile(tlTraj, 2);
patworks.plotting.internal.styleAxes(axCookPath, Mode="scatter");
hold(axCookPath, 'on');
for k = 1:numel(trackedRows)
    r = trackedRows(k);
    col = tab10(mod(k - 1, 10) + 1, :);
    plot(axCookPath, 1:chosenLVs, normCookPath(r, :), 'o-', 'Color', col, ...
        'MarkerFaceColor', col, 'LineWidth', 1.6, 'DisplayName', char(TT.SampleID(r)));
end
yline(axCookPath, 1.0, '-.', 'Color', [0.8824, 0.3412, 0.3490], 'LineWidth', 1.3, ...
    'DisplayName', 'Cook''s D Cutoff (4/N)');
xticks(axCookPath, 1:chosenLVs);
xlabel(axCookPath, 'Latent Variable Count (LVs)');
ylabel(axCookPath, 'Normalized Cook''s D / (4/N)');
title(axCookPath, 'Cook''s Distance Evolution by Component');
patworks.plotting.internal.enableInteractiveLegend(axCookPath, 'Location', 'northwest');
%%
%[text] ## 7b. PLS Inner Relations ($t\_a$ vs. $u\_a$) with Tracked Outliers Highlighted
%[text] Plotting the component-by-component PLS inner relations (`createInnerRelationsPlot`) and highlighting those same six tracked calibration tablets (`selectSamples`) reveals *where* each outlier acts: `LV1` through `LV3` capture tight linear covariance between spectral scores $t\_a$ and deflated API scores $u\_a$ anchored by the `good-leverage` tablets, whereas `influential-assay-suspect` tablets pull vertically away from the inner-relation line (`u_a` residual)!
[~, ~, innerView] = plsInsp.createInnerRelationsPlot( ...
    Components=1:chosenLVs, YScoreMode="deflated", FigSize=[11.2, 5.4]);
selectedInnerPairs = innerView.selectSamples("calibration", TT.OriginalRow(trackedRows));
%%
%[text] ## 8. Variable Selection Shootout (Fixed `SavGol(15,2,1) + SNV + MeanCenter`, $\\le 5\\text{ LVs}$)
%[text] Now test whether variable selection beats the full $650$-channel spectrum at $\\le 5\\text{ LVs}$ under the exact same `SavGol(15,2,1) -> SNV -> MeanCenter` preprocessing:
%[text] - **Full Spectrum** ($650$ channels)
%[text] - **Single-Window** **`iPLS`** (`Width = 50` channels $= 100\\text{ nm}$)
%[text] - **Forward** **`iPLS`** (`multiIntervalPLSSearch`, `Strategy="forward"`, `Width = 50`)
%[text] - **Reverse / Backward** **`iPLS`** (`multiIntervalPLSSearch`, `Strategy="backward"`, `Width = 50`)
%[text] - **`VIP > 1.0`** (`FoldPLSSelector`) and **`Selectivity Ratio`** **(\*\*\*\*****`SR > 1.0`**) \
tStage = tic;

% Set params for max LVs
maxVarSelLVs = 5;

% Define cvFull
cvFull = patworks.modelSelection.plsPathSearch( ...
    basePrepFactory, struct('Name', "Full"), 1:maxVarSelLVs, XCal, yCal, ...
    Splits=splits10, Aggregation="pooled", ModelOptions=struct('Scale', false));

% Define settings iPLS single
iplsSingle = patworks.modelSelection.intervalPLSSearch( ...
    XCal, yCal, Width=50, Step=50, Components=1:maxVarSelLVs, Splits=splits10, ...
    PreprocessingFactory=basePrepFactory, PreprocessingCandidates=struct('Name', "base"), ...
    Aggregation="pooled", ModelOptions=struct('Scale', false), Metadata=struct('XAxis', wl));

% Define settings iPLS forward
iplsFwd = patworks.modelSelection.multiIntervalPLSSearch( ...
    XCal, yCal, Width=50, Step=50, Components=1:maxVarSelLVs, Strategy="forward", ...
    MaxIntervals=5, Splits=splits10, PreprocessingFactory=basePrepFactory, ...
    PreprocessingCandidates=struct('Name', "base"), Aggregation="pooled", ...
    ModelOptions=struct('Scale', false), Metadata=struct('XAxis', wl));

% Define settings iPLS reverse
iplsRev = patworks.modelSelection.multiIntervalPLSSearch( ...
    XCal, yCal, Width=50, Step=50, Components=1:maxVarSelLVs, Strategy="backward", ...
    MinIntervals=2, MaxCandidates=120, Splits=splits10, PreprocessingFactory=basePrepFactory, ...
    PreprocessingCandidates=struct('Name', "base"), Aggregation="pooled", ...
    ModelOptions=struct('Scale', false), Metadata=struct('XAxis', wl));

% Define settings for Variable Importance in Projection (VIP)
vipFactory = @(~) patworks.Pipeline({ ...
    patworks.preprocessing.SavGol(Window=15, PolyOrder=2, Derivative=1), ...
    patworks.preprocessing.SNV(), ...
    patworks.preprocessing.MeanCenter(), ...
    patworks.featureSelection.FoldPLSSelector(Method="vip", Threshold=1.0, ... % Threshold is the tunable param
        ModelFactory=@() patworks.regression.PLS(NumComponents=maxVarSelLVs, Scale=false))});

% Define settings Selectivity Ratio (SR)
srFactory = @(~) patworks.Pipeline({ ...
    patworks.preprocessing.SavGol(Window=15, PolyOrder=2, Derivative=1), ...
    patworks.preprocessing.SNV(), ...
    patworks.preprocessing.MeanCenter(), ...
    patworks.featureSelection.FoldPLSSelector(Method="sr", Threshold=1.0, ... % Threshold is the tunable param
        ModelFactory=@() patworks.regression.PLS(NumComponents=maxVarSelLVs, Scale=false))});

% Define CV schema for VIP
cvVIP = patworks.modelSelection.plsPathSearch( ...
    vipFactory, struct('Name', "VIP"), 1:maxVarSelLVs, XCal, yCal, ...
    Splits=splits10, Aggregation="pooled", ModelOptions=struct('Scale', false));

% Define CV schema for SR
cvSR = patworks.modelSelection.plsPathSearch( ...
    srFactory, struct('Name', "SR"), 1:maxVarSelLVs, XCal, yCal, ...
    Splits=splits10, Aggregation="pooled", ModelOptions=struct('Scale', false));


timings.VarSelShootoutSeconds = toc(tStage);
maskFull = true(1, numel(wl));
maskSingle = iplsSingle.SupportMask;
maskFwd = iplsFwd.SupportMask;
maskRev = iplsRev.SupportMask;
maskVIP = cvVIP.BestEstimator.Steps{1}.Steps{end}.getSupport();
maskSR = cvSR.BestEstimator.Steps{1}.Steps{end}.getSupport();

varSelNames = ["Full Spectrum"; "iPLS Single (w=50)"; "iPLS Forward (w=50)"; ...
    "iPLS Reverse (w=50)"; "VIP (> 1.0)"; "Selectivity Ratio (> 1.0)"];
varSelMasks = {maskFull; maskSingle; maskFwd; maskRev; maskVIP; maskSR};
varSelRMSECV = [cvFull.BestScore; iplsSingle.BestScore; iplsFwd.BestScore; ...
    iplsRev.BestScore; cvVIP.BestScore; cvSR.BestScore];
varSelLVs = [cvFull.Results.NumComponents(cvFull.BestIndex); ...
    iplsSingle.Results.NumComponents(iplsSingle.BestIndex); ...
    iplsFwd.BestNumComponents; iplsRev.BestNumComponents; ...
    cvVIP.Results.NumComponents(cvVIP.BestIndex); ...
    cvSR.Results.NumComponents(cvSR.BestIndex)];

% Display results
varSelSummary = table(varSelNames, cellfun(@nnz, varSelMasks), varSelLVs, varSelRMSECV, ...
    'VariableNames', {'Method', 'SelectedChannels', 'OptimalLVs', 'PooledRMSECV_mg'});
disp(sortrows(varSelSummary, 'PooledRMSECV_mg'))
%%
%[text] ## 8b. Comparing Selected Wavelength Intervals Against `PCA` Loadings & Baseline `PLS` Coefficients
%[text] Every variable-selection method drops `RMSECV` sharply (from $\\sim 4.5\\text{ mg}$ down to $\\sim 4.0\\text{--}4.1\\text{ mg}$ at just $4\\text{--}5\\text{ LVs}$) and confirms **both** our unsupervised `PCA` exploration from Section 3 and the supervised baseline `PLS` regression vector $b(\\lambda)$ from Section 4:
%[text] - **`PCA` API-Sensitive Loading (`PC4`, $r = -0.64$):** Unlike `PC1` (dominated by $>1720\\text{ nm}$ photon-starved noise and tablet mass), `PC4` peaks sharply across the aromatic/C--H overtone bands ($1120\\text{--}1380\\text{ nm}$ and $1540\\text{--}1690\\text{ nm}$).
%[text] - **Baseline Full-Spectrum `PLS` Regression Vector (`Coef`):** Shows clean chemical derivative lobes in those exact same bands, **plus** wild high-amplitude oscillations above $1720\\text{ nm}$ where full-spectrum `PLS` tries to cancel detector noise.
%[text] - **Interval Consensus:** Overlaying `iPLS-Forward`, `iPLS-Reverse`, and `SR > 1.0` onto `PC4` and the `PLS` regression vector shows that variable selection retains the structured API bands while excising $100\\%$ of the $>1720\\text{ nm}$ oscillatory tail! \
% Identify the PCA loading most strongly correlated with API assay (PC4) and the 5-LV PLS regression vector
[~, apiPC] = max(abs(corrMat(:, 3)));
pcaLoadings = pcaInsp.getLoadings();
pcAPILoading = reshape(pcaLoadings(:, apiPC), 1, []);
plsCoef = reshape(baseModel.Steps{end}.Coef, 1, []);
cleanSignalMask = wl <= 1720;

% Quantify how much clean PC4 loading energy, clean PLS |b|^2 energy, and >1720 nm noise each selector retains
pc4EnergyPct   = cellfun(@(m) 100 * sum(pcAPILoading(m & cleanSignalMask).^2) / max(eps, sum(pcAPILoading(cleanSignalMask).^2)), varSelMasks);
cleanEnergyPct = cellfun(@(m) 100 * sum(plsCoef(m & cleanSignalMask).^2) / max(eps, sum(plsCoef(cleanSignalMask).^2)), varSelMasks);
noisyTailPct   = cellfun(@(m) 100 * nnz(m & ~cleanSignalMask) / max(1, nnz(~cleanSignalMask)), varSelMasks);

alignmentSummary = table(varSelNames, cellfun(@nnz, varSelMasks), varSelLVs, varSelRMSECV, ...
    pc4EnergyPct, cleanEnergyPct, noisyTailPct, ...
    'VariableNames', {'Method', 'Channels', 'OptimalLVs', 'RMSECV_mg', 'CleanPC4_Energy_Pct', 'CleanPLS_b2_Captured_Pct', 'NoisyTail_gt1720nm_Pct'});
disp(sortrows(alignmentSummary, 'RMSECV_mg'))

% Compare selected wavelength intervals directly against PCA API loadings and the PLS regression vector
[figVS, axVSSeed] = patworks.plotting.setupFigure(FigSize=[11.4, 7.2]);
delete(axVSSeed);
tlVS = tiledlayout(figVS, 3, 1, 'TileSpacing', 'compact', 'Padding', 'compact');

% Tile 1: SNV spectra with iPLS-Forward intervals vs. excluded coral regions
axVS1 = nexttile(tlVS, 1);
patworks.plotting.FeatureSelectionPlot(wl, XCalSNV(1:30, :), maskFwd, ...
    ColorBy=yCal(1:30), ColorbarLabel="API (mg)").render( ...
    axVS1, Title=sprintf("iPLS-Forward Selected Intervals (%d / 650 Channels; Coral = Excluded)", nnz(maskFwd)), ...
    XLabel="Wavelength (nm)", YLabel="SNV Intensity");

% Tile 2: Direct overlay of PCA PC1 (noise/mass) vs. PC4 (API assay) + iPLS-Forward intervals
axVS2 = nexttile(tlVS, 2);
patworks.plotting.internal.styleAxes(axVS2, Mode="spectral");
hold(axVS2, 'on');
tab10 = patworks.plotting.internal.colorMap('tab10');

fwdStarts = find(diff([false, maskFwd]) == 1);
fwdEnds   = find(diff([maskFwd, false]) == -1);
for bIdx = 1:numel(fwdStarts)
    hv = "off";
    if bIdx == 1, hv = "on"; end
    xregion(axVS2, wl(fwdStarts(bIdx)), wl(fwdEnds(bIdx)), ...
        'FaceColor', tab10(3, :), 'FaceAlpha', 0.16, 'DisplayName', 'iPLS-Forward Band', 'HandleVisibility', hv);
end

plot(axVS2, wl, pcaLoadings(:, 1), '--', 'Color', [0.55, 0.58, 0.64], 'LineWidth', 1.2, ...
    'DisplayName', sprintf('PC1 Loading (Mass/Noise, r_{API} = %.2f)', corrMat(1, 3)));
plot(axVS2, wl, pcAPILoading, '-', 'Color', tab10(1, :), 'LineWidth', 1.6, ...
    'DisplayName', sprintf('PC%d Loading (API Overtone Band, r_{API} = %.2f)', apiPC, corrMat(apiPC, 3)));
yline(axVS2, 0, ':', 'Color', [0.45, 0.45, 0.45], 'HandleVisibility', 'off');
xlim(axVS2, [min(wl), max(wl)]);
ylabel(axVS2, 'PCA Loading');
title(axVS2, sprintf('Unsupervised PCA Loadings (PC1 vs. API-Correlated PC%d) & iPLS-Forward Band', apiPC));
patworks.plotting.internal.enableInteractiveLegend(axVS2, 'Location', 'northwest');

% Tile 3: Supervised 5-LV PLS Regression Vector b(lambda) vs. iPLS-Reverse & SR > 1.0 selected regions
axVS3 = nexttile(tlVS, 3);
patworks.plotting.internal.styleAxes(axVS3, Mode="spectral");
hold(axVS3, 'on');

revStarts = find(diff([false, maskRev]) == 1);
revEnds   = find(diff([maskRev, false]) == -1);
for bIdx = 1:numel(revStarts)
    hv = "off";
    if bIdx == 1, hv = "on"; end
    xregion(axVS3, wl(revStarts(bIdx)), wl(revEnds(bIdx)), ...
        'FaceColor', tab10(5, :), 'FaceAlpha', 0.14, 'DisplayName', 'iPLS-Reverse Kept Region', 'HandleVisibility', hv);
end

xregion(axVS3, 1720, 1898, 'FaceColor', [0.8824, 0.3412, 0.3490], 'FaceAlpha', 0.14, ...
    'DisplayName', 'Excluded >1720 nm Noise Wall');
plot(axVS3, wl, plsCoef, '-', 'Color', [0.20, 0.25, 0.32], 'LineWidth', 1.2, ...
    'DisplayName', 'Full-Spectrum 5-LV PLS Coef b(\lambda)');

srHighlight = nan(size(plsCoef));
srHighlight(maskSR) = plsCoef(maskSR);
plot(axVS3, wl, srHighlight, '-', 'Color', tab10(4, :), 'LineWidth', 2.2, ...
    'DisplayName', sprintf('SR > 1.0 Core Peaks (%d ch)', nnz(maskSR)));

yline(axVS3, 0, ':', 'Color', [0.45, 0.45, 0.45], 'HandleVisibility', 'off');
xlim(axVS3, [min(wl), max(wl)]);
xlabel(axVS3, 'Wavelength (nm)');
ylabel(axVS3, 'PLS Coef b(\lambda)');
title(axVS3, 'Baseline 5-LV PLS Regression Vector Overlaid with iPLS-Reverse & SR > 1.0 Selections');
patworks.plotting.internal.enableInteractiveLegend(axVS3, 'Location', 'northwest');
%%
%[text] ## 9. High-Throughput Combinatorial Preprocessing Screening (`screenPLS`) Across Static Variable Subsets
%[text] Next, freeze the five static variable selection masks (`FullSpectrum`, `iPLS-Forward`, `iPLS-Reverse`, `VIP`, and `SR`) and use `screenPLS` to sweep all combinations of:
%[text] - **Stage 1 — Filter / Smoother / Derivative:** `None`, `SavGol` (`Window = 7:4:31`, `PolyOrder = 1:3`, `Derivative = 0:2`), and `WhittakerFilter` ($\\lambda \\in {10^1, 10^2, 10^3, 10^4, 10^5, 10^6}$)
%[text] - **Stage 2 — Scatter / Row Normalization:** `None`, `EMSC` (`Order = 1:3`), `SNV`, `VSN`, and `L-Normalization` (`VectorNormalizer` with $L\_1, L\_2, L\_\\infty$)
%[text] - **Stage 3 — Column Scaling:** `MeanCenter` vs. `AutoScale` (`StandardScaler`)
%[text] - **Stage 4 — Static Variable Subsets:** `FullSpectrum`, `iPLS-Forward`, `iPLS-Reverse`, `VIP`, `SR` across **`LVs = 1:6`** \
% Stage 1: SavGol and Whittaker
sgSweep = patworks.modelSelection.stepGrid( ...
    @patworks.preprocessing.SavGol, Window=7:4:31, PolyOrder=1:3, Derivative=0:2);
whittakerSweep = patworks.modelSelection.stepGrid( ...
    @patworks.preprocessing.WhittakerFilter, Lambda=[1e1, 1e2, 1e3, 1e4, 1e5, 1e6]);

% Stage 2: EMSC, L-norm and VSN
emscSweep = patworks.modelSelection.stepGrid( ...
    @patworks.preprocessing.EMSC, Order=1:3);
lnormSweep = patworks.modelSelection.stepGrid( ...
    @patworks.preprocessing.VectorNormalizer, LNorm=[1, 2, Inf]);
vsnStep = patworks.preprocessing.VSN(NumIterations=20, RandomState=42);

% Stage 4: VarSel
staticMasks = {maskFull, maskFwd, maskRev, maskVIP, maskSR};
staticNames = ["FullSpectrum", "iPLS-Forward", "iPLS-Reverse", "VIP (>1.0)", "SR (>1.0)"];
selStage = { ...
    [], ...
    patworks.preprocessing.IndexSelector(Features=find(maskFwd)), ...
    patworks.preprocessing.IndexSelector(Features=find(maskRev)), ...
    patworks.preprocessing.IndexSelector(Features=find(maskVIP)), ...
    patworks.preprocessing.IndexSelector(Features=find(maskSR))};
screenStages = { ...
    [{[]}, sgSweep, whittakerSweep], ...
    [{[]}, emscSweep, {patworks.preprocessing.SNV(), vsnStep}, lnormSweep], ...
    {patworks.preprocessing.MeanCenter(), patworks.preprocessing.StandardScaler()}, ...
    selStage ...
};

tStage = tic;

% This is the Diviner step
screenRes = patworks.modelSelection.screenPLS( ...
    screenStages, 1:6, XCal, yCal, Splits=splits10, ...
    Metadata=struct('XAxis', wl), MaxRatio=1.18, RMSECVTolerance=0.05, TopK=30);
timings.CombinatorialScreeningSeconds = toc(tStage);

% Map exact static-subset labels using ChoiceMatrix(:, 4)
M = screenRes.Models;
pipeSetIdx = screenRes.ChoiceMatrix(M.PipelineID, 4);
M.VarSelection = reshape(staticNames(pipeSetIdx), [], 1);
screenRes.Models = M;

% Tabularize data and display
screenThroughput = table(screenRes.NumModels, screenRes.NumPipelines, ...
    screenRes.Execution.Concurrency, timings.CombinatorialScreeningSeconds, ...
    screenRes.NumModels / timings.CombinatorialScreeningSeconds, ...
    nnz(M.IsPareto), nnz(M.InSweetSpot), ...
    'VariableNames', {'TotalModels', 'Pipelines', 'ParallelWorkers', 'Seconds', 'ModelsPerSec', 'ParetoCount', 'SweetSpotCount'});
disp(screenThroughput)
disp(sortrows(M(M.Rank <= 10, {'Rank', 'ModelID', 'Recipe', 'VarSelection', 'NumComponents', 'NumVariables', 'RMSEC', 'RMSECV', 'Ratio', 'SyxCV', 'SlopeCV'}), 'Rank'))
%%
%[text] ## 10. Overfit Ratio vs. `RMSECV`: Full Cloud & Top-100 Models Closest to the Pareto Frontier
%[text] Inspecting the full screening cloud alongside the **100 models closest to the Pareto frontier** colored by **`#LVs`**, **Variable-Selection Subset**, and **Preprocessing Family** immediately separates robust, parsimonious recipes ($\\text{Ratio} \\approx 1.04\\text{--}1.15$, $3\\text{--}5\\text{ LVs}$) from over-parameterized pipelines.
validIdx = find(M.Status == "passed" & isfinite(M.RMSECV) & isfinite(M.Ratio));
pRows = M(M.IsPareto, :);
sdX = max(eps, std(M.RMSECV(validIdx)));
sdY = max(eps, std(min(M.Ratio(validIdx), 3.0)));
distToPareto = inf(height(M), 1);
for k = 1:numel(validIdx)
    rIdx = validIdx(k);
    dx = (M.RMSECV(rIdx) - pRows.RMSECV) / sdX;
    dy = (max(1.0, M.Ratio(rIdx)) - max(1.0, pRows.Ratio)) / sdY;
    distToPareto(rIdx) = min(hypot(dx, dy));
end
[~, ord100] = mink(distToPareto, 100);
top100 = M(ord100, :);

% Make plot
tlRatio = tiledlayout(2, 2, 'TileSpacing', 'compact', 'Padding', 'compact');
axR1 = nexttile(tlRatio, 1);

% All screened models
patworks.plotting.ScreeningRatioPlot(screenRes, ColorBy="components").render( ...
    axR1, Title=sprintf("All %d Screened Models (Viridis #LVs)", screenRes.NumModels));

% Top 100 by #LVs
axR2 = nexttile(tlRatio, 2);
patworks.plotting.internal.styleAxes(axR2, Mode="scatter");
hold(axR2, 'on');
colormap(axR2, patworks.plotting.internal.colorMap('viridis'));
scatter(axR2, top100.RMSECV, top100.Ratio, 46, top100.NumComponents, 'filled', 'MarkerFaceAlpha', 0.85);
cb2 = colorbar(axR2); cb2.Label.String = "# LVs";
yline(axR2, 1.0, '--', 'Color', [0.3, 0.3, 0.3]);
yline(axR2, 1.18, '-.', 'Color', [0.8824, 0.3412, 0.3490], 'LineWidth', 1.3);
xlabel(axR2, 'RMSECV (mg)'); ylabel(axR2, 'RMSECV / RMSEC');
title(axR2, 'Top-100 Closest to Pareto (Colored by #LVs)');

% Top 100 by VarSel
axR3 = nexttile(tlRatio, 3);
patworks.plotting.internal.styleAxes(axR3, Mode="scatter");
hold(axR3, 'on');
tab10 = patworks.plotting.internal.colorMap('tab10');
[uSel, ~, gSel] = unique(top100.VarSelection, 'stable');
for g = 1:numel(uSel)
    mk = patworks.plotting.Style.CycleMarkers{mod(g - 1, 9) + 1};
    scatter(axR3, top100.RMSECV(gSel == g), top100.Ratio(gSel == g), 48, ...
        tab10(mod(g - 1, 10) + 1, :), 'filled', 'Marker', mk, 'DisplayName', char(uSel(g)));
end
yline(axR3, 1.0, '--', 'Color', [0.3, 0.3, 0.3], 'HandleVisibility', 'off');
xlabel(axR3, 'RMSECV (mg)'); ylabel(axR3, 'RMSECV / RMSEC');
title(axR3, 'Top-100 Closest to Pareto (by Variable Set)');
patworks.plotting.internal.enableInteractiveLegend(axR3, 'Location', 'northeast');

% Top 100 by preprocessing
axR4 = nexttile(tlRatio, 4);
patworks.plotting.internal.styleAxes(axR4, Mode="scatter");
hold(axR4, 'on');
prepFam = regexprep(top100.Family, '\+IndexSel$', '');
[uFam, ~, gFam] = unique(prepFam, 'stable');
for g = 1:min(8, numel(uFam))
    mk = patworks.plotting.Style.CycleMarkers{mod(g - 1, 9) + 1};
    scatter(axR4, top100.RMSECV(gFam == g), top100.Ratio(gFam == g), 48, ...
        tab10(mod(g - 1, 10) + 1, :), 'filled', 'Marker', mk, 'DisplayName', char(uFam(g)));
end
yline(axR4, 1.0, '--', 'Color', [0.3, 0.3, 0.3], 'HandleVisibility', 'off');
xlabel(axR4, 'RMSECV (mg)'); ylabel(axR4, 'RMSECV / RMSEC');
title(axR4, 'Top-100 Closest to Pareto (by Preprocessing)');
patworks.plotting.internal.enableInteractiveLegend(axR4, 'Location', 'northeast');
%%
%[text] ## 11. Selecting a Candidate (`Auto Rank-1` vs. Parsimonious `#14151`), Standalone Proof & Bootstrap (`OOB` + `JaB+`)
%[text] A screening table is a **decision-support frontier**, not a black-box winner-take-all rule. While automatic ranking picks the lowest `RMSECV` inside the `Ratio <= 1.18` sweet spot (`autoModelID`), inspecting the Pareto frontier often reveals an even simpler, more physically interpretable recipe within statistical noise—such as **`ModelID = 14151`** (`SavGol(W=27, P=1, D=1) -> VSN -> MeanCenter -> iPLS-Reverse` with **only** **`3 LVs`**!):
%[text] - **Why** **`#14151`** **is so appealing:** A wide linear first derivative (`W=27, P=1, D=1`) suppresses high-frequency detector noise without quadratic derivative amplification, `VSN` downweights noisy baseline channels automatically, and **3 latent variables** match the low-dimensional tablet chemistry (API + excipient + residual scatter).
%[text] - **Exact Standalone Recalculation (\*\*\*\*****`reconstructScreenedPipeline`**): Calling `reconstructScreenedPipeline(screenRes, chosenModelID)` rebuilds a standalone `patworks.Pipeline` from `ChoiceMatrix` and confirms machine-precision parity ($\\le 10^{-13}$) against the parallel screening engine.
%[text] - **How Bootstrapping (\*\*\*\*****`bootstrapPLS`**) Aids Selection (\*\*\*\*`OOB` **&** **`JaB+`** **Explained):** \
%[text] 1.  1. **Out-of-Bag Error (\*\*\*\*****`OOB_RMSE`**) vs. $\\pm 1.3\\text{ mg}$ **Lab Uncertainty:** Each of the $B = 200$ bootstrap draws resamples $N = 195$ calibration tablets *with replacement*, leaving $\\approx 36.8\\%$ ($\\sim 72$ tablets) completely **out-of-bag (OOB)**—unseen during `SavGol`, `VSN`, `MeanCenter`, and `PLS` fitting for that draw. Aggregating each tablet's unseen OOB predictions yields `OOBPrediction.RMSE`. Because observed assay error combines wet-chemistry reference uncertainty ($\\sigma\_{\\text{ref}} = 1.3\\text{ mg}$) and spectroscopic error ($\\text{RMSE}\_{\\text{OOB}}^2 \\approx \\sigma\_{\\text{NIR}}^2 + \\sigma\_{\\text{ref}}^2$), two candidates whose `OOB_RMSE` values sit within $\\sim 0.1\\text{--}0.2\\text{ mg}$ have indistinguishable predictive error—strongly favoring the simpler **3-LV** **`#14151`** model!
%[text] 2.  2. **Jackknife-after-Bootstrap+ (\*\*\*\*****`JaB+`**) & **`JaBCoverage`****\*\*\*\*\*\*\*\*:** Naive percentile bootstrap bands on new spectra (`QueryX`) only capture *parameter variance* ($\\text{Var}(\\hat{y}\_b)$) and ignore single-tablet noise, causing severe undercoverage. PATworks implements **Jackknife-after-Bootstrap+ (\*\*\*\*****`JaB+`**, Kim, Xu & Barber 2020): for every calibration tablet $i$, it reuses the bootstrap draws where tablet $i$ was OOB to pair the leave-$i$-out query prediction $\\hat{\\mu}\_{-i}(x\_{\\text{new}})$ with tablet $i$'s own OOB residual $|y\_i - \\hat{\\mu}\_{-i}(x\_i)|$. **`JaBCoverage`** is the empirical percentage of unseen test tablets whose true reference assay lands inside the nominal $95\\%$ `[Lower, Upper]` `JaB+` prediction interval: values near $93\\%\\text{--}97\\%$ with a tight half-width ($\\approx 1.96 \\times \\text{RMSEP}$) prove our uncertainty bounds are **honestly calibrated** on new tablets! \
% Identify the automatic Rank-1 sweet-spot model (<= 5 LVs) for comparison
sweet5 = M(M.InSweetSpot & M.NumComponents <= 5, :);
if isempty(sweet5)
    sweet5 = M(M.Status == "passed" & M.NumComponents <= 5, :);
end
[~, bestPos] = min(sweet5.Rank);
autoModelID = sweet5.ModelID(bestPos);

% Explicitly select parsimonious 3-LV Model #14151 (swap to any ModelID in M to inspect another recipe)
chosenModelID = 14151;
compareIDs = unique([autoModelID; chosenModelID], 'stable');
disp(M(ismember(M.ModelID, compareIDs), ...
    {'Rank', 'ModelID', 'Recipe', 'VarSelection', 'NumComponents', 'NumVariables', 'RMSEC', 'RMSECV', 'Ratio', 'SyxCV', 'SlopeCV'}))

tStage = tic;

% Reconstruct chosenModelID from scratch and prove exact standalone parity vs. screenPLS
chosenRow = M(M.ModelID == chosenModelID, :);
rebuiltTemplate = patworks.modelSelection.reconstructScreenedPipeline(screenRes, chosenModelID);
rebuiltFitted   = rebuiltTemplate.fit(XCal, yCal, Metadata=struct('XAxis', wl));
rebuiltCV = patworks.modelSelection.crossValidate( ...
    rebuiltTemplate, XCal, yCal, Splits=splits10, Scoring="rmse", ...
    Aggregation="pooled", Metadata=struct('XAxis', wl), NJobs=1);

exactRMSEC  = patworks.metrics.rmse(yCal, rebuiltFitted.predict(XCal, Metadata=struct('XAxis', wl)));
exactRMSECV = rebuiltCV.PooledScore;

recalcParity = table(chosenModelID, chosenRow.Recipe, chosenRow.VarSelection, chosenRow.NumComponents, ...
    chosenRow.RMSEC, exactRMSEC, abs(chosenRow.RMSEC - exactRMSEC), ...
    chosenRow.RMSECV, exactRMSECV, abs(chosenRow.RMSECV - exactRMSECV), ...
    'VariableNames', {'ModelID', 'Recipe', 'VarSet', 'LVs', 'ScreenRMSEC', 'ExactRMSEC', 'AbsDiffRMSEC', 'ScreenRMSECV', 'ExactRMSECV', 'AbsDiffRMSECV'});
disp(recalcParity)

% Run 200-draw bootstrapPLS (OOB + JaB+ intervals on 40 unseen test tablets) on BOTH candidates
querySlice = 1:40;
bootChosen = patworks.modelSelection.bootstrapPLS( ...
    rebuiltTemplate, XCal, yCal, NumBootstraps=200, Method="percentile", ...
    QueryX=XTest(querySlice, :), Metadata=struct('XAxis', wl), RandomState=2026);

autoTemplate = patworks.modelSelection.reconstructScreenedPipeline(screenRes, autoModelID);
bootAuto = patworks.modelSelection.bootstrapPLS( ...
    autoTemplate, XCal, yCal, NumBootstraps=200, Method="percentile", ...
    QueryX=XTest(querySlice, :), Metadata=struct('XAxis', wl), RandomState=2026);
bootRes = bootChosen;

timings.RecalcAndBootstrapSeconds = toc(tStage);

% Compare OOB_RMSE, Net NIR SD (deconvolved from +/- 1.3 mg lab uncertainty), JaB+ Half-Width & Empirical 95% Coverage
summarizeBoot = @(id, bRes) table( ...
    id, M.NumComponents(M.ModelID == id), M.Recipe(M.ModelID == id), ...
    bRes.OOBPrediction.RMSE, refSigma, sqrt(max(0, bRes.OOBPrediction.RMSE^2 - refSigma^2)), ...
    median(0.5 * (bRes.QueryPrediction.Upper - bRes.QueryPrediction.Lower)), ...
    100 * mean(yTest(querySlice) >= bRes.QueryPrediction.Lower & yTest(querySlice) <= bRes.QueryPrediction.Upper), ...
    'VariableNames', {'ModelID', 'LVs', 'Recipe', 'OOB_RMSE_mg', 'LabRefSigma_mg', 'NetNIR_SD_mg', 'MedianJaBHalfWidth_mg', 'JaB95Coverage_Pct'});
bootComparison = [summarizeBoot(autoModelID, bootAuto); summarizeBoot(chosenModelID, bootChosen)];
disp(bootComparison)

% Plot regression-vector 95% bootstrap confidence band for chosenModelID (#14151)
figBoot = patworks.plotting.plotBootstrapCI(bootChosen, 'reg', 1, Style="band", BandType="pointwise");
%%
%[text] ## 11b. Visualizing Out-of-Bag Calibration Parity & `JaB+` 95% Predictive Coverage on Unseen Tablets
%[text] Plotting the out-of-bag calibration predictions alongside the sorted `JaB+` 95% prediction intervals on the 40 unseen query tablets makes both bootstrap diagnostics concrete: out-of-bag predictions track the 1:1 assay line without resubstitution optimism, and roughly $90\\%\\text{--}95\\%$ of true reference assays fall inside the `JaB+` error bars!
[figJaB, axJaBSeed] = patworks.plotting.setupFigure(FigSize=[11.4, 5.0]);
delete(axJaBSeed);
tlJaB = tiledlayout(figJaB, 1, 2, 'TileSpacing', 'compact', 'Padding', 'compact');

axOOB = nexttile(tlJaB, 1);
patworks.plotting.PredictedVsActualPlot(yCal, bootChosen.OOBPrediction.Mean, ...
    Label="OOB", NumComponents=chosenRow.NumComponents, Units="mg").render( ...
    axOOB, Title=sprintf("Model #%d Out-of-Bag Parity (200 Draws)", chosenModelID));
legend(axOOB, 'Location', 'northwest');

axJaB = nexttile(tlJaB, 2);
patworks.plotting.internal.styleAxes(axJaB, Mode="scatter");
hold(axJaB, 'on');
[ySorted, ordQ] = sort(yTest(querySlice));
qNom = bootChosen.QueryPrediction.Nominal(ordQ);
qLo  = bootChosen.QueryPrediction.Lower(ordQ);
qHi  = bootChosen.QueryPrediction.Upper(ordQ);
insideMask = ySorted >= qLo & ySorted <= qHi;
idxVec = (1:numel(querySlice)).';

errorbar(axJaB, idxVec, qNom, qNom - qLo, qHi - qNom, 'o', ...
    'Color', [0.31, 0.47, 0.65], 'MarkerFaceColor', [0.31, 0.47, 0.65], 'MarkerSize', 4.5, ...
    'CapSize', 3, 'LineWidth', 1.0, 'DisplayName', 'JaB+ 95% Interval');
scatter(axJaB, idxVec(insideMask), ySorted(insideMask), 36, [0.35, 0.63, 0.31], 'filled', ...
    'DisplayName', sprintf('Inside 95%% JaB+ (%d/%d)', nnz(insideMask), numel(insideMask)));
if any(~insideMask)
    scatter(axJaB, idxVec(~insideMask), ySorted(~insideMask), 52, [0.8824, 0.3412, 0.3490], 'filled', 'Marker', 'd', ...
        'DisplayName', sprintf('Outside 95%% JaB+ (%d/%d)', nnz(~insideMask), numel(insideMask)));
end
xlabel(axJaB, 'Unseen Test Tablets (Sorted by Reference Assay)');
ylabel(axJaB, 'API Assay (mg)');
title(axJaB, sprintf('Model #%d JaB+ Intervals (%.1f%% Cov., \\pm%.2f mg)', ...
    chosenModelID, 100 * mean(insideMask), median(0.5 * (qHi - qLo))));
patworks.plotting.internal.enableInteractiveLegend(axJaB, 'Location', 'northwest');
%%
%[text] ## 12. Final External Validation on All 460 Primary Test Tablets & True `RMSEP` Ratio-Plot Overlay!
%[text] Now apply our selected `#14151` model—**and all screened models**—to the **460 untouched external test tablets (`XTest`, `yTest`)** on Primary Instrument 1, then color the Barry Wise / Diviner `(RMSECV, RMSECV / RMSEC)` ratio plot by **true external** **`RMSEP`**! Notice how the dark-blue/teal low-`RMSEP` region on the 460 external tablets lands squarely inside the lower-left calibration sweet spot (`RMSECV` low and `Ratio <= 1.18`), proving empirically why the overfit ratio and parsimonious LV selection protect against variable-selection optimism.
tStage = tic;

% Predict on the 460 external test tablets on Primary Instrument 1
testPred1 = rebuiltFitted.predict(XTest, Metadata=struct('XAxis', wl));
primaryStats = patworks.metrics.regressionStatistics( ...
    [yCal; yTest], [rebuiltFitted.predict(XCal, Metadata=struct('XAxis', wl)); testPred1], ...
    Cohorts=[repmat("1. Calibration (195)", numel(yCal), 1); repmat("2. External Test Primary Inst 1 (460)", numel(yTest), 1)], ...
    ResponseNames="Tablet Assay (mg)");
disp(primaryStats.Summary(:, {'Cohort', 'N', 'RMSE', 'SEP', 'Syx', 'Bias', 'Slope', 'R2'}))

% Evaluate true 460-tablet RMSEP across every screened pipeline & LV in parallel
nPipesAll = screenRes.NumPipelines;
cXCal = patworks.internal.poolConstant(XCal, screenRes.Execution);
cyCal = patworks.internal.poolConstant(yCal, screenRes.Execution);
cXTest = patworks.internal.poolConstant(XTest, screenRes.Execution);
cyTest = patworks.internal.poolConstant(yTest, screenRes.Execution);
cChoice = patworks.internal.poolConstant(screenRes.ChoiceMatrix, screenRes.Execution);
stageCellsLocal = screenRes.StageCells;
compVec = screenRes.Components;
rmsepByPipe = cell(nPipesAll, 1);

parfor (pIdx = 1:nPipesAll, screenRes.Execution.Concurrency)
    ch = cChoice.Value(pIdx, :);
    pSteps = cell(1, 0);
    for s = 1:numel(stageCellsLocal)
        st = stageCellsLocal{s}{ch(s)};
        if ~isempty(st)
            pSteps{end + 1} = st;
        end
    end
    rmsepVec = nan(numel(compVec), 1);
    try
        if isempty(pSteps)
            trX = cXCal.Value;
            teX = cXTest.Value;
        else
            pref = patworks.Pipeline(pSteps).fit(cXCal.Value, cyCal.Value);
            trX = pref.transform(cXCal.Value);
            teX = pref.transform(cXTest.Value);
        end
        maxC = min(max(compVec), min(size(trX)));
        if maxC >= 1
            plsFit = patworks.regression.PLS(NumComponents=maxC, Scale=false).fit(trX, cyCal.Value);
            predPath = double(plsFit.predictAllComponents(teX));
            for cIdx = 1:numel(compVec)
                lv = compVec(cIdx);
                if lv <= maxC
                    err = reshape(predPath(lv, :, 1), [], 1) - cyTest.Value;
                    rmsepVec(cIdx) = sqrt(mean(err.^2));
                end
            end
        end
    catch
    end
    rmsepByPipe{pIdx} = rmsepVec;
end
allRMSEP = vertcat(rmsepByPipe{:});
timings.External460SweepSeconds = toc(tStage);

% Overlay true 460-tablet RMSEP onto the calibration Overfit Ratio vs. RMSECV landscape
tlFinal = tiledlayout(1, 2, 'TileSpacing', 'compact', 'Padding', 'compact');
axF1 = nexttile(tlFinal, 1);
patworks.plotting.internal.styleAxes(axF1, Mode="scatter");
hold(axF1, 'on');
finMask = M.Status == "passed" & isfinite(M.RMSECV) & isfinite(M.Ratio) & isfinite(allRMSEP);
sortedRMSEP = sort(allRMSEP(finMask));
p90Cap = sortedRMSEP(max(1, round(0.90 * numel(sortedRMSEP))));
capRMSEP = min(allRMSEP(finMask), p90Cap);
colormap(axF1, patworks.plotting.internal.colorMap('viridis'));
scatter(axF1, M.RMSECV(finMask), M.Ratio(finMask), 30, capRMSEP, 'filled', 'MarkerFaceAlpha', 0.76);
cbF = colorbar(axF1); cbF.Label.String = "True 460-Tablet RMSEP (mg, capped at P90)";
yline(axF1, 1.0, '--', 'Color', [0.3, 0.3, 0.3], 'HandleVisibility', 'off');
yline(axF1, 1.18, '-.', 'Color', [0.8824, 0.3412, 0.3490], 'LineWidth', 1.4, 'DisplayName', 'MaxRatio = 1.18');
scatter(axF1, chosenRow.RMSECV, chosenRow.Ratio, 135, [0.8824, 0.3412, 0.3490], 'filled', ...
    'Marker', 'p', 'MarkerEdgeColor', 'k', ...
    'DisplayName', sprintf('Selected #%d (RMSEP=%.2f mg)', chosenModelID, allRMSEP(chosenModelID)));
ylim(axF1, [0.88, 2.2]);
xlabel(axF1, 'Calibration RMSECV (mg)');
ylabel(axF1, 'Overfit Ratio (RMSECV / RMSEC)');
title(axF1, sprintf('All %d Screened Models Colored by True 460-Tablet RMSEP!', nnz(finMask)));
patworks.plotting.internal.enableInteractiveLegend(axF1, 'Location', 'northeast');

axF2 = nexttile(tlFinal, 2);
patworks.plotting.PredictedVsActualPlot(yTest, testPred1, ...
    ColorBy=abs(testPred1 - yTest), ColorbarLabel="|Error| (mg)", ...
    NumComponents=chosenRow.NumComponents, CVRMSE=chosenRow.RMSECV, Units="mg").render( ...
    axF2, Title=sprintf("Selected Model #%d on 460 Primary Tablets (RMSEP=%.2f mg)", ...
        chosenModelID, allRMSEP(chosenModelID)));
%%
%[text] ## 13. Cross-Instrument Calibration Transfer (`Primary Instrument 1` $\\rightarrow$ `Secondary Instrument 2` on 460 Test Tablets)
%[text] Finally, we test cross-instrument transfer from **Primary** **`Instrument 1`** to **Secondary** **`Instrument 2`** (`XTest2`, 460 tablets) using only the **40 paired transfer standards** (`TransferStandards.Primary` & `TransferStandards.Secondary`, keeping those 40 rows excluded from primary calibration `1:155` so transfer evaluation is strictly leakage-free):
%[text] - Notice first how **naive** **`MeanCenter + PLS`** collapses on `Secondary Instrument 2` (`RMSEP = 8.99 mg`, `Bias = -6.16 mg`, `Slope = 0.830`) because of baseline and photometric drift between the two Foss Multitab units, and how **`SpectralSpaceTransform`** (`SST`) slashes that error by **`-38%`** (`5.55 mg`).
%[text] - Even more remarkably, our **screened** **`#14151`** (`SavGol + VSN + MeanCenter + iPLS-Reverse`, `3 LVs`) **pipeline** is already intrinsically scatter- and baseline-invariant on `Secondary Instrument 2`, and pairing it with **`SpectralSpaceTransform(NumComponents=4)`** aligns both bias and unit slope cleanly across all 460 secondary-instrument tablets! \
tStage = tic;

% Fit primary calibrations strictly on rows 1:155 (excluding the 40 transfer standards)
primaryRows = (1:155).';
naivePrimary = patworks.Pipeline({ ...
    patworks.preprocessing.MeanCenter(), ...
    patworks.regression.PLS(NumComponents=5, Scale=false)}).fit(XCal(primaryRows, :), yCal(primaryRows));
screenedPrimary = rebuiltTemplate.fit(XCal(primaryRows, :), yCal(primaryRows), Metadata=struct('XAxis', wl));

% Fit Secondary -> Primary spectral transfer maps using only the 40 paired transfer standards
sstRaw = patworks.adaptation.SpectralSpaceTransform( ...
    NumComponents=2).fit(stdSecondary, Metadata=struct('XSource', stdPrimary));
sstScreened = patworks.adaptation.SpectralSpaceTransform( ...
    NumComponents=4).fit(stdSecondary, Metadata=struct('XSource', stdPrimary));
instDiff = stdSecondary - stdPrimary;
epoScreened = patworks.Pipeline([{patworks.preprocessing.EPO(NumComponents=2)}, rebuiltTemplate.Steps]).fit( ...
    XCal(primaryRows, :), yCal(primaryRows), Metadata=struct('XAxis', wl, 'XExternal', instDiff));

% Evaluate predictions across Primary Instrument 1 and Secondary Instrument 2
predNaive1   = naivePrimary.predict(XTest);
predNaive2   = naivePrimary.predict(XTest2);
predNaiveSST = naivePrimary.predict(sstRaw.transform(XTest2));
predScr1     = screenedPrimary.predict(XTest, Metadata=struct('XAxis', wl));
predScr2     = screenedPrimary.predict(XTest2, Metadata=struct('XAxis', wl));
predScrSST   = screenedPrimary.predict(sstScreened.transform(XTest2), Metadata=struct('XAxis', wl));
predScrEPO   = epoScreened.predict(XTest2, Metadata=struct('XAxis', wl));

timings.CalibrationTransferSeconds = toc(tStage);
timings.TotalWalkthroughSeconds = toc(workflowClock);

transferStats = patworks.metrics.regressionStatistics( ...
    repmat(yTest, 7, 1), ...
    [predNaive1; predNaive2; predNaiveSST; predScr1; predScr2; predScrSST; predScrEPO], ...
    Cohorts=[ ...
        repmat("1. Naive MC+PLS -> Primary Inst 1 (460)", 460, 1); ...
        repmat("2. Naive MC+PLS -> Secondary Inst 2 Raw (460)", 460, 1); ...
        repmat("3. Naive MC+PLS -> Secondary Inst 2 + SST(2)", 460, 1); ...
        repmat("4. Selected #14151 -> Primary Inst 1 (460)", 460, 1); ...
        repmat("5. Selected #14151 -> Secondary Inst 2 Direct", 460, 1); ...
        repmat("6. Selected #14151 -> Secondary Inst 2 + SST(4)", 460, 1); ...
        repmat("7. Selected #14151 -> Secondary Inst 2 + EPO(2)", 460, 1)], ...
    ResponseNames="Assay (mg)");
disp(transferStats.Summary(:, {'Cohort', 'N', 'RMSE', 'SEP', 'Syx', 'Bias', 'Slope', 'R2'}))

% Plot Secondary Instrument 2 parity before/after transfer and RMSEP summary bar chart
tlTrans = tiledlayout(1, 2, 'TileSpacing', 'compact', 'Padding', 'compact');
axT1 = nexttile(tlTrans, 1);
patworks.plotting.PredictedVsActualPlot(yTest, predNaive2, ...
    Label="Naive Inst 2 (Uncorrected)", Color="#E15759", Marker="s", Units="mg").render(axT1);
patworks.plotting.PredictedVsActualPlot(yTest, predScrSST, ...
    Label="Selected #14151 + SST(4) Inst 2", Color="#59A14F", Marker="^", ...
    AddIdealLine=false, ShowMetrics=true, Units="mg").render( ...
    axT1, Title="Calibration Transfer on 460 Secondary-Instrument Tablets");
legend(axT1, 'Location', 'northwest');

axT2 = nexttile(tlTrans, 2);
patworks.plotting.internal.styleAxes(axT2, Mode="bar");
barVals = transferStats.Summary.RMSE;
barLabels = ["Naive P1", "Naive S2", "Naive+SST", "#14151 P1", "#14151 S2", "#14151+SST", "#14151+EPO"];
bHandle = bar(axT2, categorical(barLabels, barLabels), barVals, 0.62, 'FaceColor', 'flat');
bColors = [0.62, 0.68, 0.75; 0.8824, 0.3412, 0.3490; 0.9490, 0.5569, 0.1686; ...
           0.3059, 0.4745, 0.6549; 0.4627, 0.7176, 0.6980; 0.3490, 0.6314, 0.3098; 0.6902, 0.4784, 0.6314];
bHandle.CData = bColors;
ylabel(axT2, '460-Tablet External RMSEP (mg)');
title(axT2, 'Cross-Instrument RMSEP (Primary 1 vs. Secondary 2)');
%%
%[text] ## 14. Complete Stage-by-Stage Execution Timing Log
%[text] Every step from data loading and exploratory decomposition through multi-algorithm variable selection, combinatorial screening, bootstrap confidence intervals, 460-tablet external validation, and five-method cross-instrument calibration transfer is summarized below:
timingNames = fieldnames(timings);
timingVals = cellfun(@(f) timings.(f), timingNames);
timingReport = table(string(timingNames), timingVals, ...
    'VariableNames', {'WorkflowStage', 'ElapsedSeconds'});
disp(timingReport)

%[appendix]{"version":"1.0"}
%---
%[metadata:view]
%   data: {"layout":"inline"}
%---
