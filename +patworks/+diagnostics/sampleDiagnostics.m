function [T, limits] = sampleDiagnostics(model, data, options)
    %sampleDiagnostics - Leverage, residuals, Q, T² and Cook's distance of every sample
    %   T = patworks.diagnostics.sampleDiagnostics(MODEL, D) returns a table
    %   with one row per row of D, in the order of D: who the sample is
    %   (Row, SampleID, Occurrence, Cohort), its reference, prediction and
    %   residual, leverage, studentized residual, Hotelling T², Q residual
    %   and Cook's distance, each also scaled by its limit. Use it to find
    %   the samples to look at before trusting a PLS model; these are the
    %   numbers behind patworks.plotting.OutlierTriagePlot and the outlier
    %   triage of patworks.diagnostics.summarizeWorkflow.
    %   [T, LIMITS] = sampleDiagnostics(...) also returns the limits.
    %
    %   Only the training rows (the calibration samples MODEL was fitted on,
    %   all of them, in their original order) set the limits, the centring
    %   and the residual variance. Every other row is projected into the
    %   fitted model as a new sample.
    %
    %   Inputs:
    %       MODEL - fitted patworks.regression.PLS, or a fitted Pipeline
    %               ending in one (deterministic, row-preserving
    %               preprocessing)
    %       D     - SpectralData with responses (Y), or a numeric matrix of
    %               raw spectra with Y=
    %
    %   Options:
    %       Y            - responses of a numeric D (NaN for a test sample
    %                      without a reference); not with SpectralData
    %       TrainingRows - the training rows: logical mask or row indices
    %                      (default: rows whose Samples.Role is
    %                      "calibration"; all rows when D has no Role column
    %                      or is a matrix)
    %       Response     - response column to diagnose (1)
    %       Confidence   - confidence of the T² and Q limits, in (0,1) (0.95)
    %       Method       - Cook's distance: "conditional" (default; fitted LVs
    %                      and preprocessing fixed, fast) or "refit" (refit
    %                      without each training sample; slow), as in
    %                      regressionInfluence
    %       NJobs        - parallel workers for Method="refit" ("auto")
    %       Metadata     - pipeline metadata (default: the axis of D)
    %
    %   Result T (table, one row per row of D; its row dimension is named
    %   "Sample" so that Row can be a variable):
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
    %       Leverage            - training: hat value of the scores with the
    %                             intercept; other rows: 1/N + T² times the
    %                             calibration leverage per unit T², at most 0.95
    %       StudentizedResidual - signed; training: e/sqrt(s²(1-h)); other
    %                             rows: e/sqrt(s²(1+h)), s² the training
    %                             residual variance with A+1 parameters
    %       T2, Q               - Hotelling T² (score variances with an N
    %                             divisor) and Q (squared X residual)
    %       CooksDistance       - training: Cook's distance of Method; other
    %                             rows: the same formula with the projected
    %                             leverage (a screening value, not a deletion
    %                             statistic)
    %       ReducedT2, ReducedQ, NormalizedCooksD - T2, Q and CooksDistance
    %                             divided by their limits (above 1 = above)
    %       AbsStudentizedY     - abs(StudentizedResidual)
    %       Archetype           - "inlier", "good-leverage" (T² above, Q and
    %                             Cook's not), "spectral-residual" (Q above)
    %                             or "influential-assay-suspect" (Cook's
    %                             above and |studentized| > 2)
    %
    %   Result LIMITS (struct): T2Critical (HotellingT2 CriticalValue),
    %   QCritical (QResiduals CriticalValue), CooksDCutoff (4/N, a screening
    %   line), StudentizedCutoff (2), Confidence, Response, Method,
    %   NumTraining and NumComponents.
    %
    %   Notes:
    %       Supported: continuous PLS regression (patworks.regression.PLS),
    %       alone or at the end of a Pipeline. Any other model raises
    %       patworks:diagnostics:UnsupportedModel: for PCR and MLR use
    %       regressionInfluence (leverage, Cook's distance); for PCA use
    %       patworks.outliers.HotellingT2 and QResiduals; PLSDA, robust,
    %       kernel, locally weighted and non-latent models (LSSVM, k-NN,
    %       ...) have no definition here, so use their residuals.
    %       Training rows that are not the model's calibration samples raise
    %       patworks:diagnostics:InfluenceCalibrationOnly; a training row
    %       without a finite reference raises
    %       patworks:diagnostics:MissingResponses.
    %       The values are identical to those of OutlierTriagePlot for the
    %       same calibration and test rows. Guide: docs/DIAGNOSTICS.md.
    %
    %   Example:
    %       d = patworks.datasets.load("beer");
    %       model = fit(patworks.regression.PLS(NumComponents=4), d.role("calibration"));
    %       [T, limits] = patworks.diagnostics.sampleDiagnostics(model, d);
    %       T = sortrows(T, "ReducedQ", "descend");
    %       disp(T(1:5, ["Row" "SampleID" "Cohort" "Leverage" "ReducedT2" "ReducedQ" "NormalizedCooksD"]))
    %       fprintf("Q limit %.3g, T2 limit %.3g\n", limits.QCritical, limits.T2Critical);
    %
    %   See also patworks.diagnostics.regressionInfluence,
    %   patworks.plotting.OutlierTriagePlot, patworks.outliers.HotellingT2,
    %   patworks.outliers.QResiduals, patworks.Curation
    arguments
        model
        data
        options.Y {mustBeNumeric, mustBeReal} = []
        options.TrainingRows {mustBeRowSelection} = []
        options.Response (1,1) {mustBeNumeric, mustBeReal, mustBeFinite, mustBeInteger, mustBePositive} = 1
        options.Confidence (1,1) {mustBeNumeric, mustBeReal, mustBeFinite, ...
            mustBeGreaterThan(options.Confidence, 0), mustBeLessThan(options.Confidence, 1)} = 0.95
        options.Method {mustBeTextScalar, mustBeMember(options.Method, ["conditional", "refit"])} = "conditional"
        options.NJobs {patworks.internal.mustBeParallelJobs} = "auto"
        options.Metadata (1,1) {mustBeA(options.Metadata, 'struct')} = struct()
    end
    requirePLS(model);
    [X, Y, sampleIDs, roles, metadata] = unpack(data, options);
    n = size(X, 1);
    training = trainingMask(options.TrainingRows, roles, n);
    if options.Response > size(Y, 2)
        error('patworks:diagnostics:InvalidTarget', ...
            'Response (%d) exceeds the %d response column(s).', options.Response, size(Y, 2));
    end
    calRows = find(training);
    testRows = find(~training);
    if any(~isfinite(Y(calRows, :)), 'all')
        error('patworks:diagnostics:MissingResponses', ...
            'Every training row needs a finite reference value (rows %s).', ...
            strjoin(string(calRows(any(~isfinite(Y(calRows, :)), 2)).'), ", "));
    end
    XTest = [];
    YTest = [];
    if ~isempty(testRows)
        XTest = X(testRows, :);
        YTest = Y(testRows, :);
        YTest(~isfinite(YTest)) = NaN;
    end
    triage = patworks.diagnostics.internal.outlierTriage(model, X(calRows, :), Y(calRows, :), ...
        XTest=XTest, YTest=YTest, Confidence=options.Confidence, Response=options.Response, ...
        Metadata=metadata, Method=options.Method, NJobs=options.NJobs);

    % The triage lists calibration rows first, then test rows; put them
    % back in the order of D.
    order = [calRows; testRows];
    [~, back] = sort(order);
    stats = triage.Statistics(back, :);
    scaled = triage.TriageTable(back, :);

    if isempty(roles)
        cohort = repmat("test", n, 1);
        cohort(training) = "calibration";
    else
        cohort = roles;
    end
    T = table(sampleIDs, occurrences(sampleIDs), cohort, training, ...
        'VariableNames', {'SampleID', 'Occurrence', 'Cohort', 'Training'});
    T = [T, stats, scaled(:, {'ReducedT2', 'ReducedQ', 'NormalizedCooksD', 'AbsStudentizedY', 'Archetype'})];
    % "Row" is the default name of a table's row dimension; rename the
    % dimension so the row number can be a variable named Row.
    T.Properties.DimensionNames{1} = 'Sample';
    T = addvars(T, (1:n).', 'Before', 1, 'NewVariableNames', 'Row');

    limits = triage.Limits;
    limits.StudentizedCutoff = 2;
    limits.Response = double(options.Response);
    limits.Method = string(options.Method);
    limits.NumTraining = numel(calRows);
    limits.NumComponents = finalEstimator(model).NumComponents;
end

function requirePLS(model)
    if ~isscalar(model) || ~isobject(model)
        error('patworks:diagnostics:UnsupportedModel', ...
            'sampleDiagnostics needs a fitted patworks.regression.PLS or a Pipeline ending in one.');
    end
    estimator = finalEstimator(model);
    if ~strcmp(class(estimator), 'patworks.regression.PLS')
        error('patworks:diagnostics:UnsupportedModel', ...
            ['sampleDiagnostics supports continuous PLS regression (patworks.regression.PLS, ' ...
            'alone or at the end of a Pipeline), not %s. For PCR and MLR use ' ...
            'patworks.diagnostics.regressionInfluence; for PCA use patworks.outliers.HotellingT2 ' ...
            'and QResiduals; other models have residuals only.'], class(estimator));
    end
    if ~isprop(model, 'IsFitted') || ~model.IsFitted || ~estimator.IsFitted
        error('patworks:estimator:NotFitted', 'Supply a fitted PLS model or Pipeline.');
    end
end

function estimator = finalEstimator(model)
    estimator = model;
    while isa(estimator, 'patworks.Pipeline') && ~isempty(estimator.Steps)
        estimator = estimator.Steps{end};
    end
end

function [X, Y, sampleIDs, roles, metadata] = unpack(data, options)
    roles = strings(0, 1);
    metadata = options.Metadata;
    if isa(data, 'patworks.SpectralData')
        if ~isempty(options.Y)
            error('patworks:diagnostics:ResponsesGiven', ...
                'SpectralData carries its responses; Y= is for a numeric matrix only.');
        end
        X = data.X;
        Y = data.Y;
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
        Y = double(options.Y);
        if isvector(Y) && numel(Y) == size(X, 1)
            Y = Y(:);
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
        error('patworks:diagnostics:MissingResponses', ...
            'Reference values are required: SpectralData with Y, or Y= for a matrix.');
    end
    if size(Y, 1) ~= size(X, 1)
        error('patworks:diagnostics:SampleMismatch', ...
            'Y must have one row per sample (%d), not %d.', size(X, 1), size(Y, 1));
    end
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
