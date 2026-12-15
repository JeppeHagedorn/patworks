function states = modelStates()
    %modelStates - Gallery states of the Model app window
    %   STATES = appGallery.modelStates() returns the gallery states of this
    %   window as a struct array of appGallery.entry elements; see
    %   appGalleryStates for the fields. One file per window, so that the
    %   builders of different windows do not edit the same file.
    %
    %   Example:
    %       states = appGallery.modelStates();
    %       disp([states.Name].')
    %
    %   See also appGalleryStates, appGallery.entry

    states = [ ...
        appGallery.entry("model-pls-cv", ...
            "Model window on beer (recipe RangeSelector 1100-1850 nm, SNV) after Run cross-validation: PLS, RMSECV (solid) and RMSEC (dashed) over 1-10 components with the fold range, lowest RMSECV and van der Voet marked, 4 components chosen; predicted vs reference with CV predictions for calibration, test rows predicted by the calibration model.", ...
            "app", @appGallery.beerData, @(data, position) modelCVState(data, position))
        appGallery.entry("model-test-cohort", ...
            "The same PLS model with test sample 45 clicked (ringed in both plots, named in the status bar) and residuals against the sample row.", ...
            "app", @appGallery.beerData, @(data, position) modelTestCohortState(data, position))
        appGallery.entry("model-lssvm-cv", ...
            "Another kind of model from the same window: LS-SVM (rbf) on beer, RMSECV against Gamma on a log axis (13 values), no van der Voet row.", ...
            "app", @appGallery.beerData, @(data, position) modelLSSVMState(data, position))
        appGallery.entry("model-lssvm-2d", ...
            "2-D tuning: LS-SVM (rbf) on beer with Gamma × KernelScale (13 × 9 = 117 pairs) after Run cross-validation; heatmap of the RMSECV (viridis, colour bar), the lowest pair marked and chosen (framed), the Gamma axis across and the kernel scale up; the 2-D rows in the sidebar.", ...
            "app", @appGallery.beerData, @(data, position) modelLSSVM2DState(data, position))
        ];
end

function app = openModel(position, varargin)
    app = patworks.app.Model(varargin{:}, Position=position, Visible="off");
end

function app = modelCVState(data, position)
    % Beer is Vis-NIR (400-2250 nm): keep the NIR range 1100-1850 nm (no
    % visible part, not the noisy high-absorbance end), then SNV.
    recipe = patworks.Pipeline({patworks.preprocessing.RangeSelector(Start=1100, End=1850), ...
        patworks.preprocessing.SNV()});
    app = openModel(position, data, Recipe=recipe);
    runCrossValidation(app);
    setValue(app, 4);
end

function app = modelTestCohortState(data, position)
    app = modelCVState(data, position);
    residualsAgainst(app, "sample");
    highlightSample(app, 45);
end

function app = modelLSSVMState(data, position)
    app = openModel(position, data, Estimator="LSSVM");
    runCrossValidation(app);
end

function app = modelLSSVM2DState(data, position)
    app = openModel(position, data, Estimator="LSSVM");
    setTuning2D(app, true);
    runCrossValidation(app);
    useSuggestion(app, "lowest");
end
