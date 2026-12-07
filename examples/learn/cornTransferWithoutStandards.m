%[text] # Corn transfer without standards: what works when no sample was measured twice?
%[text] Classical calibration transfer (see `cornCalibrationTransfer`) needs *transfer standards*: samples measured on both instruments. Often there are none. The old instrument is gone, the samples have spoiled, or the second instrument is at another site. This sheet asks what can still be done, and how close it gets to a transfer that did have standards.
%[text] The task: a moisture model calibrated on instrument m5 must predict spectra from instrument mp5. Data: the public corn study (Cargill, distributed by Mike Blackburn via Eigenvector Research): 80 corn samples measured on three NIR instruments, 700 wavelengths from 1100 to 2498 nm.
%[text:tableOfContents]{"heading":"Outline"}
%%
%[text] ## 1. Roles, and what each method may use
%[text] Samples 1–40 calibrate the m5 model and samples 61–80 measured on mp5 are the test set. Samples 41–60 stand for the data a lab has on the new instrument, and the methods differ in how much of it they may use:
%[text] - **Bias correction** and **DOP**: the mp5 spectra of samples 41–60 *with* their moisture reference values (20 samples sent to the laboratory after measuring them on mp5).
%[text] - **di-PLS**: the mp5 spectra of samples 41–60 *without* reference values (20 routine spectra).
%[text] - **GLSW** and **PDS**, the contrast: samples 41–60 on *both* instruments, without reference values (20 transfer standards).
%[text] The m5 spectra of samples 41–60 exist in this study but only the standards-based contrast may touch them. The split follows the file order, a reproducible choice rather than a designed one.
d = patworks.datasets.load("corn");
m5 = d.where("Instrument", "m5");
mp5 = d.where("Instrument", "mp5");

cal = m5.rows(1:40);
mp5New = mp5.rows(41:60);       % mp5 spectra (and, for DOP, their references)
m5Partners = m5.rows(41:60);    % only for the with-standards contrast
m5Test = m5.rows(61:80);
mp5Test = mp5.rows(61:80);
moisture = cal.Y(:, 1);
%%
%[text] ## 2. The problem
%[text] A seven-component PLS model for moisture is fitted on the 40 m5 calibration spectra (the component count is fixed to keep the sheet about transfer). It predicts the same 20 test samples on both instruments. The samples and their reference values are identical, so any gap between the two sets of points is the instrument's doing.
template = patworks.Pipeline({patworks.preprocessing.MeanCenter(), ...
    patworks.regression.PLS(NumComponents=7, Scale=false)});
master = fit(template, cal, moisture);
problem = patworks.plot.predicted(master, m5Test, mp5Test, Names=["m5", "mp5, no correction"], ...
    Title="The m5 model on both instruments");
%[text] The mp5 points sit along a line parallel to the 1:1 line, well below it: the error is mostly a bias. That is good news, because a bias is the easiest instrument effect to estimate without standards.
%%
%[text] ## 3. With reference values: bias correction and DOP
%[text] The simplest use of 20 mp5 samples with reference values is to measure the mean prediction error on them and subtract it from every future prediction. It is the baseline every cleverer method has to beat.
offset = mean(predict(master, mp5New) - mp5New.Y(:, 1));
biasPrediction = predict(master, mp5Test) - offset;
fprintf("Estimated mp5 bias: %.3f %% moisture\n", offset);
%[text] **Dynamic orthogonal projection (DOP)** does more with the same data. For each mp5 sample it estimates a *virtual standard*: the spectrum the sample would have had on m5, a kernel-weighted average of the m5 calibration spectra with similar moisture. The differences between the real mp5 spectra and their virtual standards estimate the instrument effect without any sample measured twice. Their three leading directions are projected out of every spectrum, and the model is refitted on projected calibration spectra.
%[text] The kernel width (0.1 % moisture) must be small relative to the moisture range of about 1.6 %; a wide kernel averages samples of different moisture, and the projection then removes moisture signal too.
dop = fit(patworks.adaptation.DynamicOrthogonalProjection(NumComponents=3, KernelScale=0.1), ...
    mp5New, mp5New.Y(:, 1), Metadata=struct('XSource', cal.X, 'YSource', moisture));
dopModel = fit(template, transform(dop, cal), moisture);
dopPrediction = predict(dopModel, transform(dop, mp5Test));
%%
%[text] ## 4. Without reference values: di-PLS
%[text] **Domain-invariant PLS (di-PLS)** needs only spectra from the new instrument. It fits PLS on the labelled m5 calibration and, while extracting each component, penalizes directions in which the m5 and mp5 spectra have different covariance. It also centres mp5 spectra on the mp5 mean when predicting. To see which of the two does the work, the same model is fitted twice: with `Regularization=0` (mp5 centring only) and with a strong penalty. The penalty is compared with the response's sum of squares, so on absorbance spectra it must be large to have any effect.
centring = fit(patworks.regression.DomainInvariantPLS(NumComponents=7, Regularization=0), ...
    cal, moisture, mp5New.X);
dipls = fit(patworks.regression.DomainInvariantPLS(NumComponents=7, Regularization=1e5), ...
    cal, moisture, mp5New.X);
centringPrediction = predict(centring, mp5Test);
diplsPrediction = predict(dipls, mp5Test);
%[text] `mp5New.X` passes the spectra alone, so neither model can see the moisture values of samples 41–60.
noStandards = patworks.plot.predicted(dopPrediction, mp5Test, mp5Test, ...
    Predictions={[], diplsPrediction}, Names=["DOP (20 references)", "di-PLS (20 spectra)"], ...
    Title="mp5 test samples, transferred without standards");
