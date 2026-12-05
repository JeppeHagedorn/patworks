function [summary, jsonText] = summarizeWorkflow(model, XTrain, YTrain, options)
    %summarizeWorkflow - Produce a deterministic JSON-ready workflow audit for agents and reports
    %   [S, JSON] = patworks.inspector.summarizeWorkflow(MODEL, XTRAIN, YTRAIN)
    %   inspects a fitted PATworks estimator or Pipeline and returns a
    %   compact, handle-free struct S (and formatted JSON string when
    %   requested) summarizing pipeline steps, latent complexity, feature
    %   retention, calibration/CV/external metrics, 3-way outlier archetypes,
    %   and automated chemometric guardrail warnings.
    %
    %   Options:
    %       XTest         - Optional external test predictor matrix
    %       YTest         - Optional external test response matrix/labels
    %       CVResult      - Optional crossValidate / plsPathSearch BestCV struct
    %       Groups        - Optional calibration batch/specimen group vector
    %       SampleIDs     - Optional calibration sample identifiers
    %       TestSampleIDs - Optional external test sample identifiers
    %       XAxis         - Optional physical spectral coordinates (1-by-P)
    %       XAxisUnits    - Optional spectral coordinate unit string
    %       ResponseUnits - Optional response unit string
    %       Confidence    - Confidence level for T^2 / Q triage (default 0.95)
    %       Metadata      - Static pipeline metadata struct (default struct())
    %       PrettyJSON    - Pretty-print JSON second output (default true)
    %
    %   See also patworks.inspector.PLSInspector,
    %       patworks.plotting.OutlierTriagePlot, patworks.validation.writeModelReport

    arguments
        model
        XTrain {mustBeNumeric,mustBeReal,mustBeFinite,mustBeNonempty}
        YTrain = []
        options.XTest = []
        options.YTest = []
        options.CVResult = []
        options.Groups = []
        options.SampleIDs = []
        options.TestSampleIDs = []
        options.XAxis double {mustBeReal,mustBeFinite} = []
        options.XAxisUnits (1,1) string = ""
        options.ResponseUnits (1,1) string = ""
        options.Confidence (1,1) double {mustBeGreaterThan(options.Confidence,0),mustBeLessThan(options.Confidence,1)} = 0.95
        options.Metadata (1,1) struct = struct()
        options.PrettyJSON (1,1) logical = true
    end

    if ~isobject(model) || ~isscalar(model) || (isprop(model, 'IsFitted') && ~model.IsFitted)
        error('patworks:inspector:NotFitted', ...
            'Supply a fitted PATworks estimator or Pipeline. Remember value-class syntax: fitted = model.fit(X, y).');
    end

    XTrain = patworks.internal.matrix(XTrain);
    [nCal, pRaw] = size(XTrain);

    meta = options.Metadata;
    if ~isempty(options.XAxis)
        if numel(options.XAxis) ~= pRaw
            error('patworks:inspector:AxisMismatch', 'XAxis length (%d) must match XTrain width (%d).', numel(options.XAxis), pRaw);
        end
        meta.XAxis = reshape(double(options.XAxis), 1, pRaw);
    end
    if strlength(options.XAxisUnits) > 0
        meta.XAxisUnits = options.XAxisUnits;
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
        'XAxisUnits', options.XAxisUnits, ...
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

    hasCV = ~isempty(options.CVResult) && isstruct(options.CVResult);
    if hasCV
        cv = options.CVResult;
        cvEntry = struct();
        if isfield(cv, 'MeanScore'), cvEntry.MeanScore = cv.MeanScore; end
        if isfield(cv, 'PooledScore'), cvEntry.PooledScore = cv.PooledScore; end
        if isfield(cv, 'Scoring'), cvEntry.Metric = string(cv.Scoring); end
        if isfield(cv, 'FoldScores'), cvEntry.NumFolds = numel(cv.FoldScores); end
        if ~isClassification && isfield(cv, 'PooledTruth') && isfield(cv, 'PooledPredictions') && ...
                isnumeric(cv.PooledTruth) && isnumeric(cv.PooledPredictions) && ...
                ~isempty(cv.PooledTruth) && isequal(size(cv.PooledTruth), size(cv.PooledPredictions)) && ...
                all(isfinite(cv.PooledTruth), 'all') && all(isfinite(cv.PooledPredictions), 'all')
            pmCV = patworks.regression.internal.predictionMetrics(cv.PooledTruth, cv.PooledPredictions);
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
            triageView = patworks.plotting.OutlierTriagePlot(model, XTrain, YTrain, ...
                XTest=ternary(hasTest, XTest, []), YTest=ternary(hasTest, options.YTest, []), ...
                Confidence=options.Confidence, SampleIDs=options.SampleIDs, ...
                TestSampleIDs=options.TestSampleIDs, Metadata=meta);
            T = triageView.TriageTable;
            calMask = T.Cohort == "calibration";
            goodLevIdx = T.OriginalRow(calMask & T.Archetype == "good-leverage").';
            specOutIdx = T.OriginalRow(calMask & T.Archetype == "spectral-residual").';
            cookSusIdx = T.OriginalRow(calMask & T.Archetype == "influential-assay-suspect").';
            triageSummary = struct( ...
                'Available', true, ...
                'Confidence', options.Confidence, ...
                'Limits', triageView.Limits, ...
                'GoodLeverageAnchors', goodLevIdx, ...
                'SpectralResidualAnomalies', specOutIdx, ...
                'InfluentialAssaySuspects', cookSusIdx);
            if ~isempty(cookSusIdx)
                warningsList(end+1, 1) = makeWarning( ...
                    "patworks:audit:InfluentialAssaySuspects", "warning", ...
                    sprintf('%d calibration sample(s) show high Cook''s D and studentized Y discrepancy (1-based rows: %s).', ...
                        numel(cookSusIdx), mat2str(cookSusIdx)), ...
                    "Audit reference laboratory assays and sample-ID alignment before adding components or discarding spectra.");
            end
            if ~isempty(goodLevIdx)
                warningsList(end+1, 1) = makeWarning( ...
                    "patworks:audit:GoodLeverageAnchorsPresent", "info", ...
                    sprintf('%d high-T^2 sample(s) sit cleanly on the inner relation (rows: %s).', ...
                        numel(goodLevIdx), mat2str(goodLevIdx)), ...
                    "Retain good-leverage extreme concentration anchors; do not remove based on T^2 alone.");
            end
        catch
        end
    end

    % 5. Automated chemometric guardrail checks
    if hasAugmenter
        warningsList(end+1, 1) = makeWarning( ...
            "patworks:audit:ActiveAugmenterInPipeline", "error", ...
            "Fitted pipeline contains a stochastic patworks.augmentation.Augmenter step.", ...
            "Strip augmentation steps before deployment prediction or explainability analysis.");
    end
    if isfinite(numComp) && nCal < 4 * numComp
        warningsList(end+1, 1) = makeWarning( ...
            "patworks:audit:HighComplexityRatio", "warning", ...
            sprintf('Calibration sample-to-component ratio (%d / %d = %.1f) is below 4:1.', nCal, numComp, nCal/numComp), ...
            "Verify retained components with grouped/chronological cross-validation and ScoreTolerance parsimony.");
    end
    if isfinite(maxStable) && isfinite(numComp) && maxStable < numComp
        warningsList(end+1, 1) = makeWarning( ...
            "patworks:audit:UnstableLatentComponents", "warning", ...
            sprintf('Only %d of %d requested latent components are numerically stable.', maxStable, numComp), ...
            "Refit with NumComponents <= MaxStableComponents.");
    end
    if ~isUnsupervised && ~hasCV && ~hasTest
        warningsList(end+1, 1) = makeWarning( ...
            "patworks:audit:MissingValidationCohort", "warning", ...
            "Only in-sample calibration metrics are present (no CVResult or XTest/YTest supplied).", ...
            "Evaluate out-of-sample error with grouped/forward crossValidate, nestedValidate, or an independent lot holdout.");
    end
    if isfield(perf.ExternalTest, 'OverfitRatio') && perf.ExternalTest.OverfitRatio > 2.0
        warningsList(end+1, 1) = makeWarning( ...
            "patworks:audit:LargeGeneralizationGap", "warning", ...
            sprintf('External RMSEP is %.2fx larger than calibration RMSEC.', perf.ExternalTest.OverfitRatio), ...
            "Check for excess latent components, lot/instrument drift, or ungrouped replicate leakage.");
    end

    summary = struct( ...
        'SchemaVersion', "patworks.workflowSummary.v1", ...
        'ToolboxVersion', "0.18.0", ...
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
    if ~isempty(fieldnames(meta))
        try
            out = model.predict(X, Metadata=meta);
            return
        catch
        end
    end
    out = model.predict(X);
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
    sdY = std(yTrue(:), 0);
    rpdVal = sdY / max(rmseVal, realmin);
    m = struct('Label', label, 'RMSE', rmseVal, 'MAE', maeVal, ...
        'R2', r2Val, 'Bias', biasVal, 'SEP', sepVal, 'Syx', syxVal, ...
        'Slope', slopeVal, 'Intercept', interceptVal, 'RPD', rpdVal);
end

function w = makeWarning(code, sev, msg, fix)
    w = struct('Code', code, 'Severity', sev, 'Message', msg, 'Remediation', fix);
end

function v = ternary(cond, a, b)
    if cond, v = a; else, v = b; end
end
