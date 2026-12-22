function states = validationStates()
    %validationStates - Gallery states of the Validation app window
    %   STATES = appGallery.validationStates() returns the gallery states of
    %   this window as a struct array of appGallery.entry elements; see
    %   appGalleryStates for the fields. One file per window, so that the
    %   builders of different windows do not edit the same file.
    %
    %   Example:
    %       states = appGallery.validationStates();
    %       disp([states.Name].')
    %
    %   See also appGalleryStates, appGallery.entry

    states = [ ...
        appGallery.entry("validation-prediction", ...
            "Validation window on beer for a fitted PLS (SNV, 4 components) with its cross-validation: predicted vs reference with CV predictions for the 40 calibration rows and the 20 test rows predicted by the fitted model (1:1 line), residuals, test sample 45 clicked; the statistics table under the plots (RMSEC, RMSECV, RMSEP with N, bias, SEP, R², slope, intercept, Syx, the reference SD and RPD as SD/RMSE, labelled RPDC, RPDCV or RPDP).", ...
            "app", @beerModels, @(inputs, position) predictionState(inputs, position))
        appGallery.entry("validation-compare", ...
            "The same model compared with a 2-component baseline on the test rows (pairedModelComparison): absolute error of the baseline against this model with the equal-error line, and the RMSE, MAE and bias of both with their differences under it.", ...
            "app", @beerModels, @(inputs, position) compareState(inputs, position))
        appGallery.entry("validation-method-performance", ...
            "Method performance of the test rows (assessMethodPerformance, ReportID = SampleID, error limit 1): the conclusion, error against the reference with the limits, precision by scope (N/E without replicates), the criteria table and the tested-levels table.", ...
            "app", @beerModels, @(inputs, position) performanceState(inputs, position))
        appGallery.entry("validation-classifier", ...
            "A fitted PLS-DA (2 LV) on iris with every fifth row a test row and its cross-validation: LV 1 vs LV 2 scores by true class (test rows squares), the confusion matrix and per-class report of the test rows, and the statistics per cohort (fit, CV, test: accuracy, balanced accuracy, macro F1).", ...
            "app", @irisModels, @(inputs, position) classifierState(inputs, position))
        appGallery.entry("validation-classifier-compare", ...
            "The same PLS-DA compared with a 1-LV baseline on the test rows: both confusion matrices side by side, McNemar's test under them (pairedClassifierComparison: b, c, exact p and mid-p) with the accuracy, balanced accuracy and MCC of both and their differences, and the table of both models (accuracy, balanced accuracy, macro F1, MCC).", ...
            "app", @irisModels, @(inputs, position) classifierCompareState(inputs, position))
        appGallery.entry("validation-simca", ...
            "A fitted SIMCA on the same iris rows: the Coomans plot of versicolor vs virginica with the class limits, and the per-class-model confusion of the test rows (a row may be accepted by several class models or none).", ...
            "app", @irisModels, @(inputs, position) simcaState(inputs, position))
        ];
end

function inputs = beerModels()
    % The beer data, a fitted PLS with its CV, and a smaller PLS as baseline.
    data = appGallery.beerData();
    cal = data.role("calibration");
    model = patworks.Pipeline({patworks.preprocessing.SNV(), patworks.regression.PLS(NumComponents=4)});
    splits = patworks.modelSelection.makeSplits(cal.NumSamples, Method="venetian", NumFolds=5);
    inputs = struct('Data', data, 'Fitted', fit(model, cal), ...
        'CV', patworks.modelSelection.crossValidate(model, cal, cal.Y(:, 1), Splits=splits, ...
        Scoring="rmse", NJobs=1), ...
        'Baseline', fit(patworks.Pipeline({patworks.preprocessing.SNV(), ...
        patworks.regression.PLS(NumComponents=2)}), cal));
end

function app = openValidation(inputs, position, varargin)
    app = patworks.app.Validation(inputs.Fitted, inputs.Data, 'CV', inputs.CV, 'Baseline', inputs.Baseline, ...
        varargin{:}, Position=position, Visible="off");
end

function app = predictionState(inputs, position)
    app = openValidation(inputs, position);
    highlightSample(app, 45);
end

function app = compareState(inputs, position)
    app = openValidation(inputs, position);
    showView(app, "compare");
end

function app = performanceState(inputs, position)
    app = openValidation(inputs, position, ErrorLimit=1, NumSimulations=0);
    showView(app, "methodPerformance");
end

function inputs = irisModels()
    % Iris with every fifth row a test row; a PLS-DA with its CV, a smaller one and a SIMCA.
    data = patworks.datasets.load("iris");
    samples = data.Samples;
    samples.Role = repmat("calibration", data.NumSamples, 1);
    samples.Role(5:5:end) = "test";
    data = patworks.SpectralData(data.X, Axis=data.Axis, Samples=samples, Name="iris");
    cal = data.role("calibration");
    model = patworks.Pipeline({patworks.classification.PLSDA(NumComponents=2)});
    splits = patworks.modelSelection.makeSplits(cal.NumSamples, Method="venetian", NumFolds=5);
    inputs = struct('Data', data, 'Fitted', fit(model, cal), ...
        'CV', patworks.modelSelection.crossValidate(model, cal, cal.classLabels(), Splits=splits, ...
        Scoring="balancedAccuracy", NJobs=1), ...
        'Baseline', fit(patworks.Pipeline({patworks.classification.PLSDA(NumComponents=1)}), cal), ...
        'SIMCA', fit(patworks.Pipeline({patworks.classification.SIMCA(NumComponents=2, NJobs=1)}), cal));
end

function app = classifierState(inputs, position)
    app = openValidation(inputs, position);
end

function app = classifierCompareState(inputs, position)
    app = openValidation(inputs, position);
    showView(app, "compare");
end

function app = simcaState(inputs, position)
    app = patworks.app.Validation(inputs.SIMCA, inputs.Data, Position=position, Visible="off");
    setClassPair(app, "versicolor", "virginica");
end