%%
%[text] ## 5. The contrast: what standards would have bought
%[text] Suppose samples 41–60 had been measured on both instruments after all. Two standards-based methods use them as paired standards, never their reference values:
%[text] - **GLSW** in paired mode shrinks the directions of the mp5 $-$ m5 differences in every spectrum (`Center=false` keeps the mean difference, the bias, among them). A seven-component model reads fine spectral detail, so the shrinkage must be strong ($\\alpha = 0.003$).
%[text] - **PDS** maps each mp5 wavelength onto m5 from a window of $\\pm$3 neighbours with a one-component local PLS model; the master model is used unchanged.
glsw = fit(patworks.preprocessing.GLSW(Mode="paired", Alpha=0.003, Center=false), ...
    mp5New, Metadata=struct('XReference', m5Partners.X));
glswModel = fit(template, transform(glsw, cal), moisture);
glswPrediction = predict(glswModel, transform(glsw, mp5Test));

pds = fit(patworks.adaptation.PiecewiseDirectStandardization(WindowLength=3, NumComponents=1), ...
    mp5New, Metadata=struct('XSource', m5Partners.X));
pdsPrediction = predict(master, transform(pds, mp5Test));
withStandards = patworks.plot.predicted(biasPrediction, mp5Test, mp5Test, ...
    Predictions={[], pdsPrediction}, Names=["bias correction (20 references)", "PDS (20 standards)"], ...
    Title="Simplest fix without standards vs PDS with standards");
%%
%[text] ## 6. Side by side
%[text] Every row predicts the same 20 mp5 test samples (the first row the same samples on m5) and is scored against the same reference values. The `Uses` column says what each method learned from besides the m5 calibration.
scenarios = ["m5 (reference)", "mp5, no correction", "Bias correction", "DOP", ...
    "mp5 centring", "di-PLS", "GLSW", "PDS"];
uses = ["-", "nothing", "20 mp5 spectra + references", "20 mp5 spectra + references", ...
    "20 mp5 spectra", "20 mp5 spectra", "20 paired standards", "20 paired standards"];
predictions = [predict(master, m5Test), predict(master, mp5Test), biasPrediction, dopPrediction, ...
    centringPrediction, diplsPrediction, glswPrediction, pdsPrediction];
reference = mp5Test.Y(:, 1);
statistics = patworks.metrics.regressionStatistics(repmat(reference, numel(scenarios), 1), ...
    predictions(:), Cohorts=repelem(scenarios(:), numel(reference)));
performance = renamevars(statistics.Summary(:, ["Cohort", "RMSE", "Bias", "Slope"]), "Cohort", "Method");
performance.Uses = uses(:);
performance = movevars(performance, "Uses", "After", "Method")
%[text] How to read it:
%[text] - Almost all of the mp5 error is removed by every method, including the plain bias correction: on this instrument pair the difference is mostly an offset, and 20 samples of any kind estimate an offset well.
%[text] - di-PLS with and without the penalty land close together: most of its gain comes from centring on the mp5 mean, which is a bias correction that needs no references.
%[text] - The corrected methods are within a few hundredths of each other, and with 20 test samples (RMSEP uncertainty roughly 15 %) that is a tie. None reaches the m5 error. Look at the bias column: the correction estimated on samples 41–60 does not fully fit samples 61–80, an effect that standards from samples 41–60 cannot see either.
%[text] - So here the standards are not a ceiling the other methods fail to reach. On an instrument pair whose difference is a shift or broadening of bands rather than an offset, a local map like PDS has much more to offer than a bias correction.
%%
%[text] ## Recap
%[text] - Without transfer standards, a few new-instrument samples with reference values support a bias correction or DOP, and new-instrument spectra alone support di-PLS; GLSW and PDS need samples measured on both instruments.
%[text] - A plain bias correction is the baseline every transfer method has to beat; it is enough when the instrument difference is mostly an offset, while a local map such as PDS helps more when bands shift or broaden.
%[text] - DOP builds virtual standards from calibration spectra of similar response, so its kernel width must be small relative to the response range, or the projection removes analyte signal too.
%[text] - Fitting di-PLS with and without its penalty shows which part does the work; centring new-instrument spectra on their own mean is itself a bias correction that needs no references.
%%
%[text] ## Try this
%[text] - Widen the DOP kernel (`KernelScale=1`) and watch the slope: the projection starts to remove moisture information.
%[text] - Give the methods fewer new-instrument samples: use `mp5.rows(41:45)` for `mp5New` (and `m5.rows(41:45)` for `m5Partners`). Which estimates hold up with five samples?
%[text] - Transfer to the third instrument, mp6, by replacing `"mp5"` in section 1.
learnResult = struct('Name', "cornTransferWithoutStandards", 'Status', "passed", ...
    'Metrics', struct('CalibrationRows', cal.NumSamples, 'NewInstrumentRows', mp5New.NumSamples, ...
        'TestRows', mp5Test.NumSamples, 'PLSComponents', 7, 'DOPKernelScale', dop.EffectiveKernelScale, ...
        'MasterRMSEP', performance.RMSE(1), 'UncorrectedRMSEP', performance.RMSE(2), ...
        'BiasCorrectionRMSEP', performance.RMSE(3), 'DOPRMSEP', performance.RMSE(4), ...
        'CentringRMSEP', performance.RMSE(5), 'DIPLSRMSEP', performance.RMSE(6), ...
        'GLSWRMSEP', performance.RMSE(7), 'PDSRMSEP', performance.RMSE(8), ...
        'EstimatedBias', offset), ...
    'Figures', [problem.Figure, noStandards.Figure, withStandards.Figure]);

%[appendix]{"version":"1.0"}
%---
%[metadata:view]
%   data: {"layout":"inline"}
%---
