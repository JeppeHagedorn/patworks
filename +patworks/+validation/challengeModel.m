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
    %                     in Axis units), "gain" (X*(1+s)), "offset" (X+s),
    %                     "tilt" (X + s*z, z from -1 at the lower to +1 at
    %                     the upper axis end; s in X units), "broadening"
    %                     (Gaussian line shape of FWHM s in Axis units,
    %                     s >= 0), "noise" (Gaussian noise of SD s in X
    %                     units, s >= 0) or "combined" (see Combination)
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
    %       Combination      - for "combined": struct of components and their
    %                          size per unit severity, names from
    %                          broadening, shift, gain, offset, tilt, noise
    %                          (default struct(): none). Applied in that
    %                          order whatever the field order
    %       NumRepeats       - independent noise draws (NoiseSD and the noise
    %                          component; default 1). Repeat 1 equals the
    %                          single-repeat study
    %       RepeatQuantile   - quantile of the per-repeat criterion values
    %                          that is judged (default 0.95)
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
    %                              NumQAlarms, NumSilentFailures, Detection,
    %                              NumRepeats, NumEvaluations,
    %                              CriterionMean, CriterionUpper,
    %                              EdgeChannels, FailureRate, AlarmRate,
    %                              T2AlarmRate, QAlarmRate (over
    %                              NumEvaluations)
    %       Boundaries           - table with a "lower" and an "upper" row:
    %                              Tested, LastPassingSeverity,
    %                              FirstFailingSeverity, Resolved,
    %                              TestedExtreme, PassesBeyondFailure,
    %                              Interpretation
    %       PassingRange         - [lower upper] contiguous passing sizes
    %       Qualified, MandatoryFailures - all sizes in MandatoryRange pass;
    %                              the sizes that do not
    %       OriginalPrediction   - n-by-1 prediction of the undisturbed X
    %       ChallengedPrediction, Change, FailedSample, T2, Q,
    %       Alarm                - n-by-S-by-NumRepeats per sample, size and
    %                              repeat (n-by-S with one repeat)
    %       Abstained            - n-by-S per sample and size
    %       LostChannelIndex     - 1-by-S cell of the channels without support
    %       EdgeChannelIndex     - 1-by-S cell of the broadening edge channels
    %       RepeatCriterion      - S-by-NumRepeats criterion value per repeat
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
    %       A broadening convolves each spectrum on Axis with a Gaussian of
    %       FWHM s (sigma = s/(2*sqrt(2*log(2)))), truncated at 8 sigma and
    %       renormalised to unit sum; at the axis ends the kernel is cut and
    %       renormalised (no wrap-around, no extrapolation) and a channel
    %       with more than 0.1 % of its kernel outside the measured range is
    %       reported as an edge channel. A noise of size s adds s times a
    %       standard normal draw; repeat r draws it from substream 2r of the
    %       local mrg32k3a stream (Seed) and NoiseSD from substream 2r-1,
    %       the same draws at every size, so the grid order does not change
    %       any result. "combined" applies the components of Combination,
    %       each of size coefficient*s, in the physical order broadening,
    %       shift, gain, offset, tilt, noise (gain then offset gives
    %       (1+g)*X + o). With several repeats a size is judged on the
    %       RepeatQuantile quantile of its per-repeat criterion values
    %       (CriterionUpper = CriterionValue); counts are pooled over the
    %       repeats.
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
    %   See also compareChallenges, plotChallenge, propagateSpectralUncertainty,
    %       patworks.outliers.HotellingT2, patworks.outliers.QResiduals

    arguments
        fittedModel
        X {mustBeNumeric, mustBeReal, mustBeFinite, mustBeNonempty}
        disturbance {mustBeTextScalar, mustBeMember(disturbance, ["shift", "gain", "offset", "tilt", ...
            "broadening", "noise", "combined"])}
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
        options.Combination (1,1) struct = struct()
        options.NumRepeats (1,1) double {mustBeReal, mustBeFinite, mustBeInteger, mustBePositive} = 1
        options.RepeatQuantile (1,1) double {mustBeReal, mustBeFinite, ...
            mustBeGreaterThan(options.RepeatQuantile, 0), mustBeLessThanOrEqual(options.RepeatQuantile, 1)} = 0.95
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
    names = componentNames();
    coefficients = resolveCombination(kind, options.Combination, names);
    xAxis = resolveAxis(options, P, coefficients, names);
    required = resolveRequired(options.RequiredChannels, P);

    [grid, nominalAdded] = resolveGrid(severity, coefficients, names);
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

    % Repeat r draws the detector noise (NoiseSD) from substream 2r-1 and
    % the noise component from substream 2r, the same draws at every
    % severity. Without a random element one repeat is computed and copied.
    R = options.NumRepeats;
    stochastic = options.NoiseSD > 0 || coefficients(names == "noise") ~= 0;
    computed = 1;
    if stochastic
        computed = R;
    end

    tiltGrid = zeros(1, P);
    if coefficients(names == "tilt") ~= 0
        low = min(xAxis);
        high = max(xAxis);
        tiltGrid = (xAxis - (low + high) / 2) / ((high - low) / 2);
    end

    challenged = NaN(N, S, R);
    abstained = false(N, S);
    T2 = NaN(N, S, R);
    Q = NaN(N, S, R);
    lostIndex = cell(1, S);
    edgeIndex = cell(1, S);
    lostCount = zeros(S, 1);
    lostRequired = zeros(S, 1);
    edgeCount = zeros(S, 1);
    for k = 1:S
        sizes = coefficients * grid(k);
        [Xd, lost, edge] = disturb(X, sizes, xAxis, tiltGrid);
        lostIndex{k} = find(lost);
        edgeIndex{k} = find(edge);
        lostCount(k) = nnz(lost);
        edgeCount(k) = nnz(edge);
        lostRequired(k) = nnz(lost & required);
        if lostRequired(k) > 0
            if options.EdgePolicy == "error"
                error('patworks:validation:UnsupportedAxis', ...
                    ['The shift at severity %g loses %d required channel(s) at the edge of the measured ' ...
                    'axis; there is no support to interpolate from. Narrow the severity grid, ' ...
                    'declare fewer RequiredChannels or use EdgePolicy="abstain".'], ...
                    grid(k), lostRequired(k));
            end
            abstained(:, k) = true;
            continue
        end
        fill = lost & ~required;
        noiseSize = sizes(names == "noise");
        for r = 1:computed
            Xs = Xd;
            if noiseSize ~= 0
                Xs = Xs + noiseSize * randn(patworks.internal.mcStreams(options.Seed, 2 * r), N, P);
            end
            Xs(:, fill) = X(:, fill);
            if options.NoiseSD > 0
                Xs = Xs + options.NoiseSD * ...
                    randn(patworks.internal.mcStreams(options.Seed, 2 * r - 1), N, P);
            end
            prediction = double(predictRows(fittedModel, Xs, options.Metadata));
            challenged(:, k, r) = prediction(:, options.Response);
            if diagnosticsAvailable
                T2(:, k, r) = detectors{1}.predictResiduals(Xs, Metadata=options.Metadata);
                Q(:, k, r) = detectors{2}.predictResiduals(Xs, Metadata=options.Metadata);
            end
        end
    end
    if computed < R
        challenged = repmat(challenged(:, :, 1), 1, 1, R);
        T2 = repmat(T2(:, :, 1), 1, 1, R);
        Q = repmat(Q(:, :, 1), 1, 1, R);
    end

    change = challenged - original;
    % A scan that was not abstained but whose prediction is NaN or Inf
    % (for example a log or SNV step meeting a negative or flat spectrum)
    % delivered no usable result: it is a failed scan, not covered.
    evaluated = repmat(~abstained, 1, 1, R);
    nonFinite = evaluated & ~isfinite(challenged);
    covered = evaluated & ~nonFinite;
    residual = NaN(N, S, R);
    if ~isempty(y)
        residual = challenged - y;
    end
    if criterion == "MaxAbsChange"
        failed = (covered & abs(change) > limit) | nonFinite;
    else
        failed = (covered & hasReference & abs(residual) > limit) | nonFinite;
    end
    alarm = false(N, S, R);
    if diagnosticsAvailable
        alarm = evaluated & (T2 > limits.T2 | Q > limits.Q);
    end

    [summary, repeatCriterion] = summarize(grid, change, residual, evaluated, covered, ...
        hasReference, failed, alarm, T2, Q, limits, diagnosticsAvailable, criterion, limit, ...
        options.MinCoverage, lostCount, lostRequired, edgeCount, options.RepeatQuantile);

    passes = summary.Status == "pass";
    [boundaries, passingRange] = boundaryTable(grid, summary.Status, nominalIndex);
    inMandatory = grid >= mandatory(1) & grid <= mandatory(2);
    mandatoryFailures = grid(inMandatory & ~passes.');

    nominalIdentityError = max(abs(challenged(:, nominalIndex, :) - original), [], 'all');

    design = struct( ...
        'Study', "challengeModel", ...
        'Disturbance', kind, ...
        'SeverityUnits', severityUnits(kind, string(options.AxisUnits)), ...
        'Combination', cell2struct(num2cell(coefficients(:)), cellstr(names(:)), 1), ...
        'Order', strjoin(names, " -> "), ...
        'Severity', grid, ...
        'NominalAdded', nominalAdded, ...
        'Axis', xAxis, ...
        'AxisUnits', string(options.AxisUnits), ...
        'Interpolation', "shift: linear on Axis; broadening: Gaussian kernel on Axis " + ...
            "truncated at 8 sigma and renormalised at the axis ends; no extrapolation, no wrapping", ...
        'RequiredChannels', required, ...
        'EdgePolicy', string(options.EdgePolicy), ...
        'Criterion', criterion, ...
        'Limit', limit, ...
        'MandatoryRange', mandatory, ...
        'MinCoverage', options.MinCoverage, ...
        'Response', options.Response, ...
        'NoiseSD', options.NoiseSD, ...
        'Seed', options.Seed, ...
        'NumRepeats', R, ...
        'RepeatQuantile', options.RepeatQuantile, ...
        'RandomStream', "mrg32k3a; repeat r: NoiseSD from substream 2r-1, the noise " + ...
            "component from substream 2r; the same draws at every severity", ...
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
        'EdgeChannelIndex', {edgeIndex}, ...
        'RepeatCriterion', repeatCriterion, ...
        'NominalIdentityError', nominalIdentityError, ...
        'Design', design);
end

function names = componentNames()
    % The components in the physical order they are applied: line shape,
    % axis, intensity, baseline, detector.
    names = ["broadening", "shift", "gain", "offset", "tilt", "noise"];
end

function coefficients = resolveCombination(kind, combination, names)
    % Size of each component per unit severity, in componentNames order.
    given = string(fieldnames(combination));
    coefficients = zeros(1, numel(names));
    if kind ~= "combined"
        if ~isempty(given)
            error('patworks:validation:InvalidCombination', ...
                'Combination applies only to the "combined" disturbance, not to "%s".', kind);
        end
        coefficients(names == kind) = 1;
        return
    end
    if isempty(given)
        error('patworks:validation:InvalidCombination', ...
            ['A "combined" disturbance needs Combination=struct(name, coefficient, ...) ' ...
            'with names from %s.'], strjoin(names, ", "));
    end
    unknown = given(~ismember(given, names));
    if ~isempty(unknown)
        error('patworks:validation:InvalidCombination', ...
            'Unknown Combination component(s) %s; use %s.', strjoin(unknown.', ", "), strjoin(names, ", "));
    end
    for k = 1:numel(given)
        value = combination.(char(given(k)));
        if ~(isnumeric(value) && isreal(value) && isscalar(value) && isfinite(value))
            error('patworks:validation:InvalidCombination', ...
                'Combination.%s must be a real, finite numeric scalar (its size per unit severity).', ...
                given(k));
        end
        coefficients(names == given(k)) = double(value);
    end
end

function xAxis = resolveAxis(options, P, coefficients, names)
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
    usesAxis = ismember(names, ["broadening", "shift", "tilt"]) & coefficients ~= 0;
    if any(usesAxis)
        steps = diff(xAxis);
        if P < 2 || ~(all(steps > 0) || all(steps < 0))
            error('patworks:validation:UnsupportedAxis', ...
                ['A %s needs a strictly increasing or decreasing axis of at least two ' ...
                'channels; this axis has repeated or unordered values.'], strjoin(names(usesAxis), " and "));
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

function [grid, nominalAdded] = resolveGrid(severity, coefficients, names)
    grid = unique(reshape(double(severity), 1, []));
    nominalAdded = ~any(grid == 0);
    if nominalAdded
        grid = unique([grid, 0]);
    end
    if any(coefficients(names == "gain") * grid <= -1)
        error('patworks:validation:InvalidSeverity', ...
            'A gain of size g scales X by 1+g, so every gain size must be greater than -1.');
    end
    if any(coefficients(names == "broadening") * grid < 0)
        error('patworks:validation:InvalidSeverity', ...
            ['A broadening size is the FWHM of the instrument line shape, so it must be ' ...
            'nonnegative: give severities of one sign.']);
    end
    if any(coefficients(names == "noise") * grid < 0)
        error('patworks:validation:InvalidSeverity', ...
            'A noise size is a standard deviation, so it must be nonnegative: give severities of one sign.');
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

function [Xs, lost, edge] = disturb(X, sizes, xAxis, tiltGrid)
    % The deterministic components, in physical order (componentNames):
    % broadening, shift, gain, offset, tilt. The noise is added by the
    % caller. A component of size 0 is skipped, so size 0 everywhere
    % returns the raw spectra untouched.
    P = size(X, 2);
    lost = false(1, P);
    edge = false(1, P);
    Xs = X;
    if sizes(1) ~= 0
        [Xs, edge] = broaden(Xs, sizes(1), xAxis);
    end
    if sizes(2) ~= 0
        % The challenged instrument reports at axis value a what the
        % reference instrument measured at a - s.
        source = xAxis - sizes(2);
        lost = source < min(xAxis) | source > max(xAxis);
        [sortedAxis, order] = sort(xAxis);
        Xs = interp1(sortedAxis(:), Xs(:, order).', source(:), 'linear').';
        Xs(:, lost) = NaN;
    end
    if sizes(3) ~= 0
        Xs = Xs * (1 + sizes(3));
    end
    if sizes(4) ~= 0
        Xs = Xs + sizes(4);
    end
    if sizes(5) ~= 0
        Xs = Xs + sizes(5) * tiltGrid;
    end
end

function [Xs, edge] = broaden(X, fwhm, xAxis)
    % Gaussian line shape of full width at half maximum FWHM (axis units)
    % on the axis: x_s(a_j) = sum_k w_jk x(a_k), with w_jk proportional to
    % K(a_j - a_k) times the width of channel k, truncated at 8 sigma and
    % renormalised to unit sum, so at the axis ends the kernel is cut and
    % renormalised (no wrap-around, no extrapolation). A channel is an edge
    % channel when more than 0.1 % of its continuous kernel lies outside
    % the measured range.
    sigma = fwhm / (2 * sqrt(2 * log(2)));
    a = reshape(xAxis, [], 1);
    P = numel(a);
    spacing = abs(diff(a));
    widths = ([spacing(1); spacing] + [spacing; spacing(end)]) / 2;
    radius = 8 * sigma;
    [rows, cols, weights] = deal(cell(P, 1));
    for j = 1:P
        near = find(abs(a - a(j)) <= radius);
        w = exp(-(a(near) - a(j)) .^ 2 / (2 * sigma ^ 2)) .* widths(near);
        rows{j} = repmat(j, numel(near), 1);
        cols{j} = near;
        weights{j} = w / sum(w);
    end
    W = sparse(vertcat(rows{:}), vertcat(cols{:}), vertcat(weights{:}), P, P);
    Xs = full(X * W.');
    outside = 0.5 * erfc((a - min(a)) / (sigma * sqrt(2))) + ...
        0.5 * erfc((max(a) - a) / (sigma * sqrt(2)));
    edge = reshape(outside > 1e-3, 1, P);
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

function [summary, repeatCriterion] = summarize(grid, change, residual, evaluated, covered, ...
        hasReference, failed, alarm, T2, Q, limits, diagnosticsAvailable, criterion, limit, ...
        minCoverage, lostCount, lostRequired, edgeCount, quantileLevel)
    % Arrays are scans x severities x repeats. Counts other than NumSamples
    % and NumAbstained are scan-repeats pooled over the repeats; with one
    % repeat they are scan counts.
    [N, S, R] = size(change);
    numEvaluations = reshape(sum(evaluated, [1 3]), S, 1);
    numPredicted = reshape(sum(covered, [1 3]), S, 1);
    numNonFinite = numEvaluations - numPredicted;
    numAbstained = N - numEvaluations / R;
    coverage = numPredicted / (N * R);
    withReference = covered & hasReference;
    numWithReference = reshape(sum(withReference, [1 3]), S, 1);
    [bias, rmsep, meanChange, maxAbsChange, worst] = deal(NaN(S, 1));
    [criterionMean, criterionUpper] = deal(NaN(S, 1));
    [numAlarms, numT2, numQ, numSilent] = deal(NaN(S, 1));
    numFailed = reshape(sum(failed, [1 3]), S, 1);
    repeatCriterion = NaN(S, R);
    status = strings(S, 1);
    reason = strings(S, 1);
    detection = strings(S, 1);
    for k = 1:S
        rows = covered(:, k, :);
        if any(rows, 'all')
            values = change(:, k, :);
            meanChange(k) = mean(values(rows));
            % Scan-repeats without a finite prediction are excluded.
            magnitude = abs(values(:));
            magnitude(~rows(:)) = NaN;
            [maxAbsChange(k), at] = max(magnitude);
            worst(k) = mod(at - 1, N) + 1;
        end
        refRows = withReference(:, k, :);
        if any(refRows, 'all')
            errors = residual(:, k, :);
            errors = errors(refRows);
            bias(k) = mean(errors);
            rmsep(k) = sqrt(mean(errors .^ 2));
        end
        for r = 1:R
            if criterion == "MaxAbsChange"
                repeatRows = covered(:, k, r);
                if any(repeatRows)
                    repeatCriterion(k, r) = max(abs(change(repeatRows, k, r)));
                end
            else
                repeatRows = withReference(:, k, r);
                if any(repeatRows)
                    repeatCriterion(k, r) = sqrt(mean(residual(repeatRows, k, r) .^ 2));
                end
            end
        end
        [criterionMean(k), criterionUpper(k)] = repeatSummary(repeatCriterion(k, :), quantileLevel);
        failing = ["criterion" "coverage" "non-finite prediction"];
        failing = failing([criterionUpper(k) > limit, coverage(k) < minCoverage, ...
            numNonFinite(k) > 0]);
        if ~isempty(failing)
            status(k) = "fail";
            reason(k) = strjoin(failing, ", ");
        elseif isnan(criterionUpper(k))
            status(k) = "unevaluated";
            reason(k) = "no prediction to judge";
        else
            status(k) = "pass";
        end
        if diagnosticsAvailable
            numAlarms(k) = nnz(alarm(:, k, :));
            numT2(k) = nnz(evaluated(:, k, :) & T2(:, k, :) > limits.T2);
            numQ(k) = nnz(evaluated(:, k, :) & Q(:, k, :) > limits.Q);
            numSilent(k) = nnz(failed(:, k, :) & ~alarm(:, k, :));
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
    % The criterion judged is the upper quantile over the repeats (with
    % one repeat, the single value).
    criterionValue = criterionUpper;
    numSamples = repmat(N, S, 1);
    numRepeats = repmat(R, S, 1);
    % Rates of the plot's second panel; 0/0 (nothing evaluated) is NaN.
    failureRate = numFailed ./ numEvaluations;
    alarmRate = numAlarms ./ numEvaluations;
    t2Rate = numT2 ./ numEvaluations;
    qRate = numQ ./ numEvaluations;
    summary = table(grid(:), status, reason, numSamples, numPredicted, numAbstained, ...
        numNonFinite, coverage, lostCount, lostRequired, numWithReference, bias, rmsep, meanChange, ...
        maxAbsChange, worst, criterionValue, numFailed, numAlarms, numT2, numQ, numSilent, ...
        detection, numRepeats, numEvaluations, criterionMean, criterionUpper, edgeCount, ...
        failureRate, alarmRate, t2Rate, qRate, 'VariableNames', {'Severity', 'Status', ...
        'FailureReason', 'NumSamples', 'NumPredicted', 'NumAbstained', 'NumNonFinite', ...
        'Coverage', 'LostChannels', 'LostRequiredChannels', 'NumWithReference', 'Bias', ...
        'RMSEP', 'MeanChange', 'MaxAbsChange', 'WorstSample', 'CriterionValue', ...
        'NumFailedSamples', 'NumAlarms', 'NumT2Alarms', 'NumQAlarms', 'NumSilentFailures', ...
        'Detection', 'NumRepeats', 'NumEvaluations', 'CriterionMean', 'CriterionUpper', ...
        'EdgeChannels', 'FailureRate', 'AlarmRate', 'T2AlarmRate', 'QAlarmRate'});
end

function [average, upper] = repeatSummary(values, quantileLevel)
    % Mean and upper empirical quantile (the ceil(q*R)-th smallest value,
    % no interpolation) of the per-repeat criterion values.
    values = sort(values(~isnan(values)));
    average = NaN;
    upper = NaN;
    if isempty(values)
        return
    end
    average = mean(values);
    position = max(1, ceil(quantileLevel * numel(values) - 1e-9));
    upper = values(position);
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
        case "tilt"
            units = "X units at the upper axis end (-s at the lower end)";
        case "broadening"
            units = "FWHM in axis units";
            if strlength(axisUnits) > 0
                units = "FWHM in " + axisUnits;
            end
        case "noise"
            units = "noise SD in X units";
        otherwise
            units = "common scale: each component's size is its Combination coefficient times s";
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
