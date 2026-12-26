%[text] # Beer influence diagnostics: which beers are unusual, and why?
%[text] An unusual sample is a question, not a verdict. This sheet asks three different questions of a PLS model for beer extract: which beers lie far from the others *within* the model (Hotelling $T^2$), which have spectral structure the model does not describe (Q residual), and which calibration beers would change the regression if left out (Cook's distance). Then it looks at where in the spectrum the most unusual test beer differs. No beer is removed: the diagnostics tell you where to look, not what to delete.
%[text] Data: visible/NIR spectra of 60 beers (400–2250 nm) with original extract in % Plato, from Nørgaard et al., *Applied Spectroscopy* 54 (2000) 413–419, with the authors' 40/20 calibration/test split.
%[text:tableOfContents]{"heading":"Outline"}
%%
%[text] ## 1. Load the study and fit a four-LV model
%[text] The model is Savitzky-Golay smoothing, mean centring and PLS with four latent variables, fitted on the 40 calibration beers. Four LVs is a fixed choice for illustration; both distances depend on it, and on the preprocessing.
d = patworks.datasets.load("beer");
cal = d.role("calibration");
test = d.role("test");

numLVs = 4;
template = patworks.Pipeline({patworks.preprocessing.SavGol(Window=11, PolyOrder=2), ...
    patworks.preprocessing.MeanCenter(), patworks.regression.PLS(NumComponents=numLVs, Scale=false)});
model = fit(template, cal);
%%
%[text] ## 2. Which beers are unusual, and in what way?
%[text] Every beer is projected onto the model. $T^2$ (horizontal) measures how far its scores lie from the centre of the calibration scores, in units of their spread: an extreme but well-described beer. $Q$ (vertical) is the squared residual left after the model has reconstructed the spectrum: something the model has not seen. The dashed 95 % limits are set on the calibration beers and are meant for new beers. A calibration beer helped to set them, so it lies above a limit by chance less often than one time in twenty (above the $T^2$ line about one time in a hundred with 40 beers and 4 LVs). A calibration beer beyond a line therefore deserves the same look as a test beer. The 95 % $T^2$ limit for the calibration beers themselves is lower and is returned as `outlierPlot.Info.T2CalibrationLimit`. Test beers above the $Q$ limit deserve a look before their predictions are trusted.
outlierPlot = patworks.plot.outlierMap(model, d, ColorBy="role");
outlierPlot.Info.Quadrants
%%
%[text] ## 3. Which calibration beers steer the regression?
%[text] $T^2$ and $Q$ look only at the spectra. Cook's distance also uses the extract values: it measures how much all fitted values move when one calibration beer is left out. A beer can be extreme in $T^2$ yet harmless (it lies on the trend), or ordinary in $T^2$ yet influential (its extract does not match its spectrum). The 4/n line is a screening rule of thumb, not a test. Cook's distance exists only for the samples the model was fitted on.
cooksPlot = patworks.plot.distances(model, cal, Statistic="cooks");
%%
%[text] ## 4. Where does the most unusual test beer differ?
%[text] The $Q$ contributions split one beer's $Q$ residual over the wavelengths; they add up to its $Q$. The grey line is the average contribution of the calibration beers. A peak in a narrow band points to something chemical or instrumental at that wavelength; contributions spread over the opaque water region (shaded) point to noise. A large contribution is a reason to investigate the sample and its measurement, not proof of a cause.
testStats = outlierPlot.Data(d.Samples.Role == "test", :);
[~, worstRow] = max(testStats.Q);
worst = testStats.SampleID(worstRow);
contributionPlot = patworks.plot.contributions(model, d, worst, Exclude=[1330 2250]);
%[text] Is this beer also badly predicted? Unusual spectra and large prediction errors are different things; compare its error with the typical test error.
flagged = test.where("SampleID", worst);
testRMSE = patworks.metrics.rmse(test.Y, predict(model, test));
table(worst, testStats.Q(worstRow), testStats.Quadrant(worstRow), flagged.Y, predict(model, flagged), ...
    testRMSE, 'VariableNames', ["Sample", "Q", "Quadrant", "Reference", "Predicted", "TestRMSE"])

learnResult = struct('Name', "beerInfluenceDiagnostics", 'Status', "passed", ...
    'Metrics', struct('CalibrationRows', cal.NumSamples, 'TestRows', test.NumSamples, ...
        'Variables', cal.NumVariables, 'IllustrativeComponents', numLVs, ...
        'HighestQTestSample', worst, 'HighestQ', contributionPlot.Info.Total, ...
        'QLimit', outlierPlot.Info.QLimit, 'CooksAboveScreeningLine', cooksPlot.Info.NumOutside, ...
        'TestRMSE', testRMSE), ...
    'Figures', [outlierPlot.Figure, cooksPlot.Figure, contributionPlot.Figure]);
%%
%[text] ## Recap
%[text] - Hotelling $T^2$ flags samples that are extreme but well described by the model; the Q residual flags spectral structure the model does not describe.
%[text] - Cook's distance also uses the reference values and exists only for calibration samples: it measures how much the fitted values move when one sample is left out, and the 4/n line is a screening rule, not a test.
%[text] - The 95 % limits are set on the calibration samples and meant for new ones: a calibration sample lies above a limit by chance less often than one time in twenty (above the $T^2$ line of this map about one time in a hundred), so calibration samples beyond a line deserve a look too.
%[text] - Q contributions show where in the spectrum a sample differs, and an unusual spectrum is not the same as a large prediction error; diagnostics say where to look, not what to delete.
%%
%[text] ## Try this
%[text] - Draw `patworks.plot.contributions(model, d, worst, Statistic="t2")`. Which wavelengths make this beer extreme *within* the model, and are they the same as those behind its $Q$?
%[text] - Refit with 2 and with 6 LVs. Which beers move from the $Q$ axis to the $T^2$ axis as LVs are added, and why?
%[text] - Leave out the calibration beer with the largest Cook's distance, refit, and predict the test set. How much does the test error change? Is that a reason to remove it?

%[appendix]{"version":"1.0"}
%---
%[metadata:view]
%   data: {"layout":"inline"}
%---
