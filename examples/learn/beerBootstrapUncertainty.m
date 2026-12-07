%[text] # Beer: bootstrap confidence bands and prediction intervals
%[text] How sure is a PLS model about itself? The bootstrap answers by refitting the whole pipeline on many resampled versions of the calibration set and watching what moves. This sheet asks three questions with it: which wavelengths carry the prediction beyond resampling noise, does the answer depend on *what* we resample, and how wide should a prediction interval for a new beer be?
%[text] Data: 40 calibration and 20 test beers, Vis-NIR spectra 400–2250 nm, original extract in % Plato (Nørgaard et al., Appl. Spectrosc. 2000; credited to Lars Nørgaard and coauthors). Every refit below is serial (`NJobs=1`) and seeded, so the numbers repeat exactly.
%[text:tableOfContents]{"heading":"Outline"}
%%
%[text] ## 1. Load the beers and fix the model
%[text] The bootstrap quantifies the uncertainty of *one* model specification, so the specification is settled first: Savitzky-Golay smoothing, mean centring and PLS, with the number of LVs chosen by five-fold cross-validation on the calibration beers. The test beers are not used until section 4.
d = patworks.datasets.load("beer");
cal = d.role("calibration");
test = d.role("test");

prepFactory = @(~) patworks.Pipeline({ ...
    patworks.preprocessing.SavGol(Window=11, PolyOrder=2), patworks.preprocessing.MeanCenter()});
splits = patworks.modelSelection.makeSplits(cal.NumSamples, NumFolds=5, Seed=7601);
search = patworks.modelSelection.plsPathSearch(prepFactory, struct('Name', "SG11 + MC"), 1:5, ...
    cal, Splits=splits, ModelOptions=struct('Scale', false), NJobs=1);
patworks.plot.cvCurve(search, cal);

template = patworks.Pipeline({ ...
    patworks.preprocessing.SavGol(Window=11, PolyOrder=2), patworks.preprocessing.MeanCenter(), ...
    patworks.regression.PLS(NumComponents=search.BestNumComponents, Scale=false)});
%%
%[text] ## 2. Which wavelengths matter beyond resampling noise?
%[text] 80 case-resampling refits (beers drawn with replacement, smoothing, centring and PLS refitted every time) give BCa confidence bands on the regression vector. The dark band is pointwise: each wavelength on its own has 95 % coverage. The lighter band is simultaneous (studentised sup-t): all 926 wavelengths are covered at once with 95 %. Look at wavelengths where the pointwise band excludes zero but the simultaneous band does not; they are the ones a multiple-testing argument would not let you claim.
[boot, model] = patworks.modelSelection.bootstrapPLS(template, cal, NumBootstraps=80, ...
    Method="bca", QueryX=test.X, Seed=7602, NJobs=1);
patworks.plot.bootstrap(boot, cal, Quantity="coefficients");

coef = boot.RegressionCoefficients;
pointwise = nnz(coef.Lower(:, 1) > 0 | coef.Upper(:, 1) < 0);
simultaneous = nnz(coef.SimultaneousLower(:, 1) > 0 | coef.SimultaneousUpper(:, 1) < 0);
fprintf("Coefficients excluding zero: %d wavelengths pointwise, %d simultaneously (sup-t critical value %.2f)\n", ...
    pointwise, simultaneous, coef.SimultaneousCriticalValue(1));
%[text] VIP asks the same question on a scale where 1 is the usual cut-off. With the simultaneous band only, a wavelength counts when its whole band lies above the coral line.
patworks.plot.bootstrap(boot, cal, Quantity="vip", Bands="simultaneous");
%%
%[text] ## 3. Does it matter what we resample?
%[text] Yes: the resampling scheme encodes an assumption about where the noise comes from.
%[text] - **Case** resampling draws whole beers: samples are independent.
%[text] - **Wild (Mammen)** keeps the spectra and flips calibration residuals with random weights: the reference values carry the noise, possibly unequal from beer to beer.
%[text] - **Moving-block** draws runs of four consecutive beers: neighbours are correlated, as in a process time series. The beer rows are sorted by extract rather than time, so here this only shows the mechanics.
bootWild = patworks.modelSelection.bootstrapPLS(template, cal, NumBootstraps=80, ...
    Method="percentile", Resample="wild-mammen", Seed=7603, NJobs=1);
bootBlock = patworks.modelSelection.bootstrapPLS(template, cal, NumBootstraps=80, ...
    Method="bc", Resample="moving-block", BlockLength=4, Seed=7604, NJobs=1);

