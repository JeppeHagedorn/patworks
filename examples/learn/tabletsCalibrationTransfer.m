%[text] # Tablet calibration transfer: which method, and how many standards?
%[text] An NIR assay for the active ingredient (API) of intact tablets is calibrated on instrument 1 and must now run on instrument 2. The same tablet gives a slightly different spectrum on the second instrument, and a model that has never seen instrument 2 pays for that in prediction error. Forty tablets were measured on both instruments as *transfer standards*. This sheet asks which transfer method makes the best use of them, and how many of them it really needs.
%[text] Two families of methods are compared. **Mapping** methods (DS, PDS, double-window PDS, SST, CCA) learn how to turn an instrument-2 spectrum into the instrument-1 spectrum of the same tablet, so the instrument-1 model is used unchanged. **Projection** methods (TOP, EPO) learn the directions in which the instruments disagree and remove them from every spectrum, so a model refitted on projected spectra cannot use them. Data: the public IDRC 2002 tablet shootout (Foss NIRSystems Multitab spectra, 600–1898 nm, distributed via Eigenvector Research).
%[text:tableOfContents]{"heading":"Outline"}
%%
%[text] ## 1. Give every tablet one role
%[text] `patworks.datasets.load("tablets")` holds 195 calibration tablets measured on instrument 1, 460 test tablets measured on both instruments, and the 40 transfer standards on both instruments. The standards are 40 of the calibration tablets. To keep the roles disjoint the primary model is calibrated on the other 155, so every tablet is either calibration, standard or test, never two of them. (Keeping the standards in the calibration would not leak test information, but it would blur what the standards contribute.)
d = patworks.datasets.load("tablets");
cal = d.role("calibration");
standards = d.role("transfer");
std1 = standards.where("Instrument", 1);
std2 = standards.where("Instrument", 2);
test1 = d.role("test").where("Instrument", 1);
test2 = d.role("test").where("Instrument", 2);

isStandard = ismember(cal.SampleID, std1.SampleID);
primaryCal = cal.rows(~isStandard);
fprintf("Primary calibration %d tablets, standards %d pairs, test %d tablets per instrument\n", ...
    primaryCal.NumSamples, std1.NumSamples, test2.NumSamples);
fprintf("API range: standards %.1f-%.1f mg, test tablets %.1f-%.1f mg\n", ...
    min(std1.Y), max(std1.Y), min(test2.Y), max(test2.Y));
%[text] Note the second line: the standards cover a much narrower API range than the test tablets. That will matter in section 6.
%%
%[text] ## 2. The primary model and what instrument 2 costs
%[text] The primary model is a first-derivative Savitzky-Golay filter, SNV and mean centring followed by a five-component PLS model, fitted on the 155 instrument-1 tablets. The number of components is fixed to keep the sheet about transfer (a cross-validation on the calibration set, as in the tablets walkthrough, supports four to six). The model is fitted once; mapping methods never refit it.
template = patworks.Pipeline({ ...
    patworks.preprocessing.SavGol(Window=15, PolyOrder=2, Derivative=1), ...
    patworks.preprocessing.SNV(), patworks.preprocessing.MeanCenter(), ...
    patworks.regression.PLS(NumComponents=5, Scale=false)});
primaryModel = fit(template, primaryCal);

rmsep1 = patworks.metrics.rmse(test1.Y, predict(primaryModel, test1));
rmsep2 = patworks.metrics.rmse(test2.Y, predict(primaryModel, test2));
fprintf("RMSEP on the 460 test tablets: instrument 1 %.2f mg, instrument 2 %.2f mg\n", rmsep1, rmsep2);
%[text] The instrument-1 error is the target: no transfer can make instrument 2 better than the instrument the model was built on. Compare both with the $\\pm$1.3 mg precision of the reference assay.
%%
%[text] ## 3. How do the instruments differ?
%[text] The transfer plot shows the mean difference instrument 2 $-$ instrument 1 over the 40 standards, with a $\\pm$1 SD band. A difference that is constant along the axis is removed by the derivative and SNV; a difference that changes shape along the axis, or from tablet to tablet (a wide band), is what reaches the model.
before = patworks.plot.transfer(std1, std2, Names=["instrument 1" "instrument 2"], ...
    Title="Transfer standards: instrument 2 minus instrument 1");
