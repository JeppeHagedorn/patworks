function [summary, jsonText] = summarizeWorkflow(model, XTrain, YTrain, options)
    %summarizeWorkflow - One struct (and JSON) summarizing a fitted model and its checks
    %   [S, JSON] = patworks.diagnostics.summarizeWorkflow(MODEL, XCAL, YCAL)
    %   describes a fitted estimator or Pipeline: its steps, number of
    %   components and variables, calibration, CV and test metrics, an
    %   outlier triage of the calibration samples (continuous PLS only) and
    %   warnings for common problems (too few samples per LV, unstable LVs, no
    %   out-of-sample check, test error much larger than calibration error,
    %   augmentation left in the pipeline). JSON is S as JSON text. Use it to
    %   log or hand over a model in a machine-readable form; use
    %   patworks.validation.writeModelReport for a report people read.
    %
    %   Inputs:
    %       MODEL      - fitted estimator or Pipeline
    %       XCAL, YCAL - numeric calibration spectra and responses or labels
    %                    (YCAL may be [] for unsupervised models)
    %
    %   Options:
    %       XTest, YTest   - test spectra and responses or labels
    %       CrossValidation - crossValidate result (or plsPathSearch BestCV)
    %       Groups         - calibration group per sample, counted only
    %       SampleIDs, TestSampleIDs - sample names for the outlier triage
    %       Axis, AxisUnits - spectral axis, also passed to the model as
    %                        metadata (Metadata.XAxis, Metadata.XAxisUnits)
    %       ResponseUnits  - recorded in S.Data
    %       Confidence     - confidence of the T² and Q triage limits (0.95)
    %       Metadata       - metadata passed to the model (struct())
    %       PrettyJSON     - indent the JSON text (true)
    %
    %   Result S (struct):
    %       Model         - classes, task, steps (with roles), NumComponents,
    %                       MaxStableComponents, feature counts, explained
    %                       variance (%)
    %       Data          - calibration and test sample counts, groups, axis span
    %       Performance   - Calibration, CrossValidation, ExternalTest metrics;
    %                       regression entries carry RPD (reference SD /
    %                       RMSE of the same rows, RPDDenominator "rmse"),
    %                       RPDLabel (RPDC, RPDCV, RPDP), ReferenceSD,
    %                       RPDPerOutput and NumSamples; RPDCV uses the
    %                       pooled out-of-fold pairs
    %       OutlierTriage - limits and calibration rows of good-leverage
    %                       samples, spectral outliers and suspect assays
    %       Warnings      - Code, Severity, Message, Remediation per warning
    %       SchemaVersion, ToolboxVersion
    %
    %   Notes:
    %       If the outlier triage fails, S.OutlierTriage.Available is false,
    %       S.OutlierTriage.Error holds the message, a warning
    %       (patworks:diagnostics:TriageFailed) is issued and S.Warnings gets a
    %       patworks:diagnostics:TriageFailed entry; no error is raised.
    %       An error raised by the model's predict (for example an axis that
    %       does not match the fitted one) is passed on. A CrossValidation
    %       result scored with a function handle shows the handle's text as
    %       S.Performance.CrossValidation.Metric.
    %       ToolboxVersion is read from the installed toolbox (Contents.m). The metrics in S.Performance.Calibration are
    %       in-sample. Guide: docs/REPORTS.md.
    %       Formerly patworks.inspector.summarizeWorkflow; that name still works.
    %       XAxis= and XAxisUnits= are deprecated aliases of Axis= and
    %       AxisUnits= (warn once per session).
    %
    %   Example:
    %       d = patworks.datasets.load("beer");
    %       cal = d.role("calibration"); test = d.role("test");
    %       model = fit(patworks.regression.PLS(NumComponents=4), cal);
    %       [S, json] = patworks.diagnostics.summarizeWorkflow(model, cal.X, cal.Y, XTest=test.X, YTest=test.Y, Axis=d.Axis, AxisUnits="nm");
    %       disp(S.Performance.ExternalTest), disp({S.Warnings.Code}.')
    %
    %   See also patworks.validation.writeModelReport, patworks.inspector.PLSInspector,
    %   patworks.modelSelection.crossValidate

    arguments
        model
        XTrain {mustBeNumeric,mustBeReal,mustBeFinite,mustBeNonempty}
        YTrain = []
        options.XTest = []
        options.YTest = []
        options.CrossValidation = []
        options.Groups = []
        options.SampleIDs = []
        options.TestSampleIDs = []
        options.Axis double {mustBeReal,mustBeFinite} = []
        options.XAxis double {mustBeReal,mustBeFinite}   % deprecated alias of Axis
        options.AxisUnits (1,1) string = ""
        options.XAxisUnits (1,1) string   % deprecated alias of AxisUnits
        options.ResponseUnits (1,1) string = ""
        options.Confidence (1,1) double {mustBeGreaterThan(options.Confidence,0),mustBeLessThan(options.Confidence,1)} = 0.95
        options.Metadata (1,1) struct = struct()
        options.PrettyJSON (1,1) logical = true
    end
    options = patworks.internal.deprecatedOption(options, "XAxis", "Axis", "patworks.diagnostics.summarizeWorkflow", []);
    options = patworks.internal.deprecatedOption(options, "XAxisUnits", "AxisUnits", "patworks.diagnostics.summarizeWorkflow", "");
    if ~isempty(options.CrossValidation) && ~isstruct(options.CrossValidation)
        error('patworks:diagnostics:InvalidCrossValidation', ...
            'CrossValidation must be a crossValidate result struct (or plsPathSearch BestCV).');
    end

    if ~isobject(model) || ~isscalar(model) || (isprop(model, 'IsFitted') && ~model.IsFitted)
        error('patworks:diagnostics:NotFitted', ...
            'Supply a fitted PATworks estimator or Pipeline. Remember value-class syntax: fitted = model.fit(X, y).');
    end

    XTrain = patworks.internal.matrix(XTrain);
    [nCal, pRaw] = size(XTrain);

    meta = options.Metadata;
    if ~isempty(options.Axis)
        if numel(options.Axis) ~= pRaw
            error('patworks:diagnostics:AxisMismatch', 'Axis length (%d) must match XTrain width (%d).', numel(options.Axis), pRaw);
        end
        meta.XAxis = reshape(double(options.Axis), 1, pRaw);
    end
    if strlength(options.AxisUnits) > 0
        meta.XAxisUnits = options.AxisUnits;
    end

    % 1. Flatten pipeline steps & audit stochastic augmenters
    steps = flattenSteps(model);
    stepSummaries = repmat(struct('Index',0,'Class',"",'Role',""), numel(steps), 1);
    hasAugmenter = false;
    selectedCount = pRaw;
    for k = 1:numel(steps)
        st = steps{k};
        cls = string(class(st));
        role = "preprocessor";
        if k == numel(steps) && (ismethod(st, 'predict') || ...
                startsWith(cls, "patworks.decomposition.") || ...
                startsWith(cls, "patworks.multiway."))
            role = "estimator";
        elseif isa(st, 'patworks.augmentation.Augmenter')
            role = "augmenter";
            hasAugmenter = true;
        elseif startsWith(cls, "patworks.featureSelection.") || ...
                ismember(cls, ["patworks.preprocessing.RangeSelector", "patworks.preprocessing.IndexSelector"])
            role = "selector";
            if isprop(st, 'SupportMask') && ~isempty(st.SupportMask)
                selectedCount = nnz(st.SupportMask);
            elseif ismethod(st, 'getSupport')
                sup = st.getSupport();
                if islogical(sup)
                    selectedCount = nnz(sup);
                else
                    selectedCount = numel(sup);
                end
            elseif isprop(st, 'NumFeaturesOut') && st.NumFeaturesOut > 0
                selectedCount = double(st.NumFeaturesOut);
            end
        end
        stepSummaries(k) = struct('Index', k, 'Class', cls, 'Role', role);
    end

    finalEst = steps{end};
    estClass = string(class(finalEst));
    isClassification = isa(finalEst, 'patworks.classification.PLSDA') || contains(estClass, "classification");
    isPLSReg = isa(finalEst, 'patworks.regression.PLS') && ~isClassification;
    isUnsupervised = ~ismethod(finalEst, 'predict');

    numComp = NaN;
    maxStable = NaN;
    algName = "";
    expX = [];
    expY = [];
    if isprop(finalEst, 'NumComponents') && isnumeric(finalEst.NumComponents) && isscalar(finalEst.NumComponents)
        numComp = double(finalEst.NumComponents);
    elseif isprop(finalEst, 'NumComponentsFitted') && isscalar(finalEst.NumComponentsFitted)
        numComp = double(finalEst.NumComponentsFitted);
    end
    if isprop(finalEst, 'MaxStableComponents') && isscalar(finalEst.MaxStableComponents)
        maxStable = double(finalEst.MaxStableComponents);
    end
    if isprop(finalEst, 'Algorithm')
        algName = string(finalEst.Algorithm);
    end
    if isprop(finalEst, 'ExplainedXVarianceRatio') && ~isempty(finalEst.ExplainedXVarianceRatio)
        expX = round(100 * double(finalEst.ExplainedXVarianceRatio(:).'), 4);
    elseif isprop(finalEst, 'ExplainedVarianceRatio') && ~isempty(finalEst.ExplainedVarianceRatio)
        expX = round(100 * double(finalEst.ExplainedVarianceRatio(:).'), 4);
    end
    if isprop(finalEst, 'ExplainedYVarianceRatio') && ~isempty(finalEst.ExplainedYVarianceRatio)
        expY = round(100 * double(finalEst.ExplainedYVarianceRatio(:).'), 4);
    end

    modelInfo = struct( ...
        'TopLevelClass', string(class(model)), ...
        'EstimatorClass', estClass, ...
        'Task', resolveTask(isUnsupervised, isClassification), ...
        'Algorithm', algName, ...
        'NumSteps', numel(steps), ...
        'Steps', stepSummaries, ...
        'NumComponents', numComp, ...
        'MaxStableComponents', maxStable, ...
        'RawFeatureCount', pRaw, ...
        'ModeledFeatureCount', selectedCount, ...
        'ExplainedXVariancePct', expX, ...
        'CumulativeXVariancePct', sum(expX), ...
        'ExplainedYVariancePct', expY, ...
        'CumulativeYVariancePct', sum(expY));

    % 2. Data & grouping metadata
    nGroups = 0;
    if ~isempty(options.Groups)
        nGroups = numel(unique(options.Groups(:)));
    end
    nTest = 0;
    XTest = [];
    if ~isempty(options.XTest)
        XTest = patworks.internal.matrix(options.XTest);
        nTest = size(XTest, 1);
    end
    axisRange = [];
    if isfield(meta, 'XAxis') && ~isempty(meta.XAxis)
        axisRange = [min(double(meta.XAxis)), max(double(meta.XAxis))];
    end
    dataInfo = struct( ...
        'CalibrationSamples', nCal, ...
        'ExternalTestSamples', nTest, ...
        'DistinctCalibrationGroups', nGroups, ...
        'XAxisSpan', axisRange, ...
        'XAxisUnits', options.AxisUnits, ...
        'ResponseUnits', options.ResponseUnits);

    % 3. Performance metrics across Calibration, CV, and External Test
    perf = struct('Calibration', struct(), 'CrossValidation', struct(), 'ExternalTest', struct());
    warningsList = repmat(struct('Code',"",'Severity',"",'Message',"",'Remediation',""), 0, 1);

    if ~isUnsupervised && ~isempty(YTrain)
        yPredCal = callPredict(model, XTrain, meta);
        if isClassification
            accCal = patworks.metrics.evaluate(YTrain, yPredCal, Metric="accuracy");
            balCal = patworks.metrics.evaluate(YTrain, yPredCal, Metric="balancedAccuracy");
            perf.Calibration = struct('Accuracy', accCal, 'BalancedAccuracy', balCal);
        else
            yCalMat = patworks.regression.internal.responseMatrix(YTrain, nCal);
            yPredMat = double(yPredCal);
            perf.Calibration = regressionMetricsSummary(yCalMat, yPredMat, "RMSEC");
        end
    end

    hasCV = ~isempty(options.CrossValidation) && isstruct(options.CrossValidation);
    if hasCV
        cv = options.CrossValidation;
        cvEntry = struct();
        if isfield(cv, 'MeanScore'), cvEntry.MeanScore = cv.MeanScore; end
        if isfield(cv, 'PooledScore'), cvEntry.PooledScore = cv.PooledScore; end
        if isfield(cv, 'Scoring')
            scoring = cv.Scoring;
            if isa(scoring, 'function_handle'), scoring = func2str(scoring); end
            cvEntry.Metric = string(scoring);
        end
        if isfield(cv, 'FoldScores'), cvEntry.NumFolds = numel(cv.FoldScores); end
        if ~isClassification && isfield(cv, 'PooledTruth') && isfield(cv, 'PooledPredictions') && ...
                isnumeric(cv.PooledTruth) && isnumeric(cv.PooledPredictions) && ...
                ~isempty(cv.PooledTruth) && isequal(size(cv.PooledTruth), size(cv.PooledPredictions)) && ...
                all(isfinite(cv.PooledTruth), 'all') && all(isfinite(cv.PooledPredictions), 'all')
            pmCV = patworks.regression.internal.predictionMetrics(cv.PooledTruth, cv.PooledPredictions);
            cvEntry.RMSE = mean(pmCV.RMSE);
            cvEntry.RPD = mean(pmCV.RPD);
            cvEntry.RPDLabel = "RPDCV";
            cvEntry.RPDDenominator = "rmse";
            cvEntry.ReferenceSD = pmCV.ReferenceSD;
            cvEntry.RPDPerOutput = pmCV.RPD;
            cvEntry.NumSamples = pmCV.NumSamples;
            cvEntry.Bias = mean(pmCV.Bias);
            cvEntry.SEP = mean(pmCV.SEP);
            cvEntry.Syx = mean(pmCV.Syx);
            cvEntry.Slope = mean(pmCV.Slope);
            cvEntry.Intercept = mean(pmCV.Intercept);
        end
        perf.CrossValidation = cvEntry;
    end

    hasTest = (nTest > 0) && ~isempty(options.YTest) && ~isUnsupervised;
    if hasTest
        yPredTe = callPredict(model, XTest, meta);
        if isClassification
            accTe = patworks.metrics.evaluate(options.YTest, yPredTe, Metric="accuracy");
            balTe = patworks.metrics.evaluate(options.YTest, yPredTe, Metric="balancedAccuracy");
            perf.ExternalTest = struct('Accuracy', accTe, 'BalancedAccuracy', balTe);
        else
            yTeMat = patworks.regression.internal.responseMatrix(options.YTest, nTest);
            perf.ExternalTest = regressionMetricsSummary(yTeMat, double(yPredTe), "RMSEP");
            if isfield(perf.Calibration, 'RMSE') && perf.Calibration.RMSE > 0
                perf.ExternalTest.OverfitRatio = perf.ExternalTest.RMSE / perf.Calibration.RMSE;
            end
        end
    end

    % 4. Three-way outlier triage for continuous PLS regression
    triageSummary = struct('Available', false);
    if isPLSReg && ~isempty(YTrain)
        try
            triage = patworks.diagnostics.internal.outlierTriage(model, XTrain, YTrain, ...
                XTest=ternary(hasTest, XTest, []), YTest=ternary(hasTest, options.YTest, []), ...
                Confidence=options.Confidence, SampleIDs=options.SampleIDs, ...
                TestSampleIDs=options.TestSampleIDs, Metadata=meta);
            T = triage.TriageTable;
            calMask = T.Cohort == "calibration";
            goodLevIdx = T.OriginalRow(calMask & T.Archetype == "good-leverage").';
            specOutIdx = T.OriginalRow(calMask & T.Archetype == "spectral-residual").';
            cookSusIdx = T.OriginalRow(calMask & T.Archetype == "influential-assay-suspect").';
            triageSummary = struct( ...
                'Available', true, ...
                'Confidence', options.Confidence, ...
                'Limits', triage.Limits, ...
                'GoodLeverageAnchors', goodLevIdx, ...
                'SpectralResidualAnomalies', specOutIdx, ...
                'InfluentialAssaySuspects', cookSusIdx);
            if ~isempty(cookSusIdx)
                warningsList(end+1, 1) = makeWarning( ...
                    "patworks:diagnostics:InfluentialAssaySuspects", "warning", ...
                    sprintf('%d calibration sample(s) show high Cook''s D and studentized Y discrepancy (1-based rows: %s).', ...
                        numel(cookSusIdx), mat2str(cookSusIdx)), ...
                    "Audit reference laboratory assays and sample-ID alignment before adding components or discarding spectra.");
            end
            if ~isempty(goodLevIdx)
                warningsList(end+1, 1) = makeWarning( ...
                    "patworks:diagnostics:GoodLeverageAnchorsPresent", "info", ...
                    sprintf('%d high-T^2 sample(s) sit cleanly on the inner relation (rows: %s).', ...
                        numel(goodLevIdx), mat2str(goodLevIdx)), ...
                    "Retain good-leverage extreme concentration anchors; do not remove based on T^2 alone.");
            end
        catch triageError
            triageSummary.Error = string(triageError.message);
            warning('patworks:diagnostics:TriageFailed', ...
                'Outlier triage failed and was skipped: %s', triageError.message);
            warningsList(end+1, 1) = makeWarning( ...
                "patworks:diagnostics:TriageFailed", "warning", ...
                "Outlier triage failed: " + string(triageError.message), ...
                "Check the model, responses and metadata passed to summarizeWorkflow.");
        end
    end

    % 5. Automated chemometric guardrail checks
    if hasAugmenter
        warningsList(end+1, 1) = makeWarning( ...
            "patworks:diagnostics:ActiveAugmenterInPipeline", "error", ...
            "Fitted pipeline contains a stochastic patworks.augmentation.Augmenter step.", ...
            "Strip augmentation steps before deployment prediction or explainability analysis.");
    end
    if isfinite(numComp) && nCal < 4 * numComp
        warningsList(end+1, 1) = makeWarning( ...
            "patworks:diagnostics:HighComplexityRatio", "warning", ...
            sprintf('Calibration sample-to-component ratio (%d / %d = %.1f) is below 4:1.', nCal, numComp, nCal/numComp), ...
            "Verify retained components with grouped/chronological cross-validation and ScoreTolerance parsimony.");
    end
    if isfinite(maxStable) && isfinite(numComp) && maxStable < numComp
        warningsList(end+1, 1) = makeWarning( ...
            "patworks:diagnostics:UnstableLatentComponents", "warning", ...
            sprintf('Only %d of %d requested latent components are numerically stable.', maxStable, numComp), ...
            "Refit with NumComponents <= MaxStableComponents.");
    end
    if ~isUnsupervised && ~hasCV && ~hasTest
        warningsList(end+1, 1) = makeWarning( ...
            "patworks:diagnostics:MissingValidationCohort", "warning", ...
            "Only in-sample calibration metrics are present (no CrossValidation or XTest/YTest supplied).", ...
            "Evaluate out-of-sample error with grouped/forward crossValidate, nestedValidate, or an independent lot holdout.");
    end
    if isfield(perf.ExternalTest, 'OverfitRatio') && perf.ExternalTest.OverfitRatio > 2.0
        warningsList(end+1, 1) = makeWarning( ...
            "patworks:diagnostics:LargeGeneralizationGap", "warning", ...
            sprintf('External RMSEP is %.2fx larger than calibration RMSEC.', perf.ExternalTest.OverfitRatio), ...
            "Check for excess latent components, lot/instrument drift, or ungrouped replicate leakage.");
    end

    summary = struct( ...
        'SchemaVersion', "patworks.workflowSummary.v1", ...
        'ToolboxVersion', patworks.report.internal.toolboxVersion(), ...
        'Model', modelInfo, ...
        'Data', dataInfo, ...
        'Performance', perf, ...
        'OutlierTriage', triageSummary, ...
        'Warnings', warningsList);

    if nargout > 1
        if options.PrettyJSON
            jsonText = string(jsonencode(summary, PrettyPrint=true));
        else
            jsonText = string(jsonencode(summary));
        end
    end
end

function steps = flattenSteps(obj)
    if isa(obj, 'patworks.Pipeline')
        steps = {};
        for i = 1:numel(obj.Steps)
            steps = [steps, flattenSteps(obj.Steps{i})]; %#ok<AGROW>
        end
    else
        steps = {obj};
    end
end

function task = resolveTask(isUnsup, isClass)
    if isUnsup
        task = "unsupervised";
    elseif isClass
        task = "classification";
    else
        task = "regression";
    end
end

function out = callPredict(model, X, meta)
    if isempty(fieldnames(meta))
        out = model.predict(X);
        return
    end
    try
        out = model.predict(X, Metadata=meta);
    catch problem
        % Only a model whose predict takes no Metadata option is retried
        % without it; any other error is the caller's to see.
        if ~rejectsOptions(problem)
            rethrow(problem);
        end
        out = model.predict(X);
    end
end

function tf = rejectsOptions(problem)
    % As Pipeline: predict does not accept the Metadata name-value option.
    identifier = string(problem.identifier);
    tf = any(identifier == ["MATLAB:TooManyInputs", "MATLAB:maxrhs"]) || ...
        contains(identifier, ["NameValue", "nameValue", "UnrecognizedParameter", ...
        "InvalidParameter"]);
end

function m = regressionMetricsSummary(yTrue, yPred, label)
    pm = patworks.regression.internal.predictionMetrics(yTrue, yPred);
    rmseVal = mean(pm.RMSE);
    maeVal = mean(pm.MAE);
    r2Val = mean(pm.R2);
    biasVal = mean(pm.Bias);
    sepVal = mean(pm.SEP);
    syxVal = mean(pm.Syx);
    slopeVal = mean(pm.Slope);
    interceptVal = mean(pm.Intercept);
    % RPD per response, then averaged like the other metrics: pooling the
    % SD over all response columns mixed their levels into the spread.
    rpdVal = mean(pm.RPD);
    m = struct('Label', label, 'RMSE', rmseVal, 'MAE', maeVal, ...
        'R2', r2Val, 'Bias', biasVal, 'SEP', sepVal, 'Syx', syxVal, ...
        'Slope', slopeVal, 'Intercept', interceptVal, 'RPD', rpdVal, ...
        'RPDLabel', replace(label,"RMSE","RPD"), 'RPDDenominator', "rmse", ...
        'ReferenceSD', pm.ReferenceSD, ...
        'RPDPerOutput', pm.RPD, 'NumSamples', pm.NumSamples);
end

function w = makeWarning(code, sev, msg, fix)
    w = struct('Code', code, 'Severity', sev, 'Message', msg, 'Remediation', fix);
end

function v = ternary(cond, a, b)
    if cond, v = a; else, v = b; end
end
