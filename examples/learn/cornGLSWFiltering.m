%[text] # Corn GLSW filtering: make a calibration blind to instrument differences
%[text] Calibration transfer (see `cornCalibrationTransfer`) maps the second instrument's spectra onto the first. Generalized least squares weighting (GLSW) takes the opposite route: it learns the directions in which the instruments disagree and shrinks them in *every* spectrum before the model is fitted, so the model cannot rely on them. The same fitted filter is then applied to spectra from either instrument.
%[text] This sheet uses the public corn study (Cargill, distributed by Mike Blackburn via Eigenvector Research): 80 corn samples measured on the m5, mp5 and mp6 NIR instruments, 700 wavelengths from 1100 to 2498 nm, with moisture as the response.
%[text:tableOfContents]{"heading":"Outline"}
%%
%[text] ## 1. Load the study and fix the roles
%[text] Samples 1-40 on m5 calibrate the model, samples 41-60 measured on both m5 and mp5 are the paired standards from which GLSW learns, and samples 61-80 are held out on both instruments. Nothing fitted below sees the test samples.
d = patworks.datasets.load("corn");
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
%[text] ## 2. The problem: an m5 model on mp5 spectra
%[text] A three-component PLS model for moisture is fitted on the m5 calibration spectra (the component count is fixed for this illustration). It predicts the same 20 test samples measured on both instruments. Any gap between the two sets of points is caused by the instrument alone, because the samples and their reference values are identical.
template = patworks.Pipeline({patworks.preprocessing.MeanCenter(), ...
    patworks.regression.PLS(NumComponents=3, Scale=false)});
raw = fit(template, cal, cal.Y(:, 1));
problem = patworks.plot.predicted(raw, m5Test, mp5Test, Names=["m5" "mp5"], ...
    Title="Unfiltered model on both instruments");
%%
%[text] ## 3. What does GLSW learn from the standards?
%[text] In paired mode GLSW forms the differences mp5 $-$ m5 of the 20 standards. These differences contain no chemistry (each pair is the same sample), only instrument effects. Their principal directions are the nuisance directions; each is shrunk by a factor $1/\\sqrt{1 + \\lambda_k/\\alpha^2}$, where $\\lambda_k$ is the variance of the differences along direction $k$ relative to the largest one. A small $\\alpha$ shrinks strongly, a large $\\alpha$ hardly at all.
differences = patworks.plot.transfer(m5Standards, mp5Standards, Names=["m5" "mp5"], ...
    Title="Paired differences GLSW learns from");
%[text] `Center=false` keeps the mean difference (the instrument bias) in the nuisance estimate, so the filter also removes a systematic offset between the instruments. $\\alpha = 0.1$ is fixed here; the exercises show how to choose it without the test set.
glsw = fit(patworks.preprocessing.GLSW(Mode="paired", Alpha=0.1, Center=false, NumComponents=10), ...
    mp5Standards, Metadata=struct('XReference', m5Standards.X));
fprintf("Attenuation of the %d nuisance directions: %s\n", numel(glsw.Attenuations), ...
    mat2str(glsw.Attenuations.', 2));
%%
%[text] ## 4. Calibrate on filtered spectra and predict both instruments
%[text] The PLS model is refitted on the filtered m5 calibration spectra. For deployment the fitted filter and the fitted model are chained into one pipeline, so a new spectrum from either instrument is filtered and predicted in one call. If the filter has done its job, the m5 and mp5 points now coincide.
filtered = fit(template, glsw.transform(cal), cal.Y(:, 1));
deployed = patworks.Pipeline.fromFittedSteps([{glsw}, filtered.Steps]);
corrected = patworks.plot.predicted(deployed, m5Test, mp5Test, Names=["m5" "mp5"], ...
    Title="GLSW-filtered model on both instruments");

prediction = [predict(raw, m5Test), predict(raw, mp5Test), ...
    predict(deployed, m5Test), predict(deployed, mp5Test)];
rmsep = sqrt(mean((prediction - m5Test.Y(:, 1)).^2, 1)).';
table(["Unfiltered"; "GLSW"], rmsep([1; 3]), rmsep([2; 4]), ...
    'VariableNames', ["Model", "RMSEP_m5", "RMSEP_mp5"])
%[text] Read both columns. The mp5 error shows how much of the instrument effect the filter removed; the m5 error shows what the filter cost on the original instrument. GLSW assumes that the standards' differences are pure nuisance: if a nuisance direction also carries moisture information, shrinking it hurts both instruments, and the m5 error rises. With 20 test samples, differences of a few percent are within noise.
%%
%[text] ## Recap
%[text] - GLSW learns the directions in which paired standards differ between instruments and shrinks them in every spectrum before the model is fitted, so the model cannot rely on them.
%[text] - Paired differences of the same samples contain no chemistry, only instrument effects; a small $\\alpha$ shrinks them strongly, and `Center=false` also removes the systematic offset between instruments.
%[text] - For deployment the fitted filter and the fitted model are chained into one pipeline, so spectra from either instrument are filtered and predicted in one call.
%[text] - Check the error on both instruments: if a nuisance direction also carries analyte information, shrinking it raises the error on the original instrument too.
%%
%[text] ## Try this
%[text] - Choose $\\alpha$ without the test set: for $\\alpha$ in `[0.01 0.03 0.1 0.3 1]` refit the filter and the model and compare the cross-validated error of the filtered calibration (folds over `cal`), or the RMS difference of filtered standards in a leave-one-standard-out loop.
%[text] - Repeat with `Center=true`: the mean instrument difference is then left in the spectra. Which instrument's error changes?
%[text] - Learn the filter from mp6 instead of mp5 and test on mp5. Does a filter for one instrument help with another?
testBefore = sqrt(mean((mp5Test.X - m5Test.X).^2, 'all'));
testAfter = sqrt(mean((glsw.transform(mp5Test.X) - glsw.transform(m5Test.X)).^2, 'all'));
learnResult = struct('Name', "cornGLSWFiltering", 'Status', "passed", ...
    'Metrics', struct('CalibrationRows', numel(calibration), 'StandardRows', numel(standards), ...
        'TestRows', numel(test), 'Alpha', glsw.Alpha, 'PLSComponents', 3, ...
        'NuisanceDirections', numel(glsw.Attenuations), 'UnfilteredMasterRMSE', rmsep(1), ...
        'UnfilteredRMSE', rmsep(2), 'FilteredMasterRMSE', rmsep(3), 'FilteredRMSE', rmsep(4), ...
        'TestRMSBefore', testBefore, 'TestRMSAfter', testAfter), ...
    'Figures', [problem.Figure, differences.Figure, corrected.Figure], ...
    'Rows', struct('Calibration', calibration, 'Standards', standards, 'Test', test), ...
    'Models', struct('Raw', raw, 'Filtered', filtered, 'Filter', glsw, 'Deployed', deployed), ...
    'Predictions', struct('Raw', prediction(:, 2), 'Filtered', prediction(:, 4), ...
        'Master', prediction(:, 3)));

%[appendix]{"version":"1.0"}
%---
%[metadata:view]
%   data: {"layout":"inline"}
%---
