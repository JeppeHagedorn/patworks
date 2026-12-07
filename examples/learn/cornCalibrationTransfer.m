%[text] # Corn calibration transfer: moving a moisture model from m5 to mp5
%[text] A moisture calibration developed on one NIR instrument (the *master*, m5) is applied to spectra from a second instrument (the *slave*, mp5). The same samples look slightly different on the two instruments, and a model that has never seen mp5 spectra pays for that difference in prediction error. Calibration transfer measures a few *transfer standards* on both instruments and learns a map that makes mp5 spectra look like m5 spectra, so the master model can be used unchanged.
%[text] This sheet compares no correction, direct standardization (DS) and piecewise direct standardization (PDS) on samples that played no part in any fit. Data: the public corn study (Cargill, distributed by Mike Blackburn via Eigenvector Research): 80 corn samples measured on three instruments, 700 wavelengths from 1100 to 2498 nm, four reference properties.
%[text:tableOfContents]{"heading":"Outline"}
%%
%[text] ## 1. Load the study and give every sample one role
%[text] `patworks.datasets.load("corn")` stacks the three instruments in one `SpectralData` with an `Instrument` column; the same `SampleID` appears once per instrument. A transfer study needs three disjoint roles, decided before any fitting: samples 1-40 calibrate the moisture model on m5, samples 41-60 are the transfer standards (spectra on both instruments, their moisture values are never used), and samples 61-80 are the held-out test set. The split follows the file order, a reproducible choice rather than a designed one.
d = patworks.datasets.load("corn");
groupsummary(d.Samples, "Instrument")
m5 = d.where("Instrument", "m5");
mp5 = d.where("Instrument", "mp5");

calibration = (1:40).';
standards = (41:60).';
test = (61:80).';
cal = m5.rows(calibration);
m5Standards = m5.rows(standards);
mp5Standards = mp5.rows(standards);
m5Test = m5.rows(test);
mp5Test = mp5.rows(test);
%%
%[text] ## 2. How different are the two instruments?
%[text] The transfer plot shows the mean spectral difference mp5 $-$ m5 over the 20 standards, with a $\\pm$1 SD band. A constant offset would be harmless (mean centring or a derivative removes it); a difference that changes shape along the wavelength axis, or varies from sample to sample (a wide band), is what degrades a calibration.
before = patworks.plot.transfer(m5Standards, mp5Standards, Names=["m5" "mp5"]);
%%
%[text] ## 3. The master calibration
%[text] A three-component PLS model for moisture is fitted on the 40 m5 calibration spectra. The number of components is fixed to keep the sheet about transfer; in a real method it is chosen by cross-validation inside the calibration set. The model is fitted once and never refitted below: transfer changes the spectra, not the model.
template = patworks.Pipeline({patworks.preprocessing.MeanCenter(), ...
    patworks.regression.PLS(NumComponents=3, Scale=false)});
master = fit(template, cal, cal.Y(:, 1));
%%
%[text] ## 4. Learn the transfer maps from the standards
%[text] Both methods regress m5 spectra on mp5 spectra of the same standards, so they are fitted on the mp5 standards with the matching m5 spectra in `Metadata.XSource`.
%[text] - **DS** learns one global linear map from all mp5 wavelengths to each m5 wavelength. With 20 standards and 700 wavelengths the map is heavily underdetermined, so DS returns the minimum-norm solution and can transfer noise as well as signal.
%[text] - **PDS** predicts each m5 wavelength only from a small window of neighbouring mp5 wavelengths (here $\\pm$3 channels with a 2-component local PLS). The local assumption, that a peak moves or changes shape only a little, needs far fewer standards.
paired = struct('XSource', m5Standards.X);
ds = fit(patworks.adaptation.DirectStandardization(), mp5Standards, Metadata=paired);
pds = fit(patworks.adaptation.PiecewiseDirectStandardization(WindowLength=3, NumComponents=2), ...
    mp5Standards, Metadata=paired);