%%
%[text] ## 4. Six ways to map instrument 2 onto instrument 1
%[text] Every mapping method is fitted on the instrument-2 standards, with the instrument-1 spectra of the same tablets in `Metadata.XSource`, row for row. The settings are fixed in advance, not tuned on the test set:
%[text] - **DS** (direct standardization): one global linear map from all 650 instrument-2 channels to each instrument-1 channel. With 40 standards it is the minimum-norm solution.
%[text] - **PDS** (piecewise DS): each instrument-1 channel is predicted from a window of $\\pm$3 neighbouring instrument-2 channels by a two-component local PLS model, plus an additive background term.
%[text] - **DW-PDS** (double-window PDS): as PDS, but each local model is fitted on the standards pooled over 5 neighbouring channels, which gives it five times more rows.
%[text] - **PDS, no background**: as PDS, but each local map goes through the origin (`BackgroundCorrection=false`).
%[text] - **SST** (spectral space transform): the standards of both instruments share a four-component latent space; the map corrects only the part of a spectrum that lies in it.
%[text] - **CCA** (canonical correlation transfer): ten principal components per instrument, linked by their canonical correlations.
paired = struct('XSource', std1.X);
mapTemplates = {patworks.adaptation.DirectStandardization(), ...
    patworks.adaptation.PiecewiseDirectStandardization(WindowLength=3, NumComponents=2), ...
    patworks.adaptation.PiecewiseDirectStandardization(WindowLength=3, NumComponents=2, PoolingWindow=5), ...
    patworks.adaptation.PiecewiseDirectStandardization(WindowLength=3, NumComponents=2, BackgroundCorrection=false), ...
    patworks.adaptation.SpectralSpaceTransform(NumComponents=4), ...
    patworks.adaptation.CanonicalCorrelationTransfer(NumComponents=10)};
mapNames = ["DS", "PDS", "DW-PDS", "PDS, no background", "SST", "CCA"];

maps = cell(size(mapTemplates));
mapPredictions = zeros(test2.NumSamples, numel(maps));
for k = 1:numel(maps)
    maps{k} = fit(mapTemplates{k}, std2, Metadata=paired);
    mapPredictions(:, k) = predict(primaryModel, transform(maps{k}, test2));
end
%%
%[text] ## 5. Two ways to make the model blind to the instrument
%[text] Projection methods do not map one instrument onto the other. They estimate a few spectral directions of instrument difference and remove them from *every* spectrum, from either instrument, so the model must be refitted on projected calibration spectra.
%[text] - **TOP** (transfer by orthogonal projection) with `Basis="differences"` takes the paired differences of the standards as they are. Their mean, a systematic offset between the instruments, is part of what it removes. (The default, `Basis="means"`, is Andrew and Fearn's original: it removes only the direction between the two instruments' mean spectra.)
%[text] - **EPO** (external parameter orthogonalization) is given the same differences but centres them, so it removes how the instrument difference *varies* from tablet to tablet, not its mean.
%[text] Both remove three directions. The projection is fitted on the standards only; the model is then refitted on the 155 projected calibration tablets.
top = fit(patworks.adaptation.TransferOrthogonalProjection(Basis="differences", NumComponents=3), std2, Metadata=paired);
topModel = fit(template, transform(top, primaryCal));
topPrediction = predict(topModel, transform(top, test2));

epo = fit(patworks.preprocessing.EPO(NumComponents=3), primaryCal.X, ...
    Metadata=struct('XExternal', std2.X - std1.X));
epoModel = fit(template, transform(epo, primaryCal));
epoPrediction = predict(epoModel, transform(epo, test2));
%%
%[text] ## 6. Which method transfers the model best?
%[text] All rows predict the same 460 test tablets and are scored against the same reference values. The first row is the primary model on its own instrument, the second the uncorrected model on instrument 2. Read three columns: RMSEP is the total error, bias the systematic part, and a slope below 1 means the predictions are compressed towards the mean, so the method has lost part of the API signal.
scenarios = ["Instrument 1 (reference)", "Instrument 2, no correction", mapNames, "TOP", "EPO"];
predictions = [predict(primaryModel, test1), predict(primaryModel, test2), mapPredictions, ...
    topPrediction, epoPrediction];
