function [T, limits] = sampleDiagnostics(model, data, options)
    %sampleDiagnostics - Leverage, residuals, Q, T² and Cook's distance of every sample
    %   T = patworks.diagnostics.sampleDiagnostics(MODEL, D) returns a table
    %   with one row per row of D, in the order of D: who the sample is
    %   (Row, SampleID, Occurrence, Cohort), its reference, prediction and
    %   residual, leverage, studentized residual, Hotelling T², Q residual
    %   and Cook's distance, each also scaled by its limit. Use it to find
    %   the samples to look at before trusting a latent-variable model;
    %   these are the numbers behind patworks.plotting.OutlierTriagePlot and
    %   the outlier triage of patworks.diagnostics.summarizeWorkflow.
    %   [T, LIMITS] = sampleDiagnostics(...) also returns the limits.
    %   Ask patworks.diagnostics.sampleDiagnosticsSupport(MODEL) first to
    %   learn which columns a model has, without calling this function.
    %
    %   Only the training rows (the calibration samples MODEL was fitted on,
    %   all of them, in their original order) set the limits, the centring
    %   and the residual variance. Every other row is projected into the
    %   fitted model as a new sample.
    %
    %   Inputs:
    %       MODEL - fitted patworks.regression.PLS, PCR, RobustPLS or
    %               KernelPLS, or patworks.classification.PLSDA, alone or at
    %               the end of a Pipeline (deterministic, row-preserving
    %               preprocessing)
    %       D     - SpectralData with responses (Y; for PLSDA its class
    %               column), or a numeric matrix of raw spectra with Y= (or
    %               Labels= for PLSDA)
    %
    %   Options:
    %       Y            - responses of a numeric D (NaN for a test sample
    %                      without a reference); not with SpectralData
    %       Labels       - class labels of a numeric D for PLSDA (numeric,
    %                      string, categorical or cellstr; missing, NaN or
    %                      "" for a test sample without a label)
    %       TrainingRows - the training rows: logical mask or row indices
    %                      (default: rows whose Samples.Role is
    %                      "calibration"; all rows when D has no Role column
    %                      or is a matrix)
    %       Response     - response column to diagnose (1); for PLSDA the
    %                      class (index into MODEL.Classes)
    %       Confidence   - confidence of the T² and Q limits (RobustPLS: of
    %                      its distance cutoffs), in (0,1) (0.95)
    %       Method       - Cook's distance: "conditional" (default; fitted LVs
    %                      and preprocessing fixed, fast) or "refit" (refit
    %                      without each training sample; slow), as in
    %                      regressionInfluence (PLS and PCR)
    %       NJobs        - parallel workers for Method="refit" ("auto")
    %       Metadata     - pipeline metadata (default: the axis of D)
    %
    %   Result T (table, one row per row of D; its row dimension is named
    %   "Sample" so that Row can be a variable). A column a model does not
    %   define is NaN in every row (sampleDiagnosticsSupport gives the
    %   reason):
    %       Row                 - row of D (1-based)
    %       SampleID            - Samples.SampleID as text ("1".."n" for a matrix)
    %       Occurrence          - which scan with that SampleID, in row order
    %       Cohort              - lower-case Samples.Role (an empty role is
    %                             "calibration"); without a Role
    %                             column "calibration" for training rows and
    %                             "test" for the others
    %       Training            - true for a training row
    %       Reference, Predicted, Residual - selected response, prediction
    %                             with all LVs, and Reference - Predicted
    %                             (PLSDA: the 0/1 indicator of the class,
    %                             its PLS2 fitted value and their difference)
    %       Leverage            - training: hat value of the scores with the
    %                             intercept, 1/N + t*inv(T'T)*t' (Hoaglin &
    %                             Welsch 1978); other rows: 1/N +
    %                             (t-tbar)*inv(Tc'Tc)*(t-tbar)' against the
    %                             centred calibration scores Tc (the h of
    %                             StudentizedResidual; not bounded by 1)
    %       StudentizedResidual - signed; training: e/sqrt(s²(1-h)); other
    %                             rows: e/sqrt(s²(1+h)), s² = SSE/(N-A-1),
    %                             the intercept counted as a parameter
    %                             (internally studentized residual, Cook &
    %                             Weisberg 1982)
    %       T2, Q               - Hotelling T² with score variances on an
    %                             N-1 divisor (every model) and Q (squared X
    %                             residual) with the Jackson & Mudholkar
    %                             (1979) limit. RobustPLS: squared robust
    %                             score and orthogonal distances. T2 and its
    %                             limits are those of
    %                             patworks.outliers.HotellingT2 and of the
    %                             PLS and PCA inspectors (one definition)
    %       CooksDistance       - training rows: Cook's distance (Cook 1977)
    %                             of Method; other rows: NaN (a row outside
    %                             the fit has no deletion influence)
    %       ReducedT2           - T2 over the limit of its cohort: training
    %                             rows the calibration limit
    %                             (N-1)^2/N*Beta^-1(C; A/2, (N-A-1)/2), other
    %                             rows the new-row limit
    %                             A(N^2-1)/(N(N-A))*F^-1(C; A, N-A) (Tracy, Young
    %                             & Mason 1992; exact for fixed variables
    %                             under normality, the standard
    %                             approximation for fitted latent scores);
    %                             comparable across models
    %       ReducedQ, NormalizedCooksD - Q and CooksDistance divided by their
    %                             limits (above 1 = above)
    %       AbsStudentizedY     - abs(StudentizedResidual)
    %       Archetype           - "inlier", "good-leverage" (T² above, Q and
    %                             the assay signal not), "spectral-residual"
    %                             (Q above), "influential-assay-suspect"
    %                             (training rows: Cook's above 4/N and
    %                             |studentized| > 2; other rows: prediction-
    %                             form |studentized| > 2), or "not-assessed"
    %                             (no T² and no Q: KernelPLS). RobustPLS uses
    %                             the robust outlier maps instead: "inlier",
    %                             "good-leverage", "bad-leverage",
    %                             "vertical-outlier", "spectral-residual"
    %                             (orthogonal outlier)
    %   Model-specific columns follow:
    %       PLSDA     - Class (label of D) and PredictedClass (nearest
    %                   centroid), as text
    %       RobustPLS - ScoreDistance and OrthogonalDistance (Hubert &
    %                   Vanden Branden 2003, sec. 5), StandardizedResidual
    %                   (residual over the robust residual SD)
    %
    %   Result LIMITS (struct): T2CalibrationLimit and T2PredictionLimit
    %   (the T² limits of training and other rows; T2Critical equals
    %   T2CalibrationLimit), QCritical, CooksDCutoff
    %   (4/N, a screening line), StudentizedCutoff (2), Confidence,
    %   Response, Method, NumTraining, NumComponents, ModelKind, Unavailable
    %   (table of the columns that are NaN and why), TrainingOnly (table of
    %   the columns that are NaN for non-training rows and why),
    %   StableComponents (the components the statistics use: fewer than
    %   NumComponents when a PLS extracted fewer stable ones, e.g. on a
    %   rank-deficient X; T² and its limits, leverage, the studentized
    %   residual and Cook's distance then all use those) and References;
    %   PLSDA adds
    %   Classes and Class; RobustPLS adds ScoreCutoff (sqrt(chi2^-1(C; A))),
    %   OrthogonalCutoff ((m + s*z_C)^(3/2), univariate MCD of OD^(2/3) of
    %   the training rows; an OD at its row's rounding level is 0, as
    %   RobustPLS counts it, so a rank-A X gives a cutoff of 0) and
    %   StandardizedResidualCutoff (sqrt(chi2^-1(C; 1))).
    %   Limits a model does not define are NaN.
    %
    %   Notes:
    %       Per model: PLS and PCR have every column (Cook's distance for
    %       training rows only; PCR: T² and Q of its
    %       PCA part, residuals and Cook's distance of the regression on the
    %       scores; FitIntercept=false is not supported). PLSDA has T², Q,
    %       leverage and the class-indicator residual; no studentized
    %       residual (0/1 responses) and no Cook's distance (no published
    %       definition for PLS-DA). RobustPLS has the robust distances and
    %       standardized residual; no leverage or Cook's distance. KernelPLS
    %       has the exact feature-space leverage (Rosipal & Trejo 2001: the
    %       fit is T*T'*Y) and the studentized residual; no T², Q or Cook's
    %       distance. Any other model raises
    %       patworks:diagnostics:UnsupportedModel with the reason
    %       sampleDiagnosticsSupport gives.
    %       Spectra with NaN or Inf raise patworks:diagnostics:MissingValues
    %       (also for a model fitted with MissingX="em").
    %       Training rows that are not the model's calibration samples raise
    %       patworks:diagnostics:InfluenceCalibrationOnly; a training row
    %       without a finite reference (PLSDA: a label) raises
    %       patworks:diagnostics:MissingResponses.
    %       For PLS the values are identical to those of OutlierTriagePlot
    %       for the same calibration and test rows. Guide: docs/DIAGNOSTICS.md.
    %
    %   Example:
    %       d = patworks.datasets.load("beer");
    %       model = fit(patworks.regression.PLS(NumComponents=4), d.role("calibration"));
    %       [T, limits] = patworks.diagnostics.sampleDiagnostics(model, d);
    %       T = sortrows(T, "ReducedQ", "descend");
    %       disp(T(1:5, ["Row" "SampleID" "Cohort" "Leverage" "ReducedT2" "ReducedQ" "NormalizedCooksD"]))
    %       fprintf("Q limit %.3g, T2 limit (new rows) %.3g\n", limits.QCritical, limits.T2PredictionLimit);
    %
    %   See also patworks.diagnostics.sampleDiagnosticsSupport,
    %   patworks.diagnostics.regressionInfluence,
    %   patworks.plotting.OutlierTriagePlot, patworks.outliers.HotellingT2,
    %   patworks.outliers.QResiduals, patworks.Curation
    arguments
        model
        data
        options.Y {mustBeNumeric, mustBeReal} = []
        options.Labels = []
        options.TrainingRows {mustBeRowSelection} = []
        options.Response (1,1) {mustBeNumeric, mustBeReal, mustBeFinite, mustBeInteger, mustBePositive} = 1
        options.Confidence (1,1) {mustBeNumeric, mustBeReal, mustBeFinite, ...
            mustBeGreaterThan(options.Confidence, 0), mustBeLessThan(options.Confidence, 1)} = 0.95
        options.Method {mustBeTextScalar, mustBeMember(options.Method, ["conditional", "refit"])} = "conditional"
        options.NJobs {patworks.internal.mustBeParallelJobs} = "auto"
        options.Metadata (1,1) {mustBeA(options.Metadata, 'struct')} = struct()
    end
    support = patworks.diagnostics.sampleDiagnosticsSupport(model);
    if ~support.Supported
        error('patworks:diagnostics:UnsupportedModel', '%s', support.Reason);
    end
    kind = support.ModelKind;
    requireFitted(model);
    [X, Y, sampleIDs, roles, metadata] = unpack(data, options, kind);
    n = size(X, 1);
    incomplete = find(any(~isfinite(X), 2));
    if ~isempty(incomplete)
        error('patworks:diagnostics:MissingValues', ...
            ['sampleDiagnostics needs complete spectra: rows %s have NaN or Inf values. ' ...
            'T², Q and leverage are defined for complete rows only (a model fitted with ' ...
            'MissingX="em" is supported for complete data); remove or impute those rows.'], ...
            strjoin(string(incomplete.'), ", "));
    end
    training = trainingMask(options.TrainingRows, roles, n);
    if kind ~= "plsda" && options.Response > size(Y, 2)
        error('patworks:diagnostics:InvalidTarget', ...
            'Response (%d) exceeds the %d response column(s).', options.Response, size(Y, 2));
    end
    calRows = find(training);
    testRows = find(~training);
    if kind == "plsda"
        missing = ismissing(Y(calRows));
    else
        missing = any(~isfinite(Y(calRows, :)), 2);
    end
    if any(missing)
        error('patworks:diagnostics:MissingResponses', ...
            'Every training row needs a finite reference value (rows %s).', ...
            strjoin(string(calRows(missing).'), ", "));
    end
    XTest = [];
    YTest = [];
    if ~isempty(testRows)
        XTest = X(testRows, :);
        YTest = Y(testRows, :);
        if kind ~= "plsda"
            YTest(~isfinite(YTest)) = NaN;
        end
    end

    % Statistics in the order calibration rows, then test rows.
    order = [calRows; testRows];
    [~, back] = sort(order);
    extra = table();
    if kind == "pls" || kind == "pcr"
        triage = patworks.diagnostics.internal.outlierTriage(model, X(calRows, :), Y(calRows, :), ...
            XTest=XTest, YTest=YTest, Confidence=options.Confidence, Response=options.Response, ...
            Metadata=metadata, Method=options.Method, NJobs=options.NJobs);
        stats = triage.Statistics(back, :);
        scaled = triage.TriageTable(back, {'ReducedT2', 'ReducedQ', 'NormalizedCooksD', 'AbsStudentizedY', 'Archetype'});
        limits = triage.Limits;
        limits.StudentizedCutoff = 2;
    else
        common = {'Response', options.Response, 'Metadata', metadata};
        switch kind
            case "plsda"
                R = patworks.diagnostics.internal.plsdaStatistics(model, X(calRows, :), Y(calRows), ...
                    XTest, Y(testRows), common{:}, 'Confidence', options.Confidence);
            case "robustpls"
                R = patworks.diagnostics.internal.robustStatistics(model, X(calRows, :), Y(calRows, :), ...
                    XTest, YTest, common{:}, 'Confidence', options.Confidence);
            otherwise % "kernelpls"
                R = patworks.diagnostics.internal.kernelStatistics(model, X(calRows, :), Y(calRows, :), ...
                    XTest, YTest, common{:});
        end
        stats = R.Statistics(back, :);
        if width(R.Extra) > 0
            extra = R.Extra(back, :);
        end
        limits = R.Limits;
        % Each cohort against its own T² limit: calibration rows against
        % the calibration limit, the others against the new-row limit.
        t2Limit = repmat(limits.T2PredictionLimit, n, 1);
        t2Limit(training) = limits.T2CalibrationLimit;
        redT2 = stats.T2 ./ t2Limit;
        redQ = stats.Q / limits.QCritical;
        normCook = stats.CooksDistance / limits.CooksDCutoff;
        absStud = abs(stats.StudentizedResidual);
        if kind == "robustpls"
            archetype = patworks.diagnostics.internal.robustArchetypes(extra.ScoreDistance, ...
                extra.OrthogonalDistance, extra.StandardizedResidual, limits.ScoreCutoff, ...
                limits.OrthogonalCutoff, limits.StandardizedResidualCutoff);
        else
            archetype = patworks.diagnostics.internal.triageArchetypes(redT2, redQ, normCook, ...
                absStud, training);
        end
        scaled = table(redT2, redQ, normCook, absStud, archetype, ...
            'VariableNames', {'ReducedT2', 'ReducedQ', 'NormalizedCooksD', 'AbsStudentizedY', 'Archetype'});
    end

    if isempty(roles)
        cohort = repmat("test", n, 1);
        cohort(training) = "calibration";
    else
        cohort = roles;
    end
    T = table(sampleIDs, occurrences(sampleIDs), cohort, training, ...
        'VariableNames', {'SampleID', 'Occurrence', 'Cohort', 'Training'});
    T = [T, stats, scaled, extra];
    % "Row" is the default name of a table's row dimension; rename the
    % dimension so the row number can be a variable named Row.
    T.Properties.DimensionNames{1} = 'Sample';
    T = addvars(T, (1:n).', 'Before', 1, 'NewVariableNames', 'Row');

    estimatorLimits = limits;
    limits = struct('T2Critical', estimatorLimits.T2CalibrationLimit, ...
        'T2CalibrationLimit', estimatorLimits.T2CalibrationLimit, ...
        'T2PredictionLimit', estimatorLimits.T2PredictionLimit, 'QCritical', estimatorLimits.QCritical, ...
        'CooksDCutoff', estimatorLimits.CooksDCutoff, 'Confidence', double(options.Confidence), ...
        'StudentizedCutoff', estimatorLimits.StudentizedCutoff, 'Response', double(options.Response), ...
        'Method', string(options.Method), 'NumTraining', numel(calRows), ...
        'NumComponents', double(componentCount(model)), 'ModelKind', kind, ...
        'Unavailable', support.Unavailable, 'TrainingOnly', support.TrainingOnly, ...
        'References', support.References);
    % The components the statistics use: fewer than NumComponents when a
    % PLS extracted fewer stable ones (every statistic then uses those
    % only).
    limits.StableComponents = limits.NumComponents;
    if isfield(estimatorLimits, 'StableComponents')
        limits.StableComponents = double(estimatorLimits.StableComponents);
    end
    for name = setdiff(support.Limits, string(fieldnames(limits)).', 'stable')
        limits.(name) = estimatorLimits.(name);
    end
end

function requireFitted(model)
    estimator = finalEstimator(model);
    if ~isprop(model, 'IsFitted') || ~model.IsFitted || ~estimator.IsFitted
        error('patworks:estimator:NotFitted', 'Supply a fitted model or Pipeline.');
    end
end

function count = componentCount(model)
    estimator = finalEstimator(model);
    if isprop(estimator, 'NumComponentsFitted')
        count = estimator.NumComponentsFitted;
    else
        count = estimator.NumComponents;
    end
end

function estimator = finalEstimator(model)
    estimator = model;
    while isa(estimator, 'patworks.Pipeline') && ~isempty(estimator.Steps)
        estimator = estimator.Steps{end};
    end
end

function [X, Y, sampleIDs, roles, metadata] = unpack(data, options, kind)
    % Y is the numeric responses, or for PLS-DA the class labels as a
    % string column (missing: no label).
    roles = strings(0, 1);
    metadata = options.Metadata;
    isClassifier = kind == "plsda";
    if isClassifier && ~isempty(options.Y)
        error('patworks:diagnostics:LabelsExpected', ...
            'A PLS-DA model takes class labels: give Labels= (or SpectralData with a class column), not Y=.');
    end
    if ~isClassifier && ~isempty(options.Labels)
        error('patworks:diagnostics:LabelsGiven', ...
            'Labels= is for a PLS-DA model; give the responses of a regression model as Y=.');
    end
    if isa(data, 'patworks.SpectralData')
        if ~isempty(options.Y) || ~isempty(options.Labels)
            error('patworks:diagnostics:ResponsesGiven', ...
                'SpectralData carries its responses and labels; Y= and Labels= are for a numeric matrix only.');
        end
        X = data.X;
        if isClassifier
            Y = labelStrings(data.classLabels());
        else
            Y = data.Y;
        end
        sampleIDs = reshape(string(data.SampleID), [], 1);
        samples = data.Samples;
        if ismember('Role', samples.Properties.VariableNames)
            roles = lower(reshape(string(samples.Role), [], 1));
            % A row without a role is calibration, as in patworks.app.Data.
            roles(ismissing(roles) | strlength(roles) == 0) = "calibration";
        end
        % The static axis metadata only: SampleIDs are row metadata and
        % training and test rows are passed separately.
        dataMeta = data.metadata();
        names = setdiff(fieldnames(dataMeta), {'SampleIDs'});
        for k = 1:numel(names)
            if ~isfield(metadata, names{k})
                metadata.(names{k}) = dataMeta.(names{k});
            end
        end
    elseif isnumeric(data) && ismatrix(data)
        X = double(data);
        mustBeReal(X);
        if isClassifier
            Y = labelStrings(options.Labels);
        else
            Y = double(options.Y);
            if isvector(Y) && numel(Y) == size(X, 1)
                Y = Y(:);
            end
        end
        sampleIDs = string(1:size(X, 1)).';
    else
        error('patworks:diagnostics:InvalidData', ...
            'Data must be SpectralData or a numeric samples-by-variables matrix.');
    end
    if isempty(X)
        error('patworks:diagnostics:InvalidData', 'Data must have at least one sample and variable.');
    end
    if isempty(Y)
        if isClassifier
            error('patworks:diagnostics:MissingResponses', ...
                'Class labels are required: SpectralData with a class column, or Labels= for a matrix.');
        end
        error('patworks:diagnostics:MissingResponses', ...
            'Reference values are required: SpectralData with Y, or Y= for a matrix.');
    end
    if size(Y, 1) ~= size(X, 1)
        error('patworks:diagnostics:SampleMismatch', ...
            'Y must have one row per sample (%d), not %d.', size(X, 1), size(Y, 1));
    end
end

function labels = labelStrings(labels)
    % Class labels as a string column; NaN, <undefined>, <missing> and ""
    % are missing.
    if isempty(labels)
        labels = strings(0, 1);
        return
    end
    if ~isvector(labels) || ~(isnumeric(labels) || islogical(labels) || isstring(labels) || ...
            iscategorical(labels) || iscellstr(labels) || ischar(labels))
        error('patworks:diagnostics:InvalidLabels', ...
            'Labels must be a vector of class labels (numeric, logical, string, categorical or cellstr).');
    end
    if ischar(labels)
        labels = cellstr(labels(:));
    end
    gap = false(numel(labels), 1);
    if isnumeric(labels)
        gap = reshape(isnan(labels), [], 1);
    end
    labels = reshape(string(labels), [], 1);
    labels(gap | strlength(labels) == 0) = missing;
end

function training = trainingMask(selection, roles, n)
    if isempty(selection)
        if isempty(roles)
            training = true(n, 1);
        else
            training = roles == "calibration";
            if ~any(training)
                error('patworks:diagnostics:NoTrainingRows', ...
                    'No row has Role "calibration"; give TrainingRows=.');
            end
        end
        return
    end
    if islogical(selection)
        if numel(selection) ~= n
            error('patworks:diagnostics:InvalidTrainingRows', ...
                'A TrainingRows mask needs one value per row (%d).', n);
        end
        training = reshape(selection, [], 1);
    else
        if any(selection > n)
            error('patworks:diagnostics:InvalidTrainingRows', ...
                'TrainingRows must be row indices between 1 and %d.', n);
        end
        training = false(n, 1);
        training(selection) = true;
    end
    if ~any(training)
        error('patworks:diagnostics:NoTrainingRows', 'TrainingRows selects no row.');
    end
end

function counts = occurrences(ids)
    % Which scan with its SampleID each row is, counted in row order (as
    % patworks.Curation counts Occurrence).
    [~, ~, group] = unique(ids, 'stable');
    counts = zeros(numel(ids), 1);
    seen = zeros(max([group; 0]), 1);
    for k = 1:numel(group)
        seen(group(k)) = seen(group(k)) + 1;
        counts(k) = seen(group(k));
    end
end

function mustBeRowSelection(value)
    % Empty, a logical mask or positive integer row indices.
    if isempty(value)
        return
    end
    if ~isvector(value) || ~(islogical(value) || isnumeric(value))
        error('patworks:diagnostics:InvalidTrainingRows', ...
            'TrainingRows must be a logical mask or a vector of row indices.');
    end
    if isnumeric(value)
        if ~isreal(value) || any(~isfinite(value)) || any(value < 1) || any(value ~= fix(value))
            error('patworks:diagnostics:InvalidTrainingRows', ...
                'TrainingRows indices must be positive integers.');
        end
    end
end
