classdef NPLS
    %NPLS - Predict responses from three-way data with multilinear PLS (N-PLS)
    %   OBJ = patworks.multiway.NPLS(NumComponents=A,SampleMode=M) creates an
    %   unfitted model; FITTED = fit(OBJ,X,Y) finds A latent variables, each
    %   with one weight vector per non-sample mode (for EEM data an emission
    %   and an excitation profile), that best explain the responses Y (Bro
    %   1996); predict(FITTED,XNEW) returns predicted responses. Use it to
    %   calibrate concentrations from fluorescence landscapes or batch
    %   trajectories; use PLS on the unfolded rows when the three-way
    %   structure does not hold, and PARAFAC to explore without a response.
    %
    %   Options:
    %       NumComponents - number of LVs (2)
    %       SampleMode    - which dimension of X holds the samples (1)
    %       Center        - centre X and Y on the calibration means (true)
    %       FeatureShape  - [J K]: accept an n-by-(J*K) matrix (or
    %                       SpectralData) whose rows are column-major unfolded
    %                       J-by-K samples, for pipelines and crossValidate ([])
    %       MaxIterations - iterations per weight vector (200)
    %       Tolerance     - convergence tolerance of the weights (1e-8)
    %       Seed          - random start, used for four or more modes (2300)
    %       MaxBytes      - memory limit of the dense workspace (512 MB)
    %
    %   Properties (after fit):
    %       Weights            - cell, one J-by-A weight matrix per non-sample mode
    %       XScores            - n-by-A calibration scores
    %       ScoreCoefficients  - A-by-q regression of Y on the scores
    %       FeatureWeights     - (J*K)-by-A map from centred rows to scores
    %       Core               - Tucker core used to rebuild X
    %       YResidualSumSquares, XResidualSumSquares - per number of LVs
    %       Mean, YMean, Factors, Converged, TerminationReason, NumComponentsFitted
    %
    %   Methods: predict, transform (scores), fitTransform, inverseTransform,
    %   reconstruct, diagnostics(X,Y) (predictions, QResiduals, metrics),
    %   score(X,Y,SampleWeights=W) (R²). fit, predict and transform take
    %   Metadata=M.
    %
    %   Notes:
    %       Centred but not scaled. Centring X and Y across the sample mode
    %       is the standard preprocessing for N-PLS regression, as mean
    %       centring is for PLS (Bro 1996; Bro and Smilde 2003); PARAFAC
    %       defaults to Center=false because it resolves spectra, not because
    %       centring is wrong for regression. SampleMode defaults to 1 (samples
    %       first, as in dorrit); pass SampleMode=3 for the default up to 0.18.
    %       Guide: docs/MODELS.md (multiway).
    %       NumTargets (property) is a deprecated alias of NumResponses.
    %
    %   Example:
    %       s = patworks.datasets.loadStudy("dorrit");    % samples in mode 1
    %       model = patworks.multiway.NPLS(NumComponents=3);
    %       model = fit(model, s.Tensor(1:17, :, :), s.Responses(1:17, 1));
    %       predicted = predict(model, s.Tensor(18:23, :, :));
    %       disp([s.Responses(18:23, 1), predicted])
    %
    %   References:
    %       Bro, R. (1996) J. Chemometrics 10, 47-61.
    %       de Jong, S. (1998) J. Chemometrics 12, 77-81.
    %       Bro, R., Smilde, A.K. and de Jong, S. (2001) Chemometr. Intell.
    %       Lab. Syst. 58, 3-13.
    %
    %   See also patworks.multiway.PARAFAC, patworks.multiway.Tucker,
    %   patworks.regression.PLS, patworks.modelSelection.crossValidate

    properties (SetAccess = private)
        NumComponents = 2
        SampleMode = 1
        Center = true
        Seed = 2300
        FeatureShape = []
        MaxIterations = 200
        Tolerance = 1e-8
        MaxBytes = 512 * 1024^2
        IsFitted = false
        ModeSizes = []
        FeatureModeSizes = []
        NumFeaturesIn = 0
        NumFeaturesOut = 0
        NumSamples = 0
        NumResponses = 0
        NumComponentsFitted = 0
        Mean = []
        YMean = []
        Factors = {}
        Weights = {}
        FeatureWeights = []
        Core = []
        XScores = []
        YLoadings = []
        ScoreCoefficients = []
        ComponentIterations = []
        ComponentConverged = []
        RankOneConverged = []
        NumIterations = 0
        Converged = false
        TerminationReason = "not-fitted"
        YResidualSumSquares = []
        XResidualSumSquares = []
        TrainingMetadata = struct()
        Execution = struct()
    end

    methods
        function obj = NPLS(options)
            arguments
                options.NumComponents (1,1) {mustBeNumeric, mustBeReal, mustBeFinite, mustBeInteger, mustBePositive} = 2
                options.SampleMode (1,1) {mustBeNumeric, mustBeReal, mustBeFinite, mustBeInteger, mustBePositive} = 1
                options.Center (1,1) {mustBeA(options.Center, 'logical')} = true
                options.Seed (1,1) {mustBeNumeric, mustBeReal, mustBeFinite, mustBeInteger, mustBeNonnegative, mustBeLessThanOrEqual(options.Seed, 4294967295)} = 2300
                options.FeatureShape {mustBeNumeric, mustBeReal, mustBeFinite, mustBeInteger, mustBePositive} = []
                options.MaxIterations (1,1) {mustBeNumeric, mustBeReal, mustBeFinite, mustBeInteger, mustBePositive} = 200
                options.Tolerance (1,1) {mustBeNumeric, mustBeReal, mustBeFinite, mustBePositive, mustBeLessThan(options.Tolerance, 1)} = 1e-8
                options.MaxBytes (1,1) {mustBeNumeric, mustBeReal, mustBeFinite, mustBePositive} = 512 * 1024^2
            end
            if ~isempty(options.FeatureShape) && ...
                    (~isvector(options.FeatureShape) || numel(options.FeatureShape) < 2 || ...
                     options.SampleMode > numel(options.FeatureShape) + 1)
                error('patworks:multiway:TensorShape', ...
                    'FeatureShape needs two or more mode lengths and a compatible SampleMode.');
            end
            obj.NumComponents = double(options.NumComponents);
            obj.SampleMode = double(options.SampleMode);
            obj.Center = options.Center;
            obj.Seed = double(options.Seed);
            obj.FeatureShape = double(reshape(options.FeatureShape, 1, []));
            obj.MaxIterations = double(options.MaxIterations);
            obj.Tolerance = double(options.Tolerance);
            obj.MaxBytes = double(options.MaxBytes);
        end

        function obj = fit(obj, X, Y, options)
            %FIT - Learn multilinear weights, scores, regression and core
            %   MODEL = FIT(OBJ, X, Y) centres X and Y when Center=true,
            %   extracts multilinear PLS components with
            %   patworks.multiway.internal.fitMultilinearPLS (Bro, 1996),
            %   regresses centred Y on all scores jointly and fits the
            %   least-squares Tucker core of Bro, Smilde and de Jong (2001)
            %   with patworks.multiway.internal.fitMultilinearCore.
            arguments
                obj (1,1) patworks.multiway.NPLS
                X
                Y = []
                options.Metadata (1,1) {mustBeA(options.Metadata, 'struct')} = struct()
            end
            [X, Y, options.Metadata] = patworks.internal.unwrapData(X, Y, options.Metadata);
            [sizes, shape, n, p, matrixInput] = inputShape(obj, X);
            Y = responseRows(Y, n);
            q = size(Y, 2);
            count = numel(sizes);
            memoryGuard(obj, n, p, q, count, shape, obj.NumComponents);
            if matrixInput
                rows = double(X);
            else
                rows = patworks.multiway.internal.TensorOps.unfold(double(X), obj.SampleMode, count);
            end
            [rows, average] = centeredRows(rows, obj.Center);
            yAverage = zeros(1, q);
            if obj.Center
                yAverage = mean(Y, 1);
            end
            Yc = Y - yAverage;

            % Responses that are constant after centring (up to rounding of
            % the mean) leave nothing to regress: fit the intercept only
            noVariation = ~(norm(Yc, 'fro') > 2 * n * eps * norm(Y, 'fro'));
            requested = obj.NumComponents;
            if noVariation
                requested = 0;
            end
            model = patworks.multiway.internal.fitMultilinearPLS(rows, Yc, shape, ...
                requested, obj.MaxIterations, obj.Tolerance, obj.Seed);
            components = size(model.XScores, 2);
            [core, xResidualSS] = patworks.multiway.internal.fitMultilinearCore( ...
                rows, model.XScores, model.Weights, sizes, obj.SampleMode);

            factors = cell(1, count);
            factors(setdiff(1:count, obj.SampleMode, 'stable')) = model.Weights;
            factors{obj.SampleMode} = model.XScores;
            converged = all(model.ComponentConverged & model.RankOneConverged);
            reason = model.TerminationReason;
            if noVariation
                reason = "no-response-variation";
            elseif ~converged
                reason = "iteration-limit";
            end

            obj.IsFitted = true;
            obj.ModeSizes = sizes;
            obj.FeatureModeSizes = shape;
            obj.NumFeaturesIn = p;
            obj.NumFeaturesOut = components;
            obj.NumSamples = n;
            obj.NumResponses = q;
            obj.NumComponentsFitted = components;
            obj.Mean = average;
            obj.YMean = yAverage;
            obj.Factors = factors;
            obj.Weights = model.Weights;
            obj.FeatureWeights = model.FeatureWeights;
            obj.Core = core;
            obj.XScores = model.XScores;
            obj.YLoadings = model.YLoadings;
            obj.ScoreCoefficients = model.ScoreCoefficients;
            obj.ComponentIterations = model.ComponentIterations;
            obj.ComponentConverged = model.ComponentConverged;
            obj.RankOneConverged = model.RankOneConverged;
            obj.NumIterations = sum(model.ComponentIterations);
            obj.Converged = converged;
            obj.TerminationReason = reason;
            obj.YResidualSumSquares = model.YResidualSumSquares;
            obj.XResidualSumSquares = xResidualSS;
            obj.TrainingMetadata = options.Metadata;
            obj.Execution = struct('Method', "serial", 'Backend', "native-multilinear-pls", ...
                'Concurrency', 1, 'Reason', "ordered supervised component extraction", ...
                'RandomStream', "mt19937ar", ...
                'Source', "Bro (1996); de Jong (1998); Bro, Smilde & de Jong (2001)");
        end

        function prediction = predict(obj, X, options)
            %PREDICT - Apply fitted multilinear factors and restore Y means
            arguments
                obj (1,1) patworks.multiway.NPLS
                X
                options.Metadata (1,1) {mustBeA(options.Metadata, 'struct')} = struct() %#ok<INUSA>
            end
            X = patworks.internal.unwrapData(X);
            scores = obj.transform(X);
            prediction = scores * obj.ScoreCoefficients + obj.YMean;
            if any(~isfinite(prediction), 'all')
                error('patworks:multiway:TensorNumerics', ...
                    'Rescale query values to obtain finite predictions.');
            end
        end

        function scores = transform(obj, X, options)
            %TRANSFORM - Compute scores against fitted tensor mode weights
            arguments
                obj (1,1) patworks.multiway.NPLS
                X
                options.Metadata (1,1) {mustBeA(options.Metadata, 'struct')} = struct() %#ok<INUSA>
            end
            X = patworks.internal.unwrapData(X);
            matrix = predictionMatrix(obj, X);
            scores = (matrix - obj.Mean) * obj.FeatureWeights;
            if any(~isfinite(scores), 'all')
                error('patworks:multiway:TensorNumerics', ...
                    'Rescale query values to obtain finite scores.');
            end
        end

        function [scores, obj] = fitTransform(obj, X, Y, options)
            %fitTransform - Fit a value model and return calibration scores
            arguments
                obj (1,1) patworks.multiway.NPLS
                X
                Y = []
                options.Metadata (1,1) {mustBeA(options.Metadata, 'struct')} = struct()
            end
            obj = obj.fit(X, Y, Metadata=options.Metadata);
            scores = obj.XScores;
        end

        function X = reconstruct(obj, input)
            %RECONSTRUCT - Evaluate the fitted Tucker interaction model
            arguments
                obj (1,1) patworks.multiway.NPLS
                input = []
            end
            patworks.multiway.internal.TensorOps.requireFitted(obj.IsFitted, 'native N-PLS');
            if isempty(input)
                scores = obj.XScores;
            else
                scores = obj.transform(input);
            end
            X = obj.inverseTransform(scores);
        end

        function X = inverseTransform(obj, scores)
            %inverseTransform - Rebuild tensors from their N-PLS scores
            arguments
                obj (1,1) patworks.multiway.NPLS
                scores
            end
            patworks.multiway.internal.TensorOps.requireFitted(obj.IsFitted, 'native N-PLS');
            if ~isnumeric(scores) || ~isreal(scores) || ~ismatrix(scores) || ...
                    size(scores, 2) ~= obj.NumComponentsFitted || size(scores, 1) == 0 || ...
                    any(~isfinite(scores), 'all')
                error('patworks:multiway:ScoreShape', ...
                    'Scores need one column per fitted component.');
            end
            n = size(scores, 1);
            count = numel(obj.ModeSizes);
            memoryGuard(obj, n, obj.NumFeaturesIn, obj.NumResponses, ...
                count, obj.FeatureModeSizes, obj.NumComponentsFitted);
            if obj.NumComponentsFitted == 0
                matrix = repmat(obj.Mean, n, 1);
            else
                factors = obj.Factors;
                factors{obj.SampleMode} = double(scores);
                tensor = obj.Core;
                ranks = repmat(obj.NumComponentsFitted, 1, count);
                % Expand samples last to bound intermediate tensor allocations
                for mode = [setdiff(1:count, obj.SampleMode, 'stable'), obj.SampleMode]
                    [tensor, ranks] = patworks.multiway.internal.TensorOps.modeProduct( ...
                        tensor, factors{mode}, mode, ranks);
                end
                matrix = patworks.multiway.internal.TensorOps.unfold( ...
                    tensor, obj.SampleMode, count) + obj.Mean;
            end
            X = patworks.multiway.internal.TensorOps.fold(matrix, obj.ModeSizes, obj.SampleMode);
        end

        function data = diagnostics(obj, X, Y)
            %DIAGNOSTICS - Return model predictions and tensor residuals
            arguments
                obj (1,1) patworks.multiway.NPLS
                X
                Y = []
            end
            [X, Y] = patworks.internal.unwrapData(X, Y, struct(), obj.NumResponses);
            matrix = predictionMatrix(obj, X);
            scores = (matrix - obj.Mean) * obj.FeatureWeights;
            rebuilt = obj.inverseTransform(scores);
            rows = patworks.multiway.internal.TensorOps.unfold( ...
                rebuilt, obj.SampleMode, numel(obj.ModeSizes));
            prediction = scores * obj.ScoreCoefficients + obj.YMean;
            data = struct( ...
                'Scores', scores, 'Predictions', prediction, 'Reconstruction', rebuilt, ...
                'QResiduals', sum((matrix - rows).^2, 2), 'Residuals', [], 'Metrics', []);
            if ~isempty(Y)
                Y = patworks.regression.internal.responseMatrix(Y, size(matrix, 1), obj.NumResponses);
                data.Residuals = Y - prediction;
                data.Metrics = patworks.regression.internal.predictionMetrics(Y, prediction);
            end
        end

        function value = score(obj, X, Y, options)
            %SCORE - Calculate averaged predictive response R-squared
            arguments
                obj (1,1) patworks.multiway.NPLS
                X
                Y = []
                options.SampleWeights = []
            end
            [X, Y] = patworks.internal.unwrapData(X, Y, struct(), obj.NumResponses);
            if isempty(Y)
                error('patworks:estimator:MissingResponses', ['Supply responses Y (or a SpectralData ' ...
                    'whose responses are finite and match the model''s response count).']);
            end
            value = patworks.metrics.r2(Y, obj.predict(X), ...
                SampleWeights=options.SampleWeights, VectorAsSamples=false);
        end
    end

    properties (Dependent, Hidden, SetAccess = private)
        NumTargets % deprecated: use NumResponses
    end

    methods
        function value = get.NumTargets(obj)
            value = obj.NumResponses;
        end

        function obj = set.NumTargets(obj, value)
            % Lets objects saved before the rename load their value.
            obj.NumResponses = value;
        end
    end