statistics = patworks.metrics.regressionStatistics(repmat(test2.Y, numel(scenarios), 1), ...
    predictions(:), Cohorts=repelem(scenarios(:), test2.NumSamples));
performance = renamevars(statistics.Summary(:, ["Cohort", "RMSE", "Bias", "Slope"]), "Cohort", "Method")
%[text] Look first at DS and CCA. Both rebuild every instrument-2 spectrum from the standards (DS from their span, CCA from their leading principal components). The standards cover only about 188–200 mg of API, so the API variation of a 150 or 240 mg test tablet is largely lost on the way: the slope collapses and the error explodes. Standards must span the calibration range for these methods. PDS, SST and the projections work on *differences* between the instruments, which do not depend on the API, and survive the narrow range.
mapRMSEP = performance.RMSE(2 + (1:numel(maps)));
[~, best] = min(mapRMSEP);
bestName = mapNames(best);
bestTest2 = transform(maps{best}, test2);
fprintf("Best map on the test tablets: %s (RMSEP %.2f mg)\n", bestName, mapRMSEP(best));
%[text] The transfer plot of the best map on the test tablets, which no map has seen, shows how much of the spectral difference it removed. A closer spectral match is a means, not the goal: compare the reduction on the card with the change in RMSEP above.
after = patworks.plot.transfer(test1, test2, bestTest2, Names=["instrument 1" "instrument 2"], ...
    Title="Test tablets before and after " + bestName);
%[text] The predicted-versus-reference plot shows what the map did to the predictions: look for the uncorrected points sitting off the 1:1 line and for the corrected ones closing in on it.
agreement = patworks.plot.predicted(primaryModel, test2, test2, ...
    Predictions={[], predictions(:, 2 + best)}, ...
    Names=["instrument 2, no correction", "instrument 2 + " + bestName], ...
    Title="Instrument 2 test tablets");
%%
%[text] ## 7. How many standards are needed?
%[text] Standards cost time on both instruments, so the practical question is how few will do. Kennard-Stone selection (`patworks.modelSelection.selectSamples`) picks 5, 10, 20 and 40 standards that cover the instrument-1 spectra of the standards as evenly as possible; each subset contains the smaller ones. PDS, DW-PDS, SST and TOP are refitted on each subset with the settings above and scored on the same test tablets.
counts = [5; 10; 20; 40];
curve = zeros(numel(counts), 4);
for k = 1:numel(counts)
    picked = patworks.modelSelection.selectSamples(std1.X, counts(k));
    few1 = std1.rows(picked);
    few2 = std2.rows(picked);
    pairs = struct('XSource', few1.X);

    pds = fit(mapTemplates{2}, few2, Metadata=pairs);
    dwpds = fit(mapTemplates{3}, few2, Metadata=pairs);
    sst = fit(mapTemplates{5}, few2, Metadata=pairs);
    topFew = fit(patworks.adaptation.TransferOrthogonalProjection(Basis="differences", NumComponents=3), few2, Metadata=pairs);
    topFewModel = fit(template, transform(topFew, primaryCal));

    curve(k, 1) = patworks.metrics.rmse(test2.Y, predict(primaryModel, transform(pds, test2)));
    curve(k, 2) = patworks.metrics.rmse(test2.Y, predict(primaryModel, transform(dwpds, test2)));
    curve(k, 3) = patworks.metrics.rmse(test2.Y, predict(primaryModel, transform(sst, test2)));
    curve(k, 4) = patworks.metrics.rmse(test2.Y, predict(topFewModel, transform(topFew, test2)));
end
standardsNeeded = table(counts, curve(:, 1), curve(:, 2), curve(:, 3), curve(:, 4), ...
    'VariableNames', ["Standards", "PDS", "DW_PDS", "SST", "TOP"])
