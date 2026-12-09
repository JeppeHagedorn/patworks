function result = outlierTriage(model, XTrain, YTrain, options)
    %outlierTriage - Scaled T², Q and Cook's distance and a class for every sample
    %   R = outlierTriage(MODEL, XCAL, YCAL, ...) returns the numbers behind
    %   patworks.plotting.OutlierTriagePlot without creating it: R.TriageTable
    %   (one row per calibration then test sample with ReducedT2, ReducedQ,
    %   NormalizedCooksD, AbsStudentizedY and Archetype), R.SampleMap and
    %   R.Limits. Options are those of OutlierTriagePlot except ViewMode.
    %   patworks.diagnostics.summarizeWorkflow and OutlierTriagePlot both
    %   call it, so the summary needs no plotting class.
    %
    %   See also patworks.plotting.OutlierTriagePlot,
    %   patworks.diagnostics.summarizeWorkflow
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
    end
    XTrain = patworks.internal.matrix(XTrain);
    nCal = size(XTrain, 1);
    YTrain = patworks.regression.internal.responseMatrix(YTrain, nCal);
    if options.Response > size(YTrain, 2)
        error('patworks:diagnostics:InvalidTarget', 'Response (%d) exceeds response columns (%d).', ...
            options.Response, size(YTrain, 2));
    end

    % Fit Q and T^2 detectors on calibration cohort
    t2Det = patworks.outliers.HotellingT2(model, Confidence=options.Confidence).fit( ...
        XTrain, YTrain, Metadata=options.Metadata);
    qDet = patworks.outliers.QResiduals(model, Confidence=options.Confidence).fit( ...
        XTrain, YTrain, Metadata=options.Metadata);
    infData = patworks.diagnostics.regressionInfluence(model, XTrain, YTrain, ...
        Metadata=options.Metadata, Method="conditional");

    t2Lim = max(t2Det.CriticalValue, realmin);
    qLim = max(qDet.CriticalValue, realmin);
    cookLim = 4 / nCal;

    t2Cal = double(t2Det.predictResiduals(XTrain, Metadata=options.Metadata));
    qCal = double(qDet.predictResiduals(XTrain, Metadata=options.Metadata));
    cookMat = double(infData.CooksDistance); % samples x responses x path
    cookCal = reshape(cookMat(:, options.Response, end), nCal, 1);
    resCal = reshape(double(infData.Residuals(:, options.Response, end)), nCal, 1);
    levCal = reshape(double(infData.Leverage(:, end)), nCal, 1);
    pEff = double(infData.ComponentCounts(end)) + 1;
    mseCal = max(sum(resCal.^2) / max(1, nCal - pEff), realmin);
    studCal = abs(resCal) ./ sqrt(mseCal * max(1 - levCal, eps));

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

    if ~isempty(options.XTest)
        if isempty(options.YTest)
            error('patworks:diagnostics:MissingTestResponses', 'Supply YTest alongside XTest for outlier triage.');
        end
        XTest = patworks.internal.matrix(options.XTest);
        nTe = size(XTest, 1);
        YTest = patworks.regression.internal.responseMatrix(options.YTest, nTe, size(YTrain, 2));
        t2Te = double(t2Det.predictResiduals(XTest, Metadata=options.Metadata)) / t2Lim;
        qTe = double(qDet.predictResiduals(XTest, Metadata=options.Metadata)) / qLim;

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
        hTe = min(0.95, 1/nCal + (t2Te(:) * t2Lim) * levPerT2);
        studTe = abs(eTe) ./ sqrt(mseCal * (1 + hTe));
        cookTe = ((eTe.^2 ./ (max(1, nLV + 1) * mseCal)) .* (hTe ./ ((1 - hTe).^2))) / cookLim;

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
    end

    nAll = numel(redT2);
    inputRows = (1:nAll).';
    archetype = classifyArchetypes(redT2, redQ, normCook, studRes);

    result.SampleMap = table(cohorts, sampleIDs, origRows, inputRows, cohortRows, ...
        'VariableNames', {'Cohort','SampleID','OriginalRow','InputRow','CohortRow'});
    result.TriageTable = table(cohorts, sampleIDs, origRows, redT2, redQ, normCook, studRes, archetype, ...
        'VariableNames', {'Cohort','SampleID','OriginalRow','ReducedT2','ReducedQ','NormalizedCooksD','AbsStudentizedY','Archetype'});
    result.Limits = struct('T2Critical', t2Lim, 'QCritical', qLim, 'CooksDCutoff', cookLim, ...
        'Confidence', options.Confidence);
end

function arch = classifyArchetypes(redT2, redQ, normCook, studRes)
    n = numel(redT2);
    arch = repmat("inlier", n, 1);
    highT2 = redT2 > 1.0;
    highQ = redQ > 1.0;
    % Require both Cook's D > 4/N and a substantive Y residual (|r_stud| > 2)
    % so clean extreme-concentration leverage anchors stay "good-leverage".
    highAssay = (normCook > 1.0) & (studRes > 2.0);
    arch(highT2 & ~highQ & ~highAssay) = "good-leverage";
    arch(highQ & ~highAssay) = "spectral-residual";
    arch(highAssay) = "influential-assay-suspect";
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