end

function [sizes, shape, n, p, matrixInput] = inputShape(obj, X)
    patworks.multiway.internal.TensorOps.validateArray(X);
    matrixInput = ismatrix(X) && ~isempty(obj.FeatureShape);
    if matrixInput
        shape = obj.FeatureShape;
        count = numel(shape) + 1;
        sizes = ones(1, count);
        others = setdiff(1:count, obj.SampleMode, 'stable');
        sizes(others) = shape;
        sizes(obj.SampleMode) = size(X, 1);
        if size(X, 2) ~= prod(shape)
            error('patworks:multiway:ShapeMismatch', ...
                'Matrix columns must equal prod(FeatureShape).');
        end
    else
        if ismatrix(X) || obj.SampleMode > ndims(X)
            error('patworks:multiway:TensorShape', ...
                'Fit a tensor or specify FeatureShape for sample rows.');
        end
        sizes = size(X);
        others = setdiff(1:numel(sizes), obj.SampleMode, 'stable');
        shape = sizes(others);
        if ~isempty(obj.FeatureShape) && ~isequal(shape, obj.FeatureShape)
            error('patworks:multiway:ShapeMismatch', ...
                'Tensor feature modes must equal FeatureShape.');
        end
    end
    n = sizes(obj.SampleMode);
    p = prod(shape);