schemes = ["Case"; "Wild (Mammen)"; "Moving block, L = 4"];
medianSD = [median(boot.RegressionCoefficients.StandardDeviation(:, 1)); ...
    median(bootWild.RegressionCoefficients.StandardDeviation(:, 1)); ...
    median(bootBlock.RegressionCoefficients.StandardDeviation(:, 1))];
validFits = [boot.NumValid; bootWild.NumValid; bootBlock.NumValid];
table(schemes, validFits, medianSD, 'VariableNames', ["Resampling", "ValidFits", "MedianCoefficientSD"])
%[text] Choose the scheme from how the samples were collected, not from which gives the narrowest bands. Replicate scans of one sample, or samples from one batch, belong together: use `Resample="groups"` with `Groups=`.
%%
%[text] ## 4. Prediction intervals for new beers (JaB+)
%[text] Passing `QueryX` in section 2 also produced jackknife+-after-bootstrap (JaB+) intervals for the 20 test beers. Each interval combines the out-of-bag errors of the calibration beers with the spread of the bootstrap predictions for that test beer, so its width adapts from beer to beer. Unlike the split-conformal intervals of `beerPredictionIntervals`, no beers are set aside for calibration, and 95 % intervals are finite with 40 calibration beers.
jab = boot.QueryPrediction;
patworks.plot.intervals(model, test, Lower=jab.Lower, Upper=jab.Upper, Coverage=0.95);

testRMSE = patworks.metrics.rmse(test.Y, jab.Nominal);
coverage = mean(test.Y >= jab.Lower & test.Y <= jab.Upper);
fprintf("OOB RMSE %.2f, test RMSEP %.2f %s; JaB+ coverage %.0f %% (nominal 95 %%), mean width %.2f\n", ...
    boot.OOBPrediction.RMSE, testRMSE, test.ResponseUnits(1), 100 * coverage, mean(jab.Upper - jab.Lower));
%[text] Two caveats. The bands and intervals are conditional on the model chosen in section 1; they do not include the uncertainty of that choice. And JaB+ assumes calibration and new beers are exchangeable, which the systematically chosen test set does not guarantee: read the observed coverage as an illustration.

learnResult = struct('Name', "beerBootstrapUncertainty", 'Status', "passed", ...
    'Metrics', struct('CalibrationRows', cal.NumSamples, 'TestRows', test.NumSamples, ...
        'SelectedComponents', search.BestNumComponents, 'NumBootstraps', boot.NumBootstraps, ...
        'CaseValidFits', boot.NumValid, 'WildValidFits', bootWild.NumValid, ...
        'BlockValidFits', bootBlock.NumValid, ...
        'SimultaneousCriticalValue', coef.SimultaneousCriticalValue(1), ...
        'PointwiseNonzeroChannels', pointwise, 'SimultaneousNonzeroChannels', simultaneous, ...
        'OOBRMSE', boot.OOBPrediction.RMSE, 'TestRMSE', testRMSE, ...
        'NominalCoverage', 0.95, 'ObservedJaBCoverage', coverage, ...
        'ExchangeabilityEstablished', false));
%%
%[text] ## Recap
%[text] - The bootstrap refits the whole pipeline on every resampled calibration set, so its bands describe the uncertainty of one fixed model specification, not of how that specification was chosen.
%[text] - A pointwise band covers each wavelength on its own; a simultaneous (sup-t) band covers all wavelengths at once and is the one to use before claiming that a particular wavelength matters.
%[text] - The resampling scheme encodes where the noise comes from (independent samples, noisy reference values, correlated neighbours); choose it from how the samples were collected, not from which gives the narrowest bands.
%[text] - JaB+ prediction intervals adapt their width from sample to sample and need no samples set aside, but they assume that calibration and new samples are exchangeable.
%%
%[text] ## Try this
%[text] - Raise `NumBootstraps` to 500 and add `NJobs="auto"`: with the same `Seed` the results do not depend on the number of workers.
%[text] - Redraw section 2 with `Bands="pointwise"` for VIP and count how many more wavelengths clear the threshold.
%[text] - Rerun the case bootstrap with `Confidence=0.90` and compare the widths with the 90 % split-conformal intervals of `beerPredictionIntervals`.

%[appendix]{"version":"1.0"}
%---
%[metadata:view]
%   data: {"layout":"inline"}
%---
