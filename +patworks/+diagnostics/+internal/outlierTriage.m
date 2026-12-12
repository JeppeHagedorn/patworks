function result = outlierTriage(model, XTrain, YTrain, options)
    %outlierTriage - Scaled T², Q and Cook's distance and a class for every sample
    %   R = outlierTriage(MODEL, XCAL, YCAL, ...) returns the numbers behind
    %   patworks.plotting.OutlierTriagePlot without creating it: R.TriageTable
    %   (one row per calibration then test sample with ReducedT2, ReducedQ,
    %   NormalizedCooksD, AbsStudentizedY and Archetype), R.SampleMap and
    %   R.Limits. Options are those of OutlierTriagePlot except ViewMode,
    %   plus Method and NJobs of regressionInfluence ("conditional" and
    %   "auto" by default). R.Statistics holds, in the same row order, the
    %   unscaled values behind the table (Reference, Predicted, Residual,
    %   Leverage, StudentizedResidual, T2, Q, CooksDistance);
    %   patworks.diagnostics.sampleDiagnostics publishes them. A non-finite
    %   YTest value (a test sample without a reference) gives NaN in the
    %   response-based columns of its row.
    %   patworks.diagnostics.summarizeWorkflow and OutlierTriagePlot both
    %   call it, so the summary needs no plotting class.
    %   MODEL is a fitted PLS or PCR (alone or ending a Pipeline); for PCR,
    %   T² and Q are those of its PCA part (pcrLatent). T² uses N-1 score
    %   variances; ReducedT2 divides calibration rows by the exact
    %   calibration limit and test rows by the new-row limit (both in
    %   R.Limits). Test rows have the calibration-Gram leverage, the
    %   prediction-form studentized residual and no Cook's distance (NaN).
    %   A PLS with fewer stable components than NumComponents is diagnosed
    %   on its stable ones (R.Limits.StableComponents): T² and its limits,
    %   leverage, the studentized residual and Cook's distance all use
    %   that count.
    %
    %   See also patworks.plotting.OutlierTriagePlot,
    %   patworks.diagnostics.summarizeWorkflow,
    %   patworks.diagnostics.sampleDiagnostics
    arguments
        model
        XTrain {mustBeNumeric,mustBeReal,mustBeFinite,mustBeNonempty}
        YTrain {mustBeNumeric,mustBeReal,mustBeFinite,mustBeNonempty}
        options.XTest = []
        options.YTest = []
        options.Confidence (1,1) double {mustBeGreaterThan(options.Confidence,0),mustBeLessThan(options.Confidence,1)} = 0.95
        options.Response (1,1) double {mustBeInteger,mustBePositive} = 1
        options.SampleIDs = []
        options.TestSampleIDs = []
        options.OriginalRows = []
        options.TestOriginalRows = []
        options.Metadata (1,1) struct = struct()
        options.Method {mustBeTextScalar,mustBeMember(options.Method,["conditional","refit"])} = "conditional"
        options.NJobs {patworks.internal.mustBeParallelJobs} = "auto"
    end
    XTrain = patworks.internal.matrix(XTrain);
    nCal = size(XTrain, 1);
    YTrain = patworks.regression.internal.responseMatrix(YTrain, nCal);
    if options.Response > size(YTrain, 2)
        error('patworks:diagnostics:InvalidTarget', 'Response (%d) exceeds response columns (%d).', ...
            options.Response, size(YTrain, 2));
    end

    % T² and Q of the calibration cohort. T² uses score variances with an
    % N-1 divisor for every model, with the exact limit of a calibration
    % row for the calibration cohort and of a new row for the others
    % (Tracy, Young & Mason 1992): for PLS the HotellingT2 values and
    % limits rescaled from its N divisor, for PCR the PCA part (pcrLatent).
    isPCR = isa(finalStep(model), 'patworks.regression.PCR');
    if isPCR
        pcr = patworks.diagnostics.internal.pcrLatent(model, XTrain, options.XTest, ...
            options.Confidence, options.Metadata);
        t2CalLimit = pcr.T2CalibrationLimit;
        t2PredLimit = pcr.T2PredictionLimit;
        qLim = max(pcr.QCritical, realmin);
        t2Cal = pcr.T2Train;
        qCal = pcr.QTrain;
        scoresCal = pcr.ScoresTrain;
    else
        t2Det = patworks.outliers.HotellingT2(model, Confidence=options.Confidence).fit( ...
            XTrain, YTrain, Metadata=options.Metadata);
        qDet = patworks.outliers.QResiduals(model, Confidence=options.Confidence).fit( ...
            XTrain, YTrain, Metadata=options.Metadata);
        divisor = (nCal - 1) / nCal; % HotellingT2 uses N-divisor score variances for PLS
        t2CalLimit = t2Det.CalibrationLimit * divisor;
        t2PredLimit = t2Det.PredictionLimit * divisor;
        qLim = max(qDet.CriticalValue, realmin);
        t2Cal = double(t2Det.predictResiduals(XTrain, Metadata=options.Metadata)) * divisor;
        qCal = double(qDet.predictResiduals(XTrain, Metadata=options.Metadata));
        scoresCal = latentScores(model, XTrain, options.Metadata);
    end
    infData = patworks.diagnostics.regressionInfluence(model, XTrain, YTrain, ...
        Metadata=options.Metadata, Method=options.Method, NJobs=options.NJobs);
    cookLim = 4 / nCal;

    resCal = reshape(double(infData.Residuals(:, options.Response, end)), nCal, 1);
    levCal = reshape(double(infData.Leverage(:, end)), nCal, 1);
    pEff = double(infData.ComponentCounts(end)) + 1;
    mseCal = max(sum(resCal.^2) / max(1, nCal - pEff), realmin);
    % Studentized residuals: for PLS those of
    % patworks.outliers.StudentizedResiduals fitted on the calibration rows
    % (one definition across the library); for PCR the same formula,
    % s^2 = SSE/(N-A-1), calibration rows e/(s*sqrt(1-h)), new rows
    % e/(s*sqrt(1+h)) with h = 1/N + (t-tbar)*inv(Tc'Tc)*(t-tbar)'.
    % A PLS that extracted fewer stable components than asked (a
    % rank-deficient X: the later scores are exactly zero) has a singular
    % score Gram matrix: its studentized residual then uses the closed form
    % on the informative components only (the design rank of
    % regressionInfluence, as HotellingT2 skips null components), and
    % Limits.StableComponents says how many were used.
    studDet = [];
    final = finalStep(model);
    stable = double(infData.ComponentCounts(end));
    if strcmp(class(final), 'patworks.regression.PLS')
        if isprop(final, 'MaxStableComponents') && final.MaxStableComponents > 0
            stable = min(stable, double(final.MaxStableComponents));
        end
        if stable == double(infData.ComponentCounts(end))
            try
                studDet = patworks.outliers.StudentizedResiduals(model).fit( ...
                    XTrain, YTrain, Metadata=options.Metadata);
            catch problem
                if problem.identifier ~= "patworks:outliers:SingularScores"
                    rethrow(problem);
                end
                studDet = [];
                stable = double(infData.DesignRank(end)) - 1;
            end
        end
        if isempty(studDet)
            pEff = double(infData.DesignRank(end));   % informative components + intercept
            mseCal = max(sum(resCal.^2) / max(1, nCal - pEff), realmin);
        end
    end
    % Every statistic uses the same STABLE components (Limits.
    % StableComponents). When a PLS has fewer than it was asked for:
    % - T² sums the stable scores over their N-1 variances, against the
    %   exact limits for STABLE components (hotellingLimits(N, STABLE, C)),
    %   not for NumComponents;
    % - Cook's distance is that of the informative design [1 T(:,1:STABLE)]
    %   (rank DesignRank): the null scores are exactly zero, so the fitted
    %   path of NumComponents equals the STABLE path, which
    %   regressionInfluence marks valid (it leaves the longer path NaN).
    cookMat = double(infData.CooksDistance); % samples x responses x path
    cookPath = numel(infData.ComponentCounts);
    if ~isPCR && stable < double(infData.ComponentCounts(end))
        [t2CalLimit, t2PredLimit] = patworks.diagnostics.internal.hotellingLimits( ...
            nCal, stable, options.Confidence);
        stableScores = scoresCal(:, 1:stable);
        stableVariance = var(stableScores, 0, 1);
        t2Cal = sum(stableScores.^2 ./ stableVariance, 2);
        if ~infData.ValidComponents(end)
            match = find(double(infData.ComponentCounts) == stable, 1);
            if ~isempty(match)
                cookPath = match;
            end
        end
    end
    cookCal = reshape(cookMat(:, options.Response, cookPath), nCal, 1);
    if isempty(studDet)
        signedCal = resCal ./ sqrt(mseCal * max(1 - levCal, eps));
    else
        signedCal = responseColumn(studDet.predictResiduals(XTrain, YTrain, ...
            Metadata=options.Metadata, Workset=true), size(YTrain, 2), options.Response);
    end
    studCal = abs(signedCal);
    predCal = double(model.predict(XTrain, Metadata=options.Metadata));
    refCal = YTrain(:, options.Response);
    predCal = predCal(:, options.Response);

    calIDs = resolveIDs(options.SampleIDs, nCal, "Cal");
    calOrig = resolveOrigRows(options.OriginalRows, nCal);

    cohorts = repmat("calibration", nCal, 1);
    sampleIDs = calIDs;
    origRows = calOrig;
    cohortRows = (1:nCal).';
    redT2 = t2Cal(:) / t2CalLimit;
    redQ = qCal(:) / qLim;
    normCook = cookCal(:) / cookLim;
    studRes = studCal(:);
    reference = refCal;
    predicted = predCal;
    residual = refCal - predCal;
    leverage = levCal;
    signedStud = signedCal;
    rawT2 = t2Cal(:);
    rawQ = qCal(:);
    rawCook = cookCal(:);

    if ~isempty(options.XTest)
        if isempty(options.YTest)
            error('patworks:diagnostics:MissingTestResponses', 'Supply YTest alongside XTest for outlier triage.');
        end
        XTest = patworks.internal.matrix(options.XTest);
        nTe = size(XTest, 1);
        YTest = testResponses(options.YTest, nTe, size(YTrain, 2));
        if isPCR
            t2TeRaw = pcr.T2Test;
            qTeRaw = pcr.QTest;
            scoresTe = pcr.ScoresTest;
        else
            t2TeRaw = double(t2Det.predictResiduals(XTest, Metadata=options.Metadata)) * divisor;
            qTeRaw = double(qDet.predictResiduals(XTest, Metadata=options.Metadata));
            scoresTe = latentScores(model, XTest, options.Metadata);
            if stable < double(infData.ComponentCounts(end))
                t2TeRaw = sum(scoresTe(:, 1:stable).^2 ./ stableVariance, 2);
            end
        end
        t2Te = t2TeRaw / t2PredLimit;
        qTe = qTeRaw / qLim;

        yPredTe = double(model.predict(XTest, Metadata=options.Metadata));
        eTe = YTest(:, options.Response) - yPredTe(:, options.Response);
        % Leverage of a new row against the calibration Gram matrix,
        % 1/N + (t-tbar)*inv(Tc'Tc)*(t-tbar)', not bounded by 1; the
        % studentized residual uses the same h, e/(s*sqrt(1+h)).
        used = 1:min(stable, size(scoresCal, 2));
        hTe = patworks.diagnostics.internal.newRowLeverage(scoresCal(:, used), scoresTe(:, used));
        if isempty(studDet)
            signedTe = eTe ./ sqrt(mseCal * (1 + hTe));
        else
            % A missing reference gives NaN; other responses do not matter.
            filled = YTest;
            filled(~isfinite(filled)) = 0;
            signedTe = responseColumn(studDet.predictResiduals(XTest, filled, ...
                Metadata=options.Metadata), size(YTest, 2), options.Response);
            signedTe(~isfinite(eTe)) = NaN;
        end
        studTe = abs(signedTe);
        % Cook's distance is a deletion statistic: a row outside the fit has
        % none (Cook 1977), so it is NaN for new rows.
        cookTeRaw = NaN(nTe, 1);
        cookTe = NaN(nTe, 1);

        teIDs = resolveIDs(options.TestSampleIDs, nTe, "Test");
        teOrig = resolveOrigRows(options.TestOriginalRows, nTe);

        cohorts = [cohorts; repmat("test", nTe, 1)];
        sampleIDs = [sampleIDs; teIDs];
        origRows = [origRows; teOrig];
        cohortRows = [cohortRows; (1:nTe).'];
        redT2 = [redT2; t2Te(:)];
        redQ = [redQ; qTe(:)];
        normCook = [normCook; cookTe(:)];
        studRes = [studRes; studTe(:)];
        reference = [reference; YTest(:, options.Response)];
        predicted = [predicted; yPredTe(:, options.Response)];
        residual = [residual; eTe(:)];
        leverage = [leverage; hTe(:)];
        signedStud = [signedStud; signedTe(:)];
        rawT2 = [rawT2; t2TeRaw(:)];
        rawQ = [rawQ; qTeRaw(:)];
        rawCook = [rawCook; cookTeRaw(:)];
    end

    nAll = numel(redT2);
    inputRows = (1:nAll).';
    archetype = patworks.diagnostics.internal.triageArchetypes(redT2, redQ, normCook, studRes, ...
        cohorts == "calibration");

    result.SampleMap = table(cohorts, sampleIDs, origRows, inputRows, cohortRows, ...
        'VariableNames', {'Cohort','SampleID','OriginalRow','InputRow','CohortRow'});
    result.TriageTable = table(cohorts, sampleIDs, origRows, redT2, redQ, normCook, studRes, archetype, ...
        'VariableNames', {'Cohort','SampleID','OriginalRow','ReducedT2','ReducedQ','NormalizedCooksD','AbsStudentizedY','Archetype'});
    result.Statistics = table(reference, predicted, residual, leverage, signedStud, ...
        rawT2, rawQ, rawCook, 'VariableNames', {'Reference','Predicted','Residual', ...
        'Leverage','StudentizedResidual','T2','Q','CooksDistance'});
    result.Limits = struct('T2CalibrationLimit', t2CalLimit, 'T2PredictionLimit', t2PredLimit, ...
        'QCritical', qLim, 'CooksDCutoff', cookLim, 'Confidence', options.Confidence, ...
        'StableComponents', stable);
end

function scores = latentScores(model, X, metadata)
    % Scores of the final estimator after the fitted prefix.
    steps = patworks.diagnostics.internal.modelSteps(model);
    X = patworks.outliers.internal.applyPrefix(patworks.internal.matrix(X), steps(1:end-1), metadata);
    scores = double(steps{end}.transform(X));
end

function values = responseColumn(values, responses, response)
    % StudentizedResiduals orders its values sample by sample.
    values = reshape(values, responses, []).';
    values = values(:, response);
end

function estimator = finalStep(model)
    estimator = model;
    while isa(estimator, 'patworks.Pipeline') && ~isempty(estimator.Steps)
        estimator = estimator.Steps{end};
    end
end

function Y = testResponses(Y, rows, targets)
    % Test responses as responseMatrix checks them, except that NaN marks a
    % test sample without a reference (its response-based values are NaN).
    if ~isnumeric(Y) || ~isreal(Y) || any(isinf(Y), 'all')
        error('patworks:diagnostics:InvalidTestResponses', ...
            'YTest must be real numeric values (NaN for a missing reference).');
    end
    if isvector(Y) && numel(Y) == rows
        Y = Y(:);
    end
    if ~ismatrix(Y)
        error('patworks:diagnostics:ResponseSize', 'YTest must be a matrix.');
    end
    Y = full(double(Y));
    if size(Y, 1) ~= rows || size(Y, 2) ~= targets
        error('patworks:diagnostics:ResponseSize', ...
            'YTest must have %d rows and %d response columns.', rows, targets);
    end
end

function ids = resolveIDs(val, n, prefix)
    if isempty(val)
        ids = prefix + " " + string(1:n).';
    else
        ids = reshape(string(val), n, 1);
    end
end

function rows = resolveOrigRows(val, n)
    if isempty(val)
        rows = (1:n).';
    else
        rows = reshape(double(val), n, 1);
    end
end