end

function matrix = predictionMatrix(obj, X)
    patworks.multiway.internal.TensorOps.requireFitted(obj.IsFitted, 'native N-PLS');
    patworks.multiway.internal.TensorOps.validateArray(X);
    useMatrixShape = ismatrix(X) && ~isempty(obj.FeatureShape) && size(X, 2) == obj.NumFeaturesIn;
    if useMatrixShape
        n = size(X, 1);
    else
        n = size(X, obj.SampleMode);
    end
    memoryGuard(obj, n, obj.NumFeaturesIn, obj.NumResponses, ...
        numel(obj.ModeSizes), obj.FeatureModeSizes, obj.NumComponentsFitted);
    if useMatrixShape
        matrix = double(X);
    else
        [~, matrix] = patworks.multiway.internal.TensorOps.newData( ...
            X, obj.ModeSizes, obj.SampleMode);
    end
end

function bytes = memoryGuard(obj, n, p, q, count, shape, components)
    coreElements = double(components)^double(count);
    elements = 6 * double(n) * p + 4 * double(p) * components + 4 * double(n) * components + ...
        4 * double(n) * q + double(p) * q + 4 * sum(double(shape)) * components + ...
        4 * p + 4 * coreElements;
    bytes = 8 * elements;
    if ~isfinite(bytes) || bytes > obj.MaxBytes
        error('patworks:multiway:MemoryLimit', ...
            'Estimated dense N-PLS workspace exceeds MaxBytes. Reduce dimensions/components or raise the explicit limit.');
    end
end

function Y = responseRows(Y, n)
    if ~isnumeric(Y) || ~isreal(Y) || issparse(Y) || isempty(Y) || ~ismatrix(Y) || ...
            any(~isfinite(Y), 'all')
        error('patworks:multiway:Responses', ...
            'Responses must be a nonempty finite real dense numeric matrix.');
    end
    if isvector(Y) && numel(Y) == n
        Y = Y(:);
    end
    if size(Y, 1) ~= n
        error('patworks:multiway:Responses', ...
            'Responses need one row per tensor sample.');
    end
    Y = double(Y);
end

function [rows, average] = centeredRows(rows, center)
    average = zeros(1, size(rows, 2));
    if center
        if size(rows, 1) < 2
            error('patworks:multiway:TensorShape', 'Centered fitting needs two training samples.');
        end
        average = mean(rows, 1);
        rows = rows - average;
    end
    energy = sum(rows.^2, 'all');
    if ~isfinite(energy)
        error('patworks:multiway:TensorNumerics', 'Rescale the tensor to avoid overflow.');
    elseif energy == 0
        error('patworks:multiway:DegenerateTensor', 'The fitting tensor has no remaining variation.');
    end
end
