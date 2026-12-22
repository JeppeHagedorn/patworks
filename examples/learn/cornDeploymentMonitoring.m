%[text] # Corn deployment monitoring: is the model still on familiar ground?
%[text] A deployed calibration should only be trusted for spectra that resemble its calibration set. This sheet calibrates a moisture model on the m5 instrument and then watches held-out spectra arrive from m5, mp5 and mp6. It asks two questions at two levels: is each new *sample* inside the model's space (Hotelling T² and Q of the model), and has the incoming *cohort* as a whole shifted (a `BatchMonitor` summary)? It then checks whether the alarms coincide with worse predictions.
%[text] Data: the public corn study (Cargill, distributed by Mike Blackburn via Eigenvector Research), 80 samples on three NIR instruments, 700 wavelengths from 1100 to 2498 nm. The spectra carry no acquisition times, so this is a study of instrument applicability, not of drift over time.
%[text:tableOfContents]{"heading":"Outline"}
%%
%[text] ## 1. Load the study and declare the reference
%[text] Samples 1-60 on m5 are the reference: they calibrate both the model and the monitor. Samples 61-80 are held out and arrive as three cohorts, one per instrument. The three cohorts are the *same* 20 physical samples, so any difference between them is due to the instrument, not to the samples.
d = patworks.datasets.load("corn");
instruments = ["m5" "mp5" "mp6"];
reference = (1:60).';
test = (61:80).';
m5 = d.where("Instrument", "m5");
ref = m5.rows(reference);
testIDs = m5.SampleID(test);
cohorts = d.rows(ismember(d.SampleID, testIDs));
%%
%[text] ## 2. Fit the model and the monitor on the reference only
%[text] The moisture model is a three-component PLS on mean-centred spectra (a fixed count for this illustration). The `BatchMonitor` learns a separate description of the reference spectra: a 3-component PCA with empirical 95 % limits for Q and T², and per-wavelength histograms for the population stability index (PSI). Neither is updated by what it sees later.
template = patworks.Pipeline({patworks.preprocessing.MeanCenter(), ...
    patworks.regression.PLS(NumComponents=3, Scale=false)});
model = fit(template, ref, ref.Y(:, 1));
monitor = fit(patworks.monitoring.BatchMonitor(NumComponents=3, Confidence=0.95, NumBins=8, ...
    Preprocessing=patworks.preprocessing.MeanCenter()), ref);
%%
%[text] ## 3. Is each new sample inside the model's space?
%[text] The outlier map looks through the eyes of the moisture model. Hotelling T² measures how far a sample lies from the centre *within* the model plane (extreme but well described); Q measures the squared distance *to* the plane, i.e. spectral structure the model has never seen. The coral limits (95 %) are set on the 60 reference samples. A spectrum from another instrument often shows up as high Q: the instrument adds structure the m5 model does not contain.
shown = d.rows(d.Samples.Instrument == "m5" | ismember(d.SampleID, testIDs));
group = shown.Samples.Instrument + " test";
group(ismember(shown.SampleID, ref.SampleID) & shown.Samples.Instrument == "m5") = "m5 reference";
applicability = patworks.plot.outlierMap(model, shown, Calibration=ref, ColorBy=group, NumLabels=0);
applicability.Info.Quadrants
%%
%[text] ## 4. Has the cohort as a whole shifted?
%[text] `compare` summarises each cohort against the reference: the share of samples above the monitor's empirical Q limit, the mean PSI over wavelengths (how much the distribution of intensities has moved; the monitor flags values above 0.2), and the largest standardised mean shift. These are descriptive flags, not significance tests; with 20 samples per cohort they are coarse.
reports = cell(1, 3);
for k = 1:3
    reports{k} = monitor.compare(d.where("Instrument", instruments(k)).rows(test));
end
cohortSummary = table(instruments.', ...
    cellfun(@(r) mean(r.QExceeded), reports).', ...
    cellfun(@(r) mean(r.PSI), reports).', ...
    cellfun(@(r) max(abs(r.StandardizedMeanShift)), reports).', ...
    cellfun(@(r) r.PSIFlag || r.MeanShiftFlag, reports).', ...
    'VariableNames', ["Cohort", "FractionAboveQ", "MeanPSI", "MaxMeanShift", "Flagged"])