%[text] The honest check of the spectral match uses the 20 test samples, which the maps have not seen. The card reports the RMS difference before and after PDS.
mp5TestDS = ds.transform(mp5Test);
mp5TestPDS = pds.transform(mp5Test);
after = patworks.plot.transfer(m5Test, mp5Test, mp5TestPDS, Names=["m5" "mp5"], ...
    Title="Instrument difference on test samples, before and after PDS");
%%
%[text] ## 5. Does the transfer restore the prediction?
%[text] A closer spectral match is not the goal in itself; the moisture prediction is. The master model predicts the same 20 test samples four ways. The m5 row is the reference: the error the model makes on its own instrument. Look at where the uncorrected mp5 points sit relative to the 1:1 line (a bias is the typical transfer symptom) and how much of the gap to the m5 error each map closes.
agreement = patworks.plot.predicted(master, mp5Test, mp5TestPDS, ...
    Names=["mp5, no correction" "mp5 + PDS"]);

predictions = [predict(master, m5Test), predict(master, mp5Test), ...
    predict(master, mp5TestDS), predict(master, mp5TestPDS)];
rmsep = sqrt(mean((predictions - m5Test.Y(:, 1)).^2, 1)).';
scenario = ["m5 (master instrument)"; "mp5, no correction"; "mp5 + DS"; "mp5 + PDS"];
table(scenario, rmsep, 'VariableNames', ["Scenario", "RMSEP"])
%[text] With 20 test samples these RMSEP values carry a sampling uncertainty of roughly 15 % of their size, so treat small differences between DS and PDS as ties. To deploy, keep the fitted map *and* the master model: transform each new mp5 spectrum, then predict.
%%
%[text] ## Recap
%[text] - A transfer study needs disjoint roles fixed before any fit: calibration samples for the master model, transfer standards measured on both instruments, and held-out test samples.
%[text] - Transfer changes the spectra, not the model: a map learned from the standards makes slave spectra look like master spectra, and the master model is used unchanged.
%[text] - DS learns one global map that is heavily underdetermined with few standards and can transfer noise; PDS maps each wavelength from a small window of neighbours and needs far fewer standards.
%[text] - A closer spectral match is not the goal; judge a transfer by prediction error on samples that played no part in any fit, and deploy the fitted map together with the master model.
%%
%[text] ## Try this
%[text] - Transfer to the third instrument: replace `"mp5"` by `"mp6"` in section 1 and rerun.
%[text] - Choose the PDS window without touching the test set: refit PDS for `WindowLength` 1 to 10 and compare the RMS spectral difference of the standards in a leave-one-standard-out loop.
%[text] - Halve the number of standards (`standards = (41:50).'`) and see which method suffers more.
learnResult = struct('Name', "cornCalibrationTransfer", 'Status', "passed", ...
    'Metrics', struct('CalibrationRows', numel(calibration), 'StandardRows', numel(standards), ...
        'TestRows', numel(test), 'PLSComponents', 3, 'PDSHalfWindow', 3, ...
        'SpectralRMSBefore', after.Info.RMSBefore, 'SpectralRMSAfterPDS', after.Info.RMSAfter, ...
        'MasterRMSE', rmsep(1), 'UncorrectedRMSE', rmsep(2), 'DSRMSE', rmsep(3), 'PDSRMSE', rmsep(4)), ...
    'Figures', [before.Figure, after.Figure, agreement.Figure], ...
    'Rows', struct('Calibration', calibration, 'Standards', standards, 'Test', test), ...
    'Models', struct('Master', master, 'DS', ds, 'PDS', pds), ...
    'Predictions', struct('Master', predictions(:, 1), 'Uncorrected', predictions(:, 2), ...
        'DS', predictions(:, 3), 'PDS', predictions(:, 4)));

%[appendix]{"version":"1.0"}
%---
%[metadata:view]
%   data: {"layout":"inline"}
%---
