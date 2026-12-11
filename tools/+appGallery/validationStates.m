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
            "Validation window on beer for a fitted PLS (SNV, 4 components) with its cross-validation: predicted vs reference with CV predictions for the 40 calibration rows and the 20 test rows predicted by the fitted model (1:1 line), residuals, test sample 45 clicked; the statistics table under the plots (RMSEC, RMSECV, RMSEP with N, bias, SEP, R², slope, intercept, Syx).", ...
            "app", @beerModels, @(inputs, position) predictionState(inputs, position))
        appGallery.entry("validation-compare", ...
            "The same model compared with a 2-component baseline on the test rows (pairedModelComparison): absolute error of the baseline against this model with the equal-error line, and the RMSE, MAE and bias of both with their differences under it.", ...
            "app", @beerModels, @(inputs, position) compareState(inputs, position))
        appGallery.entry("validation-method-performance", ...
            "Method performance of the test rows (assessMethodPerformance, ReportID = SampleID, error limit 1): the conclusion, error against the reference with the limits, precision by scope (N/E without replicates), the criteria table and the tested-levels table.", ...
            "app", @beerModels, @(inputs, position) performanceState(inputs, position))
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
