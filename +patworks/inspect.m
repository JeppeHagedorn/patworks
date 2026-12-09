function inspector = inspect(model, data, options)
    %inspect - Explore a fitted PCA or PLS model in linked interactive figures
    %   INSPECTOR = patworks.inspect(MODEL,D) opens the inspector for a fitted
    %   PCA or PLS model (or a Pipeline ending in one) on the SpectralData D
    %   and draws its standard figures, one window per view: scores (with
    %   menus and Previous/Next buttons for the components), loadings,
    %   explained variance, T²/Q distances, spectra, the regression views of
    %   a PLS model and a diagnostic scatter whose axes and colour are chosen
    %   from menus (any two of scores, T², Q, leverage, studentized residual,
    %   Cook's distance, measured, predicted, residual and the columns of the
    %   sample table). Clicking a sample selects it in every figure;
    %   INSPECTOR.Selection lists the selected samples.
    %
    %   D is split by its Samples.Role column into calibration, test and
    %   validation rows (all rows are calibration rows when there is no
    %   Role); the model's limits come from the calibration rows. Nothing is
    %   refitted.
    %
    %   Options:
    %       Confidence   - level of the T², Q, leverage and studentized
    %                      residual limits (0.95)
    %       ColorBy      - colour of the scores, distances and spectra: "y",
    %                      a response name or a column of D.Samples
    %       Visible      - "on" or "off" (figures for export); default the
    %                      default figure visibility, normally "on"
    %       ShowControls - menus and buttons ([] = only on visible figures)
    %
    %   Use the patworks.plot functions for single figures in scripts and
    %   reports; use the inspector to explore. Everything a click or a menu
    %   does has a method: select, setScoreComponents, setDiagnosticAxes,
    %   diagnostics.
    %
    %   Example:
    %       d = patworks.datasets.load("beer");
    %       model = fit(patworks.regression.PLS(NumComponents=4), d.role("calibration"));
    %       inspector = patworks.inspect(model, d, Visible="off");
    %       T = diagnostics(inspector);                       % one row per sample
    %       select(inspector, T.SampleID(T.CooksDistance > 4/40));   % 40 calibration rows
    %       inspector.Selection
    %       closeFigures(inspector);
    %
    %   See also patworks.inspector.PLSInspector,
    %   patworks.inspector.PCAInspector, patworks.plot.scores
    arguments
        model
        data
        options.Confidence (1,1) {mustBeNumeric,mustBeReal,mustBeFinite, ...
            mustBeGreaterThan(options.Confidence,0),mustBeLessThan(options.Confidence,1)} = 0.95
        options.ColorBy = []
        options.Visible {patworks.internal.mustBeOnOff} = get(groot,'DefaultFigureVisible')
        options.ShowControls = []
    end
    estimator = patworks.inspector.internal.finalEstimator(model);
    kind = patworks.outliers.internal.modelKind(estimator);
    isClassifier = isa(estimator,'patworks.classification.PLSDA') || ...
        isa(estimator,'patworks.decomposition.RotatedPredictor') && estimator.BaseKind == "plsda";
    if kind == "pca"
        inspector = patworks.inspector.PCAInspector(model,data,Confidence=options.Confidence);
    elseif kind == "pls" && ~isClassifier
        inspector = patworks.inspector.PLSInspector(model,data,Confidence=options.Confidence);
    else
        error('patworks:estimator:UnsupportedModel', ...
            'patworks.inspect takes a fitted PCA or PLS regression model, or a Pipeline ending in one.');
    end
    names = string(fieldnames(inspector.Datasets)).';
    inspector.inspect(names,ColorBy=options.ColorBy,Visible=options.Visible, ...
        ShowControls=options.ShowControls);
end
