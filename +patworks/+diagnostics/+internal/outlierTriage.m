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
    %   T² and Q are those of its PCA part (pcrLatent).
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

    % Fit Q and T^2 on the calibration cohort: the HotellingT2 and
    % QResiduals detectors for PLS, the PCA part of the model for PCR.
    isPCR = isa(finalStep(model), 'patworks.regression.PCR');
    pcr = [];
    if isPCR
        pcr = patworks.diagnostics.internal.pcrLatent(model, XTrain, options.XTest, ...
            options.Confidence, options.Metadata);
        t2Det = struct('CriticalValue', pcr.T2Critical);
        qDet = struct('CriticalValue', pcr.QCritical);
    else
        t2Det = patworks.outliers.HotellingT2(model, Confidence=options.Confidence).fit( ...
            XTrain, YTrain, Metadata=options.Metadata);
        qDet = patworks.outliers.QResiduals(model, Confidence=options.Confidence).fit( ...
            XTrain, YTrain, Metadata=options.Metadata);
    end
    infData = patworks.diagnostics.regressionInfluence(model, XTrain, YTrain, ...
        Metadata=options.Metadata, Method=options.Method, NJobs=options.NJobs);

    t2Lim = max(t2Det.CriticalValue, realmin);
    qLim = max(qDet.CriticalValue, realmin);
    cookLim = 4 / nCal;

    if isPCR
        t2Cal = pcr.T2Train;
        qCal = pcr.QTrain;
    else
        t2Cal = double(t2Det.predictResiduals(XTrain, Metadata=options.Metadata));
        qCal = double(qDet.predictResiduals(XTrain, Metadata=options.Metadata));
    end
    cookMat = double(infData.CooksDistance); % samples x responses x path
    cookCal = reshape(cookMat(:, options.Response, end), nCal, 1);
    resCal = reshape(double(infData.Residuals(:, options.Response, end)), nCal, 1);
    levCal = reshape(double(infData.Leverage(:, end)), nCal, 1);
    pEff = double(infData.ComponentCounts(end)) + 1;
    mseCal = max(sum(resCal.^2) / max(1, nCal - pEff), realmin);
    % Studentized residuals: for PLS those of
    % patworks.outliers.StudentizedResiduals fitted on the calibration rows
    % (one definition across the library); for PCR the same formula,
    % s^2 = SSE/(N-A-1), calibration rows e/(s*sqrt(1-h)), new rows
    % e/(s*sqrt(1+h)) with h = 1/N + t*inv(Tc'Tc)*t'.
    studDet = [];
    if strcmp(class(finalStep(model)), 'patworks.regression.PLS')
        studDet = patworks.outliers.StudentizedResiduals(model).fit( ...
            XTrain, YTrain, Metadata=options.Metadata);
        signedCal = responseColumn(studDet.predictResiduals(XTrain, YTrain, ...
            Metadata=options.Metadata, Workset=true), size(YTrain, 2), options.Response);
    else
        signedCal = resCal ./ sqrt(mseCal * max(1 - levCal, eps));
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
    redT2 = t2Cal(:) / t2Lim;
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
        else
            t2TeRaw = double(t2Det.predictResiduals(XTest, Metadata=options.Metadata));
            qTeRaw = double(qDet.predictResiduals(XTest, Metadata=options.Metadata));
        end
        t2Te = t2TeRaw / t2Lim;
        qTe = qTeRaw / qLim;

        % Pseudo-Cook influence on held-out observations from standardized Y error & leverage
        yPredTe = double(model.predict(XTest, Metadata=options.Metadata));
        eTe = YTest(:, options.Response) - yPredTe(:, options.Response);
        nLV = numel(infData.ComponentCounts);
        % Leverage per unit of T^2, read from the calibration cohort.
        % t2Te is the reduced value (divided by the F-based limit),
        % so it is scaled back first.
        levPerT2 = 1 / max(1, nCal - 1);
        if any(t2Cal > 0)
            fitted = t2Cal(:) \ max(levCal - 1/nCal, 0);
            if isfinite(fitted) && fitted > 0
                levPerT2 = fitted;
            end
        end
        % Leverage of a new sample against the calibration Gram matrix,
        % 1/N + t*inv(Tcal'Tcal)*t' (T² times the leverage per unit T²).
        % The studentized residual uses it as it is, e/sqrt(s^2*(1+h)),
        % finite for any new sample; the Leverage column and Cook's
        % distance (a screening value with (1-h)^2) cap it at 0.95.
        hNew = 1/nCal + (t2Te(:) * t2Lim) * levPerT2;
        hTe = min(0.95, hNew);
        if isempty(studDet)
            signedTe = eTe ./ sqrt(mseCal * (1 + hNew));
        else
            % A missing reference gives NaN; other responses do not matter.
            filled = YTest;
            filled(~isfinite(filled)) = 0;
            signedTe = responseColumn(studDet.predictResiduals(XTest, filled, ...
                Metadata=options.Metadata), size(YTest, 2), options.Response);
            signedTe(~isfinite(eTe)) = NaN;
        end
        studTe = abs(signedTe);
        cookTeRaw = (eTe.^2 ./ (max(1, nLV + 1) * mseCal)) .* (hTe ./ ((1 - hTe).^2));
        cookTe = cookTeRaw / cookLim;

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
    archetype = patworks.diagnostics.internal.triageArchetypes(redT2, redQ, normCook, studRes);

    result.SampleMap = table(cohorts, sampleIDs, origRows, inputRows, cohortRows, ...
        'VariableNames', {'Cohort','SampleID','OriginalRow','InputRow','CohortRow'});
    result.TriageTable = table(cohorts, sampleIDs, origRows, redT2, redQ, normCook, studRes, archetype, ...
        'VariableNames', {'Cohort','SampleID','OriginalRow','ReducedT2','ReducedQ','NormalizedCooksD','AbsStudentizedY','Archetype'});
    result.Statistics = table(reference, predicted, residual, leverage, signedStud, ...
        rawT2, rawQ, rawCook, 'VariableNames', {'Reference','Predicted','Residual', ...
        'Leverage','StudentizedResidual','T2','Q','CooksDistance'});
    result.Limits = struct('T2Critical', t2Lim, 'QCritical', qLim, 'CooksDCutoff', cookLim, ...
        'Confidence', options.Confidence);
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
