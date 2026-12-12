function states = diagnosticsStates()
    %diagnosticsStates - Gallery states of the Diagnostics app window
    %   STATES = appGallery.diagnosticsStates() returns the gallery states of
    %   this window as a struct array of appGallery.entry elements; see
    %   appGalleryStates for the fields. One file per window, so that the
    %   builders of different windows do not edit the same file.
    %
    %   Example:
    %       states = appGallery.diagnosticsStates();
    %       disp([states.Name].')
    %
    %   See also appGalleryStates, appGallery.entry

    states = [ ...
        appGallery.entry("diagnostics-pls-triage", ...
            "Diagnostics window on beer with a PLS model of 4 components fitted on the 40 calibration rows: Williams plot (leverage against studentized residual, coral |2| lines), predicted vs reference with the test rows as squares, the Q contributions of a selected test sample over the axis against the calibration range, and the sample table most atypical first; one sample flagged with its statistics as the reason.", ...
            "app", @appGallery.beerData, @(data, position) plsTriageState(data, position))
        appGallery.entry("diagnostics-pls-shapley", ...
            "The same PLS model after Compute Shapley for the selected test sample: Shapley values as steps over 24 contiguous wavelength intervals with the mean |SHAP| of the explained rows in grey; the subtitle shows base + sum = prediction; T² vs Q map labelled 'PLS · 4 LV T²'.", ...
            "app", @appGallery.beerData, @(data, position) plsShapleyState(data, position))
        appGallery.entry("diagnostics-pls-scores", ...
            "The same PLS model with the scores of components 1 and 3 (sidebar: Score components; X and Y step them) and their 95 % Hotelling T² ellipses for two components: dashed the calibration limit for the calibration circles, dotted the prediction limit for the test squares, both in the legend; three samples selected (ringed in both plots and the table, the current one named); the lower plot shows the X and Y variance explained per LV and cumulatively, on the calibration rows.", ...
            "app", @appGallery.beerData, @(data, position) plsScoresState(data, position))
        appGallery.entry("diagnostics-pls-qq", ...
            "The same PLS model with the residual Q-Q plot below: the studentized residuals e/(s√(1−h)) of the 40 calibration rows against standard normal quantiles at the Blom positions (i−3/8)/(n+1/4), the grey dashed line through the quartiles, and the two selected calibration samples ringed; the residuals view above and the Williams plot ring the same selection.", ...
            "app", @appGallery.beerData, @(data, position) plsQQState(data, position))
        appGallery.entry("diagnostics-lssvm", ...
            "A model without latent variables: LS-SVM on beer. The sample map shows its dual coefficients per calibration row (support vectors in blue), the triage maps say why they are not available, and the lower plot shows the permutation importance of the wavelength intervals after Compute importance.", ...
            "app", @appGallery.beerData, @(data, position) lssvmState(data, position))
        appGallery.entry("diagnostics-simca", ...
            "A classifier: SIMCA on iris (every fifth row a test row). The sample map shows T²/T²lim against Q/Qlim of the versicolor class model with the class limits at 1 (coral), coloured by class membership; the class-distance plot and the misclassified rows first in the table.", ...
            "app", @irisWithTest, @(data, position) simcaState(data, position))
        appGallery.entry("diagnostics-dense", ...
            "Opening time on 500 x 2000 synthetic NIR spectra (400 calibration, 100 test) with a PLS model of 6 components: Williams plot, predictions, the model-input spectra of every calibration row in grey (none left out) and the table; window-timings.csv has the open time (budget 3 s).", ...
            "app", @denseData, @(data, position) denseState(data, position))
        ];
end

function app = openDiagnostics(position, varargin)
    app = patworks.app.Diagnostics(varargin{:}, Position=position, Visible="off");
end

function app = plsTriageState(data, position)
    cal = data.role("calibration");
    fitted = fit(patworks.regression.PLS(NumComponents=4), cal, cal.Y(:, 1));
    app = openDiagnostics(position, fitted, data);
    test = find(lower(string(data.Samples.Role)) == "test");
    selectSample(app, test(5));
    showDrill(app, "qcontrib");
    flag(app, test(5));
end

function app = plsShapleyState(data, position)
    cal = data.role("calibration");
    fitted = fit(patworks.regression.PLS(NumComponents=4), cal, cal.Y(:, 1));
    app = openDiagnostics(position, fitted, data);
    test = find(lower(string(data.Samples.Role)) == "test");
    showMap(app, "t2q");
    setExplain(app, "Permutations", 8);
    selectSample(app, test(3));
    computeShapley(app);
end

function app = plsScoresState(data, position)
    cal = data.role("calibration");
    fitted = fit(patworks.regression.PLS(NumComponents=4), cal, cal.Y(:, 1));
    app = openDiagnostics(position, fitted, data);
    test = find(lower(string(data.Samples.Role)) == "test");
    showComponents(app, [1 3]);
    selectSamples(app, [3; 17; test(2)]);
    showDrill(app, "variance");
end

function app = plsQQState(data, position)
    cal = data.role("calibration");
    fitted = fit(patworks.regression.PLS(NumComponents=4), cal, cal.Y(:, 1));
    app = openDiagnostics(position, fitted, data);
    calRows = find(lower(string(data.Samples.Role)) == "calibration");
    showPredictions(app, "residuals");
    selectSamples(app, calRows([5 21]));
    showDrill(app, "qq");
end

function app = lssvmState(data, position)
    cal = data.role("calibration");
    fitted = fit(patworks.regression.LSSVM(Gamma=10), cal, cal.Y(:, 1));
    app = openDiagnostics(position, fitted, data);
    setExplain(app, "Repeats", 3);
    computeImportance(app);
end

function app = simcaState(data, position)
    cal = data.role("calibration");
    fitted = fit(patworks.classification.SIMCA(NumComponents=2), cal, string(cal.classLabels()));
    app = openDiagnostics(position, fitted, data);
    setClass(app, "versicolor");
end

function app = denseState(data, position)
    cal = data.role("calibration");
    fitted = fit(patworks.regression.PLS(NumComponents=6), cal, cal.Y(:, 1));
    app = openDiagnostics(position, fitted, data);
    showDrill(app, "spectrum");
end

function d = irisWithTest()
    d = patworks.datasets.load("iris");
    samples = d.Samples;
    samples.Role = repmat("calibration", d.NumSamples, 1);
    samples.Role(5:5:end) = "test";
    d = patworks.SpectralData(d.X, Axis=d.Axis, Samples=samples, Name="iris");
end

function d = denseData()
    d = appGallery.syntheticSpectra(500, 2000);
    samples = d.Samples;
    roles = repmat("calibration", d.NumSamples, 1);
    roles(5:5:end) = "test";
    samples.Role = roles;
    d = patworks.SpectralData(d.X, Axis=d.Axis, AxisName=d.AxisName, AxisUnits=d.AxisUnits, Y=d.Y, ...
        ResponseNames=d.ResponseNames, Samples=samples, Name=d.Name);
end