%[text] Read each column from the top. A method that needs many standards starts high and falls; one that is content with few is flat. With very few standards each local PDS model is fitted on a handful of rows and can do worse than no correction at all (compare with the uncorrected RMSEP in section 2); pooling neighbouring channels is exactly what DW-PDS adds to stabilize it. A global method with few parameters, such as SST, needs fewer standards still, provided the instrument difference really is low-dimensional.
%%
%[text] ## 8. What this does and does not show
%[text] - All numbers come from one test set of 460 tablets. RMSEP values that differ by less than about 0.2 mg (roughly 3 % of their size) are ties.
%[text] - The best map was chosen by its test RMSEP, so its number is slightly optimistic. In a real method, choose the method and its settings on the standards (for example by leave-one-standard-out) and keep the test tablets for the final check.
%[text] - The settings (window, components, number of projected directions) were fixed in advance; other settings change the ranking.
%[text] - The poor DS and CCA results are a property of these standards (narrow API range), not of the methods in general.
%[text] - To deploy a mapping method keep the fitted map and the unchanged primary model; to deploy a projection method keep the fitted projection and the refitted model, and project every new spectrum from either instrument.
learnResult = struct('Name', "tabletsCalibrationTransfer", 'Status', "passed", ...
    'Metrics', struct('CalibrationRows', primaryCal.NumSamples, 'StandardRows', std1.NumSamples, ...
        'TestRows', test2.NumSamples, 'PLSComponents', 5, ...
        'Instrument1RMSEP', performance.RMSE(1), 'UncorrectedRMSEP', performance.RMSE(2), ...
        'DSRMSEP', performance.RMSE(3), 'PDSRMSEP', performance.RMSE(4), ...
        'DWPDSRMSEP', performance.RMSE(5), 'PDSNoBackgroundRMSEP', performance.RMSE(6), ...
        'SSTRMSEP', performance.RMSE(7), 'CCARMSEP', performance.RMSE(8), ...
        'TOPRMSEP', performance.RMSE(9), 'EPORMSEP', performance.RMSE(10), ...
        'BestMap', bestName, 'BestMapRMSEP', mapRMSEP(best), ...
        'SpectralRMSBefore', after.Info.RMSBefore, 'SpectralRMSAfter', after.Info.RMSAfter, ...
        'PDSRMSEP5Standards', curve(1, 1), 'DWPDSRMSEP5Standards', curve(1, 2), ...
        'SSTRMSEP5Standards', curve(1, 3), 'TOPRMSEP5Standards', curve(1, 4)), ...
    'Figures', [before.Figure, after.Figure, agreement.Figure]);
%%
%[text] ## Recap
%[text] - Mapping methods (DS, PDS, SST, CCA) turn second-instrument spectra into first-instrument spectra and keep the primary model unchanged; projection methods (TOP, EPO) remove instrument directions and require a refitted model.
%[text] - Methods that rebuild spectra from the standards, such as DS and CCA, need standards that span the calibration range; methods that work on instrument differences tolerate a narrow range.
%[text] - With few standards each local PDS model rests on a handful of rows; DW-PDS pools neighbouring channels to stabilise it, and a low-parameter method such as SST needs fewer standards if the instrument difference is low-dimensional.
%[text] - Judge a transfer by RMSEP, bias and slope on test samples, with the primary instrument's own error as the target, and choose the method and its settings on the standards, not by test RMSEP.
%%
%[text] ## Try this
%[text] - Choose the PDS window without the test set: for `WindowLength` 1 to 8, leave one standard out, fit PDS on the other 39 and measure the RMS spectral difference of the left-out standard.
%[text] - Score the TOP and EPO models on instrument 1 (`predict(topModel, transform(top, test1))`): what does removing the instrument directions cost on the original instrument?
%[text] - Replace the Kennard-Stone subsets by random ones (`randperm(RandStream("twister", Seed=1), 40, 10)`) and see how much the 10-standard result depends on which tablets are chosen.

%[appendix]{"version":"1.0"}
%---
%[metadata:view]
%   data: {"layout":"inline"}
%---