%[text] The m5 cohort is the control: the same instrument as the reference, so its numbers show what "no shift" looks like with only 20 samples. It is flagged too: with 60 reference samples, 20 new samples and 8 bins, chance alone gives a mean PSI of about $7(1/60 + 1/20) = 0.47$, well above the threshold of 0.2. Judge mp5 and mp6 by how far their PSI and mean shift exceed those of m5, not by the flag.
%%
%[text] ## 5. Do the alarms matter for the prediction?
%[text] Residuals (predicted $-$ reference moisture) of the same 20 samples on each instrument, against the reference value. A cohort that sits off the zero line has a bias; a monitor that flags that cohort has done its job. A cohort can also be flagged and still predict well, if the shift lies in directions the regression vector ignores, which is why flags call for investigation rather than automatic rejection.
residualView = patworks.plot.residuals(model, cohorts, Versus="reference", ColorBy="Instrument");
prediction = zeros(numel(test), 3);
for k = 1:3
    prediction(:, k) = predict(model, d.where("Instrument", instruments(k)).rows(test));
end
rmsep = sqrt(mean((prediction - m5.Y(test, 1)).^2, 1));
array2table(rmsep, 'VariableNames', "RMSEP_" + instruments)
learnResult = struct('Name', "cornDeploymentMonitoring", 'Status', "passed", ...
    'Metrics', struct('ReferenceSamples', monitor.NumSamples, 'SamplesPerCohort', numel(test), ...
        'PairedCohorts', 3, 'Channels', d.NumVariables, 'TemporalValidation', false, ...
        'MasterRMSE', rmsep(1), 'MP5RMSE', rmsep(2), 'MP6RMSE', rmsep(3), ...
        'MasterMeanPSI', cohortSummary.MeanPSI(1), 'MP5MeanPSI', cohortSummary.MeanPSI(2), ...
        'MP6MeanPSI', cohortSummary.MeanPSI(3), 'MasterQExceeded', nnz(reports{1}.QExceeded), ...
        'MP5QExceeded', nnz(reports{2}.QExceeded), 'MP6QExceeded', nnz(reports{3}.QExceeded)), ...
    'Figures', [applicability.Figure, residualView.Figure], ...
    'Rows', struct('Reference', reference, 'Test', test), ...
    'Models', struct('Point', model, 'Monitor', monitor), ...
    'Reports', struct('Master', reports{1}, 'MP5', reports{2}, 'MP6', reports{3}), ...
    'Predictions', struct('Master', prediction(:, 1), 'MP5', prediction(:, 2), 'MP6', prediction(:, 3)));
%%
%[text] ## Recap
%[text] - Monitor at two levels: Hotelling T² and Q flag individual samples outside the model's space, and a `BatchMonitor` summary flags an incoming cohort that has shifted as a whole.
%[text] - The model and the monitor are fitted on reference data only and are not updated by what they see later; a cohort from the reference instrument shows what "no shift" looks like.
%[text] - A spectrum from another instrument often shows up as high Q, because the instrument adds structure the model has never seen.
%[text] - Flags call for investigation, not automatic rejection: a shift in directions the regression vector ignores can leave predictions unaffected, so check whether alarms coincide with worse predictions.
%%
%[text] ## Try this
%[text] - Pass the reference itself to `monitor.compare(ref)`: every number is now in-sample. Why is that not evidence that the monitor works?
%[text] - Raise `Confidence` to 0.99 and count how many test samples still exceed the Q limit on each instrument.
%[text] - Make a cohort that differs in *samples*, not instrument (for example `m5.rows(1:20)` against a reference of `m5.rows(21:80)`), and compare its PSI with the instrument cohorts.

%[appendix]{"version":"1.0"}
%---
%[metadata:view]
%   data: {"layout":"inline"}
%---
