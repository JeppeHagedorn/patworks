function result = challengeModel(fittedModel, X, disturbance, severity, options)
    %challengeModel - Challenge a fitted procedure with a disturbance swept both ways
    %   R = patworks.validation.challengeModel(MODEL, X, DISTURBANCE, SEVERITY, Limit=L)
    %   applies one controlled instrument disturbance of each size in
    %   SEVERITY to the raw held-out spectra X, predicts every disturbed copy
    %   with the unchanged fitted MODEL and judges each size against one
    %   prespecified criterion. It reports, per size, the original and
    %   challenged predictions, bias, RMSEP, change from the original
    %   prediction, the worst sample, failed samples, T² and Q alarms of the
    %   fitted model, failures no alarm caught ("silent"), abstentions and
    %   coverage, and the contiguous passing range on each side of nominal.
    %   Use it to find the operating range of a calibration before relying on
    %   it; use propagateSpectralUncertainty for the spread of predictions
    %   under random instrument errors. Nothing is fitted: MODEL and its
    %   preprocessing are used as they are.
    %
    %   Inputs:
    %       MODEL       - any fitted PATworks model or Pipeline with predict
    %       X           - raw held-out spectra (rows = samples), finite
    %       DISTURBANCE - "shift" (axis shift: a feature at a0 moves to a0+s,
    %                     in Axis units), "gain" (X*(1+s)), "offset" (X+s)
    %                     or "tilt" (X + s*z, z from -1 at the lower to +1 at
    %                     the upper axis end; s in X units)
    %       SEVERITY    - disturbance sizes s; sorted, duplicates removed and
    %                     0 (nominal) added when missing
    %
    %   Options:
    %       Limit            - the criterion's limit, positive (required; no default)
    %       Criterion        - "MaxAbsChange" (default; largest |change| of a
    %                          prediction from its original value) or
    %                          "MaxRMSEP" (RMSEP against Y)
    %       Y                - references of X, one per row (NaN = none;
    %                          default none)
    %       Response         - response column of the predictions (default 1)
    %       Axis             - axis values, 1-by-p, strictly monotonic
    %                          (default Metadata.XAxis or 1:p)
    %       AxisUnits        - units of Axis, recorded with shift sizes
    %                          (default "")
    %       RequiredChannels - raw channels the procedure uses: indices or a
    %                          logical mask (default all); checked, see Notes
    %       EdgePolicy       - a shift that loses a required channel:
    %                          "abstain" (default: no prediction) or "error"
    %       MandatoryRange   - [low high] sizes that must all pass for the
    %                          procedure to qualify (default the whole grid)
    %       MinCoverage      - smallest fraction of predicted samples for a
    %                          pass (default 1)
    %       CalibrationX     - raw calibration spectra of MODEL: sets the T²
    %                          and Q limits of the fitted model (default none:
    %                          no alarms)
    %       Confidence       - confidence of the T² and Q limits (default 0.95)
    %       NoiseSD          - SD of detector noise added to every size (one
    %                          seeded draw shared by all sizes; default 0)
    %       Seed             - seed of the local noise stream (default 2300)
    %       Metadata         - metadata passed to predict (default struct())
    %
    %   Result (struct):
    %       Summary              - table, one row per size: Severity, Status
    %                              ("pass", "fail", "unevaluated"),
    %                              FailureReason, NumSamples, NumPredicted
    %                              (finite predictions), NumAbstained,
    %                              NumNonFinite, Coverage, LostChannels,
    %                              LostRequiredChannels, NumWithReference,
    %                              Bias, RMSEP, MeanChange, MaxAbsChange,
    %                              WorstSample, CriterionValue,
    %                              NumFailedSamples, NumAlarms, NumT2Alarms,
    %                              NumQAlarms, NumSilentFailures, Detection
    %       Boundaries           - table with a "lower" and an "upper" row:
    %                              Tested, LastPassingSeverity,
    %                              FirstFailingSeverity, Resolved,
    %                              TestedExtreme, PassesBeyondFailure,
    %                              Interpretation
    %       PassingRange         - [lower upper] contiguous passing sizes
    %       Qualified, MandatoryFailures - all sizes in MandatoryRange pass;
    %                              the sizes that do not
    %       OriginalPrediction   - n-by-1 prediction of the undisturbed X
    %       ChallengedPrediction, Change, Abstained, FailedSample, T2, Q,
    %       Alarm                - n-by-S per sample and size
    %       LostChannelIndex     - 1-by-S cell of the channels without support
    %       Limits               - T2 and Q limits and their Confidence
    %       NominalIdentityError - largest |challenged - original| at size 0
    %       Design               - everything that defines the study (for
    %                              compareChallenges and the record)
    %
    %   Notes:
    %       The disturbance enters at the raw spectra, before the fitted
    %       pipeline. A shift interpolates each spectrum linearly on Axis; a
    %       channel whose source position lies outside the measured range
    %       is lost (never extrapolated or wrapped). A lost required channel
    %       makes every sample of that size an abstention, or raises
    %       patworks:validation:UnsupportedAxis with EdgePolicy="error"; a
    %       lost channel that is not required keeps its undisturbed value.
    %       Before the sweep, every non-required channel is replaced by
    %       another value and the predictions must not change
    %       (patworks:validation:RequiredChannelsInfluence otherwise).
    %       Size 0 passes X unchanged, so without NoiseSD the nominal
    %       predictions equal the original ones exactly.
    %       A size fails when its criterion value exceeds Limit, its
    %       coverage is below MinCoverage or any prediction is NaN or Inf.
    %       A non-finite prediction is a failed sample, is not covered and
    %       is left out of the criterion, bias and RMSEP. A failed sample has |change| (or,
    %       for MaxRMSEP, |prediction - Y|) above Limit; it is silent when
    %       neither its T² (prediction limit for new rows) nor its Q exceeds
    %       its limit. The passing range ends at the first size on each side
    %       that does not pass; a later pass does not extend it. A side with
    %       no failure is unresolved: its tested extreme is not a limit.
    %       Simulated disturbances motivate experiments; they do not replace
    %       measured instrument challenges. Guide: docs/UNCERTAINTY.md.
    %
    %   Example:
    %       d = patworks.datasets.load("beer");
    %       cal = d.role("calibration"); test = d.role("test");
    %       model = fit(patworks.regression.PLS(NumComponents=4), cal);
    %       r = patworks.validation.challengeModel(model, test.X, "gain", ...
    %           [-0.04 -0.02 0 0.02 0.04], Limit=0.3, Y=test.Y, CalibrationX=cal.X);
    %       disp(r.Summary(:, ["Severity" "Status" "MaxAbsChange" "RMSEP" "NumAlarms" "NumSilentFailures"]))
    %       disp(r.Boundaries)
    %
    %   See also compareChallenges, propagateSpectralUncertainty,
    %       patworks.outliers.HotellingT2, patworks.outliers.QResiduals

    arguments
        fittedModel
        X {mustBeNumeric, mustBeReal, mustBeFinite, mustBeNonempty}
        disturbance {mustBeTextScalar, mustBeMember(disturbance, ["shift", "gain", "offset", "tilt"])}
        severity {mustBeNumeric, mustBeReal, mustBeFinite, mustBeNonempty, mustBeVector}
        options.Limit (1,1) double {mustBeReal} = NaN
        options.Criterion {mustBeTextScalar, mustBeMember(options.Criterion, ["MaxAbsChange", "MaxRMSEP"])} = "MaxAbsChange"
        options.Y double {mustBeReal} = []
        options.Response (1,1) double {mustBeReal, mustBeFinite, mustBeInteger, mustBePositive} = 1
        options.Axis double {mustBeReal, mustBeFinite} = []
        options.AxisUnits {mustBeTextScalar} = ""
        options.RequiredChannels = []
        options.EdgePolicy {mustBeTextScalar, mustBeMember(options.EdgePolicy, ["abstain", "error"])} = "abstain"
        options.MandatoryRange double {mustBeReal} = []
        options.MinCoverage (1,1) double {mustBeReal, mustBeFinite, ...
            mustBeGreaterThanOrEqual(options.MinCoverage, 0), mustBeLessThanOrEqual(options.MinCoverage, 1)} = 1
        options.CalibrationX double {mustBeReal, mustBeFinite} = []
        options.Confidence (1,1) double {mustBeReal, mustBeFinite, ...
            mustBeGreaterThan(options.Confidence, 0), mustBeLessThan(options.Confidence, 1)} = 0.95
        options.NoiseSD (1,1) double {mustBeReal, mustBeFinite, mustBeNonnegative} = 0
        options.Seed (1,1) double {mustBeInteger, mustBeNonnegative, mustBeLessThanOrEqual(options.Seed, 4294967295)} = 2300
        options.Metadata (1,1) struct = struct()
    end

    if ~(isfinite(options.Limit) && options.Limit > 0)
        error('patworks:validation:InvalidLimit', ...
            'Give the prespecified criterion limit as Limit=L, a positive finite number.');
    end
    if ~isobject(fittedModel) || ~isscalar(fittedModel) || ...
            (isprop(fittedModel, 'IsFitted') && ~fittedModel.IsFitted) || ...
            ~ismethod(fittedModel, 'predict')
        error('patworks:validation:UnfittedModel', ...
            'Supply a fitted scalar estimator or Pipeline with a predict method.');
    end

    kind = string(disturbance);
    criterion = string(options.Criterion);
    limit = options.Limit;
    X = double(patworks.internal.matrix(X));
    [N, P] = size(X);
    xAxis = resolveAxis(options, P, kind);
    required = resolveRequired(options.RequiredChannels, P);

    [grid, nominalAdded] = resolveGrid(severity, kind);
    S = numel(grid);
    nominalIndex = find(grid == 0, 1);

    y = [];
    if ~isempty(options.Y)
        if ~isvector(options.Y) || numel(options.Y) ~= N
            error('patworks:validation:ResponseMismatch', ...
                'Y must have one reference per row of X (%d), got %d values.', N, numel(options.Y));
        end
        y = reshape(options.Y, N, 1);
    end
    hasReference = false(N, 1);
    if ~isempty(y)
        hasReference = isfinite(y);
    end
    if criterion == "MaxRMSEP" && ~any(hasReference)
        error('patworks:validation:MissingReferences', ...
            'Criterion="MaxRMSEP" needs finite references: pass Y= with at least one finite value.');
    end

    mandatory = resolveMandatory(options.MandatoryRange);

    % Original predictions of the undisturbed raw spectra.
    rawOriginal = double(predictRows(fittedModel, X, options.Metadata));
    if size(rawOriginal, 1) ~= N || options.Response > size(rawOriginal, 2)
        error('patworks:validation:InvalidResponse', ...
            'MODEL returned %d-by-%d predictions for %d rows; Response=%d is not available.', ...
            size(rawOriginal, 1), size(rawOriginal, 2), N, options.Response);
    end
    original = rawOriginal(:, options.Response);

    % A channel declared not required must not move any prediction.
    if ~all(required)
        probe = X;
        probe(:, ~required) = X(:, ~required) + 1 + abs(X(:, ~required));
        probed = double(predictRows(fittedModel, probe, options.Metadata));
        tolerance = 1e-9 * max(1, max(abs(rawOriginal), [], 'all'));
        if ~isequal(size(probed), size(rawOriginal)) || max(abs(probed - rawOriginal), [], 'all') > tolerance
            error('patworks:validation:RequiredChannelsInfluence', ...
                ['The predictions change when channels outside RequiredChannels change: ' ...
                'the procedure uses them. Declare every channel it uses as required.']);
        end
    end

    [detectors, limits] = fitDetectors(fittedModel, X, options, P, xAxis);
    diagnosticsAvailable = ~isempty(detectors);

    noise = zeros(N, P);
    if options.NoiseSD > 0
        stream = patworks.internal.mcStreams(options.Seed, 1);
        noise = options.NoiseSD * randn(stream, N, P);
    end

    tiltGrid = zeros(1, P);
    if kind == "tilt"
        low = min(xAxis);
        high = max(xAxis);
        tiltGrid = (xAxis - (low + high) / 2) / ((high - low) / 2);
    end

    challenged = NaN(N, S);
    abstained = false(N, S);
    T2 = NaN(N, S);
    Q = NaN(N, S);
    lostIndex = cell(1, S);
    lostCount = zeros(S, 1);
    lostRequired = zeros(S, 1);
    for k = 1:S
        [Xs, lost] = disturb(X, kind, grid(k), xAxis, tiltGrid);
        lostIndex{k} = find(lost);
        lostCount(k) = nnz(lost);
        lostRequired(k) = nnz(lost & required);
        if lostRequired(k) > 0
            if options.EdgePolicy == "error"
                error('patworks:validation:UnsupportedAxis', ...
                    ['A shift of %g loses %d required channel(s) at the edge of the measured ' ...
                    'axis; there is no support to interpolate from. Narrow the severity grid, ' ...
                    'declare fewer RequiredChannels or use EdgePolicy="abstain".'], ...
                    grid(k), lostRequired(k));
            end
            abstained(:, k) = true;
            continue
        end
        fill = lost & ~required;
        Xs(:, fill) = X(:, fill);
        Xs = Xs + noise;
        prediction = double(predictRows(fittedModel, Xs, options.Metadata));
        challenged(:, k) = prediction(:, options.Response);
        if diagnosticsAvailable
            T2(:, k) = detectors{1}.predictResiduals(Xs, Metadata=options.Metadata);
            Q(:, k) = detectors{2}.predictResiduals(Xs, Metadata=options.Metadata);
        end
    end

    change = challenged - original;
    % A scan that was not abstained but whose prediction is NaN or Inf
    % (for example a log or SNV step meeting a negative or flat spectrum)
    % delivered no usable result: it is a failed scan, not covered.
    evaluated = ~abstained;
    nonFinite = evaluated & ~isfinite(challenged);
    covered = evaluated & ~nonFinite;
    residual = NaN(N, S);
    if ~isempty(y)
        residual = challenged - y;
    end
    if criterion == "MaxAbsChange"
        failed = (covered & abs(change) > limit) | nonFinite;
    else
        failed = (covered & hasReference & abs(residual) > limit) | nonFinite;
    end
    alarm = false(N, S);
    if diagnosticsAvailable
        alarm = evaluated & (T2 > limits.T2 | Q > limits.Q);
    end

    summary = summarize(grid, change, residual, evaluated, covered, ...
        hasReference, failed, alarm, T2, Q, limits, diagnosticsAvailable, criterion, limit, ...
        options.MinCoverage, lostCount, lostRequired);

    passes = summary.Status == "pass";
    [boundaries, passingRange] = boundaryTable(grid, summary.Status, nominalIndex);
    inMandatory = grid >= mandatory(1) & grid <= mandatory(2);
    mandatoryFailures = grid(inMandatory & ~passes.');

    nominalIdentityError = max(abs(challenged(:, nominalIndex) - original));

    design = struct( ...
        'Study', "challengeModel", ...
        'Disturbance', kind, ...
        'SeverityUnits', severityUnits(kind, string(options.AxisUnits)), ...
        'Severity', grid, ...
        'NominalAdded', nominalAdded, ...
        'Axis', xAxis, ...
        'AxisUnits', string(options.AxisUnits), ...
        'Interpolation', "linear on Axis; no extrapolation, no wrapping", ...
        'RequiredChannels', required, ...
        'EdgePolicy', string(options.EdgePolicy), ...
        'Criterion', criterion, ...
        'Limit', limit, ...
        'MandatoryRange', mandatory, ...
        'MinCoverage', options.MinCoverage, ...
        'Response', options.Response, ...
        'NoiseSD', options.NoiseSD, ...
        'Seed', options.Seed, ...
        'RandomStream', "mrg32k3a, substream 1; one noise draw shared by every severity", ...
        'Confidence', options.Confidence, ...
        'Diagnostics', diagnosticsLabel(diagnosticsAvailable), ...
        'NumSamples', N, ...
        'NumChannels', P, ...
        'DataFingerprint', fingerprint(X), ...
        'References', y);

    result = struct( ...
        'Summary', summary, ...
        'Boundaries', boundaries, ...
        'PassingRange', passingRange, ...
        'Qualified', isempty(mandatoryFailures), ...
        'MandatoryFailures', mandatoryFailures, ...
        'Severity', grid, ...
        'OriginalPrediction', original, ...
        'ChallengedPrediction', challenged, ...
        'Change', change, ...
        'Abstained', abstained, ...
        'FailedSample', failed, ...
        'T2', T2, ...
        'Q', Q, ...
        'Alarm', alarm, ...
        'DiagnosticsAvailable', diagnosticsAvailable, ...
        'Limits', limits, ...
        'LostChannelIndex', {lostIndex}, ...
        'NominalIdentityError', nominalIdentityError, ...
        'Design', design);
end

function xAxis = resolveAxis(options, P, kind)
    if isempty(options.Axis)
        if isfield(options.Metadata, 'XAxis') && isnumeric(options.Metadata.XAxis) && ...
                numel(options.Metadata.XAxis) == P && all(isfinite(options.Metadata.XAxis))
            xAxis = reshape(double(options.Metadata.XAxis), 1, P);
        else
            xAxis = 1:P;
        end
    else
        if ~isvector(options.Axis) || numel(options.Axis) ~= P
            error('patworks:validation:AxisMismatch', ...
                'Axis length (%d) must match spectral width (%d).', numel(options.Axis), P);
        end
        xAxis = reshape(double(options.Axis), 1, P);
    end
    if any(kind == ["shift", "tilt"])
        steps = diff(xAxis);
        if P < 2 || ~(all(steps > 0) || all(steps < 0))
            error('patworks:validation:UnsupportedAxis', ...
                ['A %s needs a strictly increasing or decreasing axis of at least two ' ...
                'channels; this axis has repeated or unordered values.'], kind);
        end
    end
end

function required = resolveRequired(channels, P)
    required = true(1, P);
    if isempty(channels)
        return
    end
    if islogical(channels) && isvector(channels) && numel(channels) == P
        required = reshape(channels, 1, P);
    elseif isnumeric(channels) && isreal(channels) && isvector(channels) && ...
            all(isfinite(channels)) && all(channels == round(channels)) && ...
            all(channels >= 1 & channels <= P)
        required = false(1, P);
        required(channels) = true;
    else
        error('patworks:validation:InvalidRequiredChannels', ...
            'RequiredChannels must be channel indices in 1..%d or a logical mask of %d channels.', P, P);
    end
    if ~any(required)
        error('patworks:validation:InvalidRequiredChannels', ...
            'RequiredChannels must name at least one channel.');
    end
end

function [grid, nominalAdded] = resolveGrid(severity, kind)
    grid = unique(reshape(double(severity), 1, []));
    nominalAdded = ~any(grid == 0);
    if nominalAdded
        grid = unique([grid, 0]);
    end
    if kind == "gain" && any(grid <= -1)
        error('patworks:validation:InvalidSeverity', ...
            'A gain severity s scales X by 1+s, so s must be greater than -1.');
    end
end

function mandatory = resolveMandatory(range)
    mandatory = [-Inf Inf];
    if isempty(range)
        return
    end
    if numel(range) ~= 2 || any(isnan(range)) || range(1) > 0 || range(2) < 0
        error('patworks:validation:InvalidMandatoryRange', ...
            'MandatoryRange must be [low high] with low <= 0 <= high.');
    end
    mandatory = reshape(double(range), 1, 2);
end

function [Xs, lost] = disturb(X, kind, s, xAxis, tiltGrid)
    P = size(X, 2);
    lost = false(1, P);
    if s == 0
        Xs = X;   % nominal: the raw spectra, untouched
        return
    end
    switch kind
        case "shift"
            % The challenged instrument reports at axis value a what the
            % reference instrument measured at a - s.
            source = xAxis - s;
            lost = source < min(xAxis) | source > max(xAxis);
            [sortedAxis, order] = sort(xAxis);
            Xs = interp1(sortedAxis(:), X(:, order).', source(:), 'linear').';
            Xs(:, lost) = NaN;
        case "gain"
            Xs = X * (1 + s);
        case "offset"
            Xs = X + s;
        otherwise % "tilt"
            Xs = X + s * tiltGrid;
    end
end

function [detectors, limits] = fitDetectors(model, X, options, P, xAxis)
    detectors = {};
    limits = struct('T2', NaN, 'Q', NaN, 'Confidence', options.Confidence);
    Xcal = options.CalibrationX;
    if isempty(Xcal)
        return
    end
    if ~ismatrix(Xcal) || size(Xcal, 2) ~= P
        error('patworks:validation:CalibrationMismatch', ...
            'CalibrationX must be a matrix with %d channels, the width of X.', P);
    end
    % The calibration rows are not the held-out rows: only whole-data
    % metadata (the axis and units) applies to them, so the per-row
    % fields of the held-out X are left out.
    [~, ~, calMeta] = patworks.modelSelection.internal.splitRowMetadata( ...
        X, [], options.Metadata);
    if ~isfield(calMeta, 'XAxis')
        calMeta.XAxis = xAxis;
    end
    try
        t2 = fit(patworks.outliers.HotellingT2(model, Confidence=options.Confidence), ...
            Xcal, Metadata=calMeta);
        q = fit(patworks.outliers.QResiduals(model, Confidence=options.Confidence), ...
            Xcal, Metadata=calMeta);
    catch problem
        error('patworks:validation:DiagnosticsUnavailable', ...
            ['T² and Q limits need a fitted PLS or PCA model (alone or ending a Pipeline) ' ...
            'and its raw calibration spectra: %s'], problem.message);
    end
    detectors = {t2, q};
    limits.T2 = t2.PredictionLimit;
    limits.Q = q.CriticalValue;
end

function summary = summarize(grid, change, residual, evaluated, covered, ...
        hasReference, failed, alarm, T2, Q, limits, diagnosticsAvailable, criterion, limit, ...
        minCoverage, lostCount, lostRequired)
    [N, S] = size(change);
    numPredicted = sum(covered, 1).';
    numAbstained = N - sum(evaluated, 1).';
    numNonFinite = sum(evaluated & ~covered, 1).';
    coverage = numPredicted / N;
    withReference = covered & hasReference;
    numWithReference = sum(withReference, 1).';
    [bias, rmsep, meanChange, maxAbsChange, worst, criterionValue] = deal(NaN(S, 1));
    [numAlarms, numT2, numQ, numSilent] = deal(NaN(S, 1));
    numFailed = sum(failed, 1).';
    status = strings(S, 1);
    reason = strings(S, 1);
    detection = strings(S, 1);
    for k = 1:S
        rows = covered(:, k);
        if any(rows)
            meanChange(k) = mean(change(rows, k));
            % Rows without a finite prediction are excluded.
            magnitude = abs(change(:, k));
            magnitude(~rows) = NaN;
            [maxAbsChange(k), worst(k)] = max(magnitude);
        end
        refRows = withReference(:, k);
        if any(refRows)
            errors = residual(refRows, k);
            bias(k) = mean(errors);
            rmsep(k) = sqrt(mean(errors .^ 2));
        end
        if criterion == "MaxAbsChange"
            criterionValue(k) = maxAbsChange(k);
        else
            criterionValue(k) = rmsep(k);
        end
        failing = ["criterion" "coverage" "non-finite prediction"];
        failing = failing([criterionValue(k) > limit, coverage(k) < minCoverage, ...
            numNonFinite(k) > 0]);
        if ~isempty(failing)
            status(k) = "fail";
            reason(k) = strjoin(failing, ", ");
        elseif isnan(criterionValue(k))
            status(k) = "unevaluated";
            reason(k) = "no prediction to judge";
        else
            status(k) = "pass";
        end
        if diagnosticsAvailable
            numAlarms(k) = nnz(alarm(:, k));
            numT2(k) = nnz(evaluated(:, k) & T2(:, k) > limits.T2);
            numQ(k) = nnz(evaluated(:, k) & Q(:, k) > limits.Q);
            numSilent(k) = nnz(failed(:, k) & ~alarm(:, k));
        end
        if numFailed(k) == 0
            detection(k) = "";
        elseif ~diagnosticsAvailable
            detection(k) = "not assessed";
        elseif numSilent(k) == numFailed(k)
            detection(k) = "silent";
        elseif numSilent(k) > 0
            detection(k) = "partly silent";
        else
            detection(k) = "detected";
        end
    end
    numSamples = repmat(N, S, 1);
    summary = table(grid(:), status, reason, numSamples, numPredicted, numAbstained, ...
        numNonFinite, coverage, lostCount, lostRequired, numWithReference, bias, rmsep, meanChange, ...
        maxAbsChange, worst, criterionValue, numFailed, numAlarms, numT2, numQ, numSilent, ...
        detection, 'VariableNames', {'Severity', 'Status', 'FailureReason', 'NumSamples', ...
        'NumPredicted', 'NumAbstained', 'NumNonFinite', 'Coverage', 'LostChannels', 'LostRequiredChannels', ...
        'NumWithReference', 'Bias', 'RMSEP', 'MeanChange', 'MaxAbsChange', 'WorstSample', ...
        'CriterionValue', 'NumFailedSamples', 'NumAlarms', 'NumT2Alarms', 'NumQAlarms', ...
        'NumSilentFailures', 'Detection'});
end

function [boundaries, passingRange] = boundaryTable(grid, status, nominalIndex)
    S = numel(grid);
    passes = status == "pass";
    sides = {nominalIndex - 1:-1:1, nominalIndex + 1:S};
    names = ["lower"; "upper"];
    [tested, resolved] = deal(false(2, 1));
    [lastPass, firstFail, extreme, beyond] = deal(NaN(2, 1));
    interpretation = strings(2, 1);
    nominalPasses = passes(nominalIndex);
    for side = 1:2
        steps = sides{side};
        tested(side) = ~isempty(steps);
        extreme(side) = 0;
        if tested(side)
            extreme(side) = grid(steps(end));
        end
        beyond(side) = 0;
        if ~nominalPasses
            firstFail(side) = 0;
            resolved(side) = true;
            interpretation(side) = "nominal does not pass: no passing range";
            continue
        end
        lastPass(side) = 0;
        failedAt = find(~passes(steps), 1);
        if isempty(failedAt)
            if tested(side)
                lastPass(side) = extreme(side);
                interpretation(side) = sprintf( ...
                    "passes up to the tested extreme %g; the limit is unresolved", extreme(side));
            else
                interpretation(side) = "not tested on this side";
            end
            continue
        end
        resolved(side) = true;
        firstFail(side) = grid(steps(failedAt));
        if failedAt > 1
            lastPass(side) = grid(steps(failedAt - 1));
        end
        beyond(side) = nnz(passes(steps(failedAt + 1:end)));
        ending = "fails";
        if status(steps(failedAt)) == "unevaluated"
            ending = "is unevaluated";
        end
        interpretation(side) = sprintf("passes to %g, %s at %g", lastPass(side), ending, firstFail(side));
        if beyond(side) > 0
            interpretation(side) = interpretation(side) + sprintf( ...
                "; %d later pass(es) do not extend the range", beyond(side));
        end
    end
    boundaries = table(names, tested, lastPass, firstFail, resolved, extreme, beyond, ...
        interpretation, 'VariableNames', {'Direction', 'Tested', 'LastPassingSeverity', ...
        'FirstFailingSeverity', 'Resolved', 'TestedExtreme', 'PassesBeyondFailure', ...
        'Interpretation'});
    passingRange = lastPass.';
end

function units = severityUnits(kind, axisUnits)
    switch kind
        case "shift"
            units = "axis units";
            if strlength(axisUnits) > 0
                units = axisUnits;
            end
        case "gain"
            units = "relative gain (X multiplied by 1 + s)";
        case "offset"
            units = "X units";
        otherwise
            units = "X units at the upper axis end (-s at the lower end)";
    end
end

function label = diagnosticsLabel(available)
    label = "none";
    if available
        label = "Hotelling T² (prediction limit) and Q (Jackson-Mudholkar) of the fitted model";
    end
end

function value = fingerprint(X)
    % Size and weighted sums of X: equal for the same specimens in the
    % same order, different for almost any other data.
    weights = reshape(1:numel(X), size(X)) / numel(X);
    value = [size(X), sum(X, 'all'), sum(X .^ 2, 'all'), sum(X .* weights, 'all')];
end

function out = predictRows(model, X, metadata)
    if isempty(fieldnames(metadata))
        out = model.predict(X);
        return
    end
    try
        out = model.predict(X, Metadata=metadata);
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
    identifier = string(problem.identifier);
    tf = any(identifier == ["MATLAB:TooManyInputs", "MATLAB:maxrhs"]) || ...
        contains(identifier, ["NameValue", "nameValue", "UnrecognizedParameter", ...
        "InvalidParameter"]);
end
