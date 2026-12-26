%[text] # Corn robust calibration: what do a few bad samples do to PLS?
%[text] A calibration set is rarely perfect. A sample label is mixed up, a spectrum is recorded with a dirty window, a detector glitch leaves a spike. This sheet plants three such errors in a clean moisture calibration and asks three questions: what do they do to an ordinary PLS model, can the usual diagnostics find them, and do the robust models `RobustPLS` (RSIMPLS) and `HuberPLS` make the search unnecessary?
%[text] Data: the public corn study (Cargill, distributed by Mike Blackburn via Eigenvector Research), 80 corn samples measured on instrument m5, 700 wavelengths from 1100 to 2498 nm, moisture in %. The errors are planted by this sheet and stated in section 3; the original data are not known to contain them.
%[text:tableOfContents]{"heading":"Outline"}
%%
%[text] ## 1. A clean calibration and test set
%[text] Every fourth sample in file order (4, 8, ..., 80) is held out as the test set; the other 60 calibrate. The split is systematic rather than designed, and it is only ever used to score models, never to fit them. The moisture column of the four responses becomes the only response.
d = patworks.datasets.load("corn");
m5 = d.where("Instrument", "m5");
roles = repmat("calibration", m5.NumSamples, 1);
roles(mod((1:m5.NumSamples).', 4) == 0) = "test";
corn = patworks.SpectralData(m5.X, Axis=m5.Axis, AxisName=m5.AxisName, AxisUnits=m5.AxisUnits, ...
    Y=m5.Y(:, 1), ResponseNames="moisture", ResponseUnits="%", ...
    Samples=table(m5.SampleID, roles, 'VariableNames', ["SampleID", "Role"]), Name="corn m5");
cal = corn.role("calibration");
test = corn.role("test");
fprintf("Calibration %d samples, test %d samples, moisture %.2f-%.2f %%\n", ...
    cal.NumSamples, test.NumSamples, min(corn.Y), max(corn.Y));
%%
%[text] ## 2. The clean model
%[text] A seven-component PLS model on mean-centred absorbance, as in `cornTransferWithoutStandards` (cross-validation keeps improving slowly beyond seven components on these raw spectra; the count is fixed so that every model below is compared at the same complexity). This is the reference: what the calibration achieves when nothing is wrong with it.
template = patworks.regression.PLS(NumComponents=7);
clean = fit(template, cal);
cleanRMSEP = patworks.metrics.rmse(test.Y, predict(clean, test));
reference = patworks.plot.predicted(clean, cal, test, Title="Clean calibration, moisture");
%%
%[text] ## 3. Plant three gross errors
%[text] Three kinds of error that happen in practice are planted in the calibration set; the test set is left alone. The rows are fixed, not random, so that each error is large enough to matter:
%[text] - **Swapped references**: the moisture values of the driest and the wettest calibration samples are exchanged, as if two sample labels were mixed up. Their spectra are untouched.
%[text] - **A scaled spectrum**: the 10th calibration row is multiplied by 1.2, as a 20 % change in effective pathlength or a bad reference scan would do. Its moisture value is correct.
%[text] - **A spike**: a narrow band (4 nm wide, 0.05 absorbance high) at 1700 nm is added to the 30th calibration row, like a detector glitch.
[~, dry] = min(cal.Y);
[~, wet] = max(cal.Y);
scaledRow = 10;
spikedRow = 30;
X = cal.X;
y = cal.Y;
y([dry wet]) = y([wet dry]);
X(scaledRow, :) = 1.2*X(scaledRow, :);
X(spikedRow, :) = X(spikedRow, :) + 0.05*exp(-0.5*((cal.Axis - 1700)/4).^2);

planted = repmat("clean", cal.NumSamples, 1);
planted([dry wet]) = "swapped reference";
planted(scaledRow) = "spectrum x 1.2";
planted(spikedRow) = "spike at 1700 nm";
dirty = patworks.SpectralData(X, Axis=cal.Axis, AxisName=cal.AxisName, AxisUnits=cal.AxisUnits, ...
    Y=y, ResponseNames="moisture", ResponseUnits="%", Samples=cal.Samples, Name="corn m5, planted errors");
plantedRows = [dry; wet; scaledRow; spikedRow];
contaminated = fit(template, dirty);
contaminatedRMSEP = patworks.metrics.rmse(test.Y, predict(contaminated, test));
fprintf("RMSEP on the clean test samples: %.3f %% from the clean calibration, %.3f %% with the planted errors\n", ...
    cleanRMSEP, contaminatedRMSEP);
%[text] Four bad rows out of 60 are enough to change the test error noticeably. The model has bent itself to explain the wrong references, and every future prediction pays for it.
%%
%[text] ## 4. Can the diagnostics find them?
%[text] Two diagnostics look at different things. The **outlier map** places each calibration sample by its Hotelling $T^2$ (how far it lies from the centre *within* the model plane) and its Q residual (how far it lies *from* the plane). It sees only the spectra. **Cook's distance** measures how much the fitted model would change without the sample; it combines leverage with the size of the response residual, so it can see a wrong reference value. Both are computed from the contaminated model, which the outliers themselves helped to fit, and the planted rows are coloured so that you can check what each diagnostic catches.
map = patworks.plot.outlierMap(contaminated, dirty, ColorBy=planted, ...
    Title="Outlier map of the calibration with planted errors");
cooks = patworks.plot.distances(contaminated, dirty, Statistic="cooks", ColorBy=planted, ...
    Title="Cook's distance of the calibration with planted errors");
evidence = table(planted(plantedRows), map.Data.T2(plantedRows), map.Data.Q(plantedRows), ...
    map.Data.Quadrant(plantedRows), cooks.Data.Value(plantedRows), ...
    'VariableNames', ["Error", "T2", "Q", "Quadrant", "CooksDistance"])
fprintf("Limits: T2 %.3g, Q %.3g, Cook's distance %.3g (4/n)\n", ...
    map.Info.T2Limit, map.Info.QLimit, cooks.Info.Limit);
%[text] Read the table one error at a time. The spike adds structure that no other spectrum has, so it lands far above the Q limit. The scaled spectrum looks like an extreme but plausible sample: a multiplicative change lies largely inside the model plane (corn spectra already differ from each other mostly by scatter of this kind), so it stands out in $T^2$ rather than Q. The outlier map has no reason to flag the swapped references, because their spectra are normal; their large response residuals give them the largest Cook's distances instead. Cook's distance, in turn, hardly notices the spike: a spectral error that the model cannot use does not move the fit much.
flagged = find(map.Data.Quadrant ~= "regular" | cooks.Data.OutsideLimit);
fprintf("Flagged by either diagnostic: %d samples, %d of the %d planted errors among them\n", ...
    numel(flagged), nnz(ismember(plantedRows, flagged)), numel(plantedRows));
%[text] The flagged list also contains clean samples: a calibration sample can exceed a 95 % limit by chance (less often than one time in twenty, and the $T^2$ line about one time in a hundred, because it helped to set the limit), Cook's 4/n line is a screening rule rather than a 95 % limit, and real data has unusual but correct samples. A flag is a reason to look at the sample (its spectrum, its laboratory record), not a reason to delete it.
%%
%[text] ## 5. Do robust models make the search unnecessary?
%[text] Three ways to live with the contaminated calibration, all with seven components:
%[text] - **RobustPLS** (RSIMPLS) estimates the centre and covariance of spectra and responses together from the most consistent 75 % of the samples (`Alpha=0.75`), then fits the regression without the samples it judges outlying. Its search for that subset is random but seeded (`Seed`).
%[text] - **HuberPLS** refits PLS repeatedly and down-weights samples with large *response* residuals. It cannot see a bad spectrum with a small residual.
%[text] - **Screened PLS**: ordinary PLS refitted without every sample flagged in section 4, the clean ones included, which is what removing flags blindly would do.
robust = fit(patworks.regression.RobustPLS(NumComponents=7, Seed=0), dirty);
huber = fit(patworks.regression.HuberPLS(NumComponents=7), dirty);
screened = fit(template, dirty.rows(setdiff(1:dirty.NumSamples, flagged)));
fprintf("RobustPLS judged %d samples outlying (%d of them planted); HuberPLS down-weighted %d below 0.5 (%d planted)\n", ...
    nnz(~robust.InlierMask), nnz(~robust.InlierMask(plantedRows)), ...
    nnz(huber.TrainingWeights < 0.5), nnz(huber.TrainingWeights(plantedRows) < 0.5));
%[text] The prediction plot compares the ordinary PLS model of the contaminated calibration with RobustPLS on the clean test samples.
comparison = patworks.plot.predicted(contaminated, test, test, Predictions={[], predict(robust, test)}, ...
    Names=["PLS", "RobustPLS"], Title="Clean test samples, models fitted with the planted errors");
%%
%[text] ## 6. What does robustness cost on clean data?
%[text] A robust model is not free. It estimates its model from part of the data, or with weights, so on a clean calibration it can lose precision compared with PLS. To see the price, the robust models are also fitted on the clean calibration, and every model is scored on the same 20 clean test samples (screening applies only to the contaminated calibration).
cleanRobust = fit(patworks.regression.RobustPLS(NumComponents=7, Seed=0), cal);
cleanHuber = fit(patworks.regression.HuberPLS(NumComponents=7), cal);
rmsep = @(model) patworks.metrics.rmse(test.Y, predict(model, test));
performance = table(["PLS"; "RobustPLS"; "HuberPLS"; "PLS after screening"], ...
    [cleanRMSEP; rmsep(cleanRobust); rmsep(cleanHuber); NaN], ...
    [contaminatedRMSEP; rmsep(robust); rmsep(huber); rmsep(screened)], ...
    'VariableNames', ["Model", "CleanCalibration", "PlantedErrors"])
%[text] Read the table across and down. Across, each row shows how much a model suffers from the planted errors; down, the first column shows what each model costs when nothing is wrong. Compare the differences with the size of the numbers: with 20 test samples, RMSEP values that differ by a few per cent are ties. If a robust model is better on the contaminated set and close to PLS on the clean set, that is its value: an insurance whose premium is the clean-data column.
%%
%[text] ## 7. Diagnose first; use robust models as a check
%[text] - Diagnostics see different errors. Spectral outliers show in Q or $T^2$; wrong reference values show only through the response residual (Cook's distance, studentized residuals, `HuberPLS` weights). Look at both.
%[text] - A flag is a question for the laboratory, not a verdict. Removing every flagged sample also removes correct, informative samples.
%[text] - Robust models are a good second opinion: fit one next to PLS, and if their predictions or coefficients disagree, find out why. Disagreement points at the samples that matter.
%[text] - A robust model is not a substitute for looking. It hides the outliers inside the fit, and the next calibration will have new ones.
%[text] - This sheet planted errors in one public data set at known rows. Real outliers are rarely so clear, and some of them carry the information the model needs most.
learnResult = struct('Name', "cornRobustCalibration", 'Status', "passed", ...
    'Metrics', struct('CalibrationRows', cal.NumSamples, 'TestRows', test.NumSamples, 'PLSComponents', 7, ...
        'PlantedErrors', numel(plantedRows), 'FlaggedSamples', numel(flagged), ...
        'PlantedFlagged', nnz(ismember(plantedRows, flagged)), ...
        'RobustOutliers', nnz(~robust.InlierMask), 'HuberDownWeighted', nnz(huber.TrainingWeights < 0.5), ...
        'CleanPLSRMSEP', cleanRMSEP, 'ContaminatedPLSRMSEP', contaminatedRMSEP, ...
        'ContaminatedRobustPLSRMSEP', rmsep(robust), 'ContaminatedHuberPLSRMSEP', rmsep(huber), ...
        'ScreenedPLSRMSEP', rmsep(screened), 'CleanRobustPLSRMSEP', rmsep(cleanRobust), ...
        'CleanHuberPLSRMSEP', rmsep(cleanHuber)), ...
    'Figures', [reference.Figure, map.Figure, cooks.Figure, comparison.Figure]);
%%
%[text] ## Recap
%[text] - A few gross errors in a calibration set, such as swapped reference values, a scaled spectrum or a spike, can bend an ordinary PLS model, and every future prediction pays for it.
%[text] - The outlier map ($T^2$ and Q) sees only the spectra; a wrong reference value shows only through the response residual, for example in Cook's distance, so look at both kinds of diagnostic.
%[text] - Some correct samples exceed a 95 % limit by chance, so a flag is a reason to check the sample and its laboratory record; removing every flagged sample also removes correct, informative ones.
%[text] - `RobustPLS` fits from the most consistent subset and `HuberPLS` down-weights large response residuals; compare them with PLS on clean data as well, because they can lose precision when nothing is wrong.
%%
%[text] ## Try this
%[text] - Plant a milder swap: exchange two samples whose moisture differs by about 0.3 % and see whether Cook's distance still finds them.
%[text] - Refit `RobustPLS` with `Alpha=0.9` and `Alpha=0.5` and compare the flagged samples and the RMSEP on the contaminated calibration.
%[text] - Plot the regression vectors of `clean` and `contaminated` with `patworks.plot.coefficients(model, cal)` and look for the spike at 1700 nm.

%[appendix]{"version":"1.0"}
%---
%[metadata:view]
%   data: {"layout":"inline"}
%---
