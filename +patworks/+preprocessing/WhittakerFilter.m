classdef WhittakerFilter < patworks.Transformer
    %WhittakerFilter - Smooth spectra with a Whittaker penalized least squares smoother
    %   OBJ = patworks.preprocessing.WhittakerFilter(Lambda=L) replaces each
    %   spectrum by the smooth curve that balances closeness to the data
    %   against roughness (squared second differences), weighted by Lambda
    %   (Eilers 2003, Anal. Chem.). Use it for strong smoothing with one
    %   parameter and no window edge effects; SavGol preserves narrow peaks
    %   better at light smoothing. Lambda="gcv" or "cv" chooses the smoothness
    %   from the data.
    %
    %   Options:
    %       Lambda      - smoothness (default 1e4); larger = smoother. Or
    %                     "gcv" (generalized cross-validation) or "cv"
    %                     (leave-one-out cross-validation from the hat-matrix
    %                     diagonal) to choose it from LambdaGrid
    %       LambdaGrid  - candidate lambdas for "gcv"/"cv" (default
    %                     10.^(-2:0.25:8)); a log10-spaced grid works best
    %       LambdaScope - for "gcv"/"cv": "spectrum" (default) picks a lambda
    %                     for every spectrum at transform; "calibration" picks
    %                     one lambda at fit from all calibration spectra and
    %                     uses it for every later spectrum
    %       Weights     - 1-by-p non-negative weight of each variable (default
    %                     all 1); 0 bridges a gap by interpolation
    %       Solver      - "banded" (Cholesky, default) or "sparse" (LU)
    %       NJobs       - workers over spectra, used with Solver="sparse" and a
    %                     numeric Lambda: "auto" (default; a thread pool only if
    %                     Parallel Computing Toolbox is installed), a count, or
    %                     1 = serial
    %
    %   Properties:
    %       FittedLambda - lambda in use: Lambda, the calibration choice
    %                      (LambdaScope="calibration"), or NaN when it is
    %                      chosen per spectrum
    %   [L, C] = selectLambda(FITTED,X) returns the lambda the criterion picks
    %   for each row of X and the criterion at every LambdaGrid value.
    %
    %   Notes:
    %       Lambda acts on variable position, not axis units.
    %       A numeric Lambda gives exactly the results of earlier versions.
    %       "gcv" and "cv" need the hat-matrix diagonal, computed from the
    %       banded Cholesky factor without forming a p-by-p inverse; they
    %       always use the banded solver. Noisier spectra get larger lambdas.
    %       GCV tends to undersmooth spectra whose noise is correlated.
    %       Eilers PHC (2003), Anal. Chem. 75:3631-3636 (smoother, GCV, CV).
    %       SolverType (option and property) is a deprecated alias of Solver.
    %
    %   Example:
    %       d = patworks.datasets.load("beer");
    %       cal = d.role("calibration");
    %       fitted = fit(patworks.preprocessing.WhittakerFilter(Lambda=100), cal);
    %       patworks.plot.spectra(transform(fitted, cal));
    %       auto = fit(patworks.preprocessing.WhittakerFilter(Lambda="gcv"), cal);
    %       disp(selectLambda(auto, cal.X(1:3, :)).')
    %
    %   See also SavGol, PSplineSmoother, ModifiedSincFilter, AsLS

    properties (SetAccess = private)
        Lambda = 1e4
        LambdaGrid = 10.^(-2:0.25:8)
        LambdaScope = "spectrum"
        FittedLambda = []
        Weights = []
        Solver = "banded"
        NJobs = "auto"
    end

    properties (Access = private)
        SuppliedWeights = []
        Factors = struct()
    end

    methods
        function obj = WhittakerFilter(options)
            arguments
                options.Lambda {patworks.preprocessing.internal.mustBeSmoothingLambda} = 1e4
                options.LambdaGrid {mustBeNumeric, mustBeReal, mustBeFinite, mustBePositive, mustBeVector} = 10.^(-2:0.25:8)
                options.LambdaScope {mustBeTextScalar, mustBeMember(options.LambdaScope, ["spectrum", "calibration"])} = "spectrum"
                options.Weights {mustBeNumeric, mustBeReal, mustBeFinite, mustBeNonnegative} = []
                options.Solver {mustBeTextScalar, mustBeMember(options.Solver, ["banded", "sparse"])} = "banded"
                options.SolverType {mustBeTextScalar, mustBeMember(options.SolverType, ["banded", "sparse"])}   % deprecated alias of Solver
                options.NJobs {patworks.internal.mustBeParallelJobs} = "auto"
            end
            options = patworks.internal.deprecatedOption(options, "SolverType", "Solver", "patworks.preprocessing.WhittakerFilter", "banded");
            if ~isempty(options.Weights) && ~isvector(options.Weights)
                error('patworks:preprocessing:InvalidWeights', 'Weights must be a vector.');
            end
            if isnumeric(options.Lambda)
                if options.Lambda <= 0
                    error('patworks:preprocessing:InvalidLambda', ...
                        'Lambda must be positive, "gcv" or "cv".');
                end
                obj.Lambda = double(options.Lambda);
            else
                obj.Lambda = lower(string(options.Lambda));
            end
            obj.LambdaGrid = sort(double(options.LambdaGrid(:).'));
            obj.LambdaScope = string(options.LambdaScope);
            obj.SuppliedWeights = double(options.Weights(:).');
            obj.Weights = obj.SuppliedWeights;
            obj.Solver = string(options.Solver);
            obj.NJobs = options.NJobs;
        end

        function [lambdas, criteria] = selectLambda(obj, X)
            %selectLambda - Lambda the GCV or CV criterion picks for each spectrum
            %   [L, C] = selectLambda(FITTED, X) returns one lambda per row of X
            %   (n-by-1) and the criterion at every LambdaGrid value (n-by-g).
            %   With a numeric Lambda, L repeats it and C is empty.
            X = obj.validateTransformInput(X);
            if isnumeric(obj.Lambda)
                lambdas = repmat(obj.Lambda, size(X, 1), 1);
                criteria = [];
                return
            end
            [~, index, criteria] = patworks.preprocessing.internal.searchSmoothingLambda( ...
                X, obj.LambdaGrid, obj.Lambda, false, obj.smootherAt(size(X, 2)), obj.Weights);
            lambdas = reshape(obj.LambdaGrid(index), [], 1);
        end
    end

    methods (Access = protected)
        function obj = fitCore(obj, X)
            nFeatures = size(X, 2);
            if isempty(obj.SuppliedWeights)
                obj.Weights = ones(1, nFeatures);
            elseif numel(obj.SuppliedWeights) ~= nFeatures
                error('patworks:preprocessing:InvalidWeights', ...
                    'Weights must contain one value per feature.');
            else
                obj.Weights = obj.SuppliedWeights;
            end
            if isnumeric(obj.Lambda)
                obj.FittedLambda = obj.Lambda;
            elseif obj.LambdaScope == "calibration"
                [~, index] = patworks.preprocessing.internal.searchSmoothingLambda( ...
                    X, obj.LambdaGrid, obj.Lambda, true, obj.smootherAt(nFeatures), obj.Weights);
                obj.FittedLambda = obj.LambdaGrid(index);
            else
                obj.FittedLambda = NaN;
                obj.Factors = struct();
                return
            end
            penalty = patworks.preprocessing.internal.whittakerPenalty(nFeatures, obj.Solver);
            obj.Factors = patworks.preprocessing.internal.factorWhittaker( ...
                obj.FittedLambda * penalty, obj.Weights, obj.Solver);
        end

        function Y = transformCore(obj, X)
            if isnan(obj.FittedLambda)
                Y = patworks.preprocessing.internal.searchSmoothingLambda( ...
                    X, obj.LambdaGrid, obj.Lambda, false, obj.smootherAt(size(X, 2)), obj.Weights);
                return
            end
            useParallel = obj.Solver == "sparse" && ...
                ~isempty(obj.NJobs) && ~(isnumeric(obj.NJobs) && obj.NJobs == 1);
            if useParallel
                Y = patworks.internal.parallelRows(size(X, 1), obj.NJobs, ...
                    @(first, last) obj.solveRows(X(first:last, :)));
            else
                Y = obj.solveRows(X);
            end
        end

        function Y = solveRows(obj, X)
            Y = patworks.preprocessing.internal.applyWhittakerFactors(obj.Factors, X);
        end

        function handle = smootherAt(obj, nFeatures)
            % Smoother and hat-matrix diagonal at a given lambda (banded Cholesky).
            penalty = patworks.preprocessing.internal.whittakerPenalty(nFeatures, "banded");
            weights = obj.Weights;
            handle = @(lambda, X) whittakerAt(lambda, X, penalty, weights);
        end
    end

    properties (Dependent, Hidden, SetAccess = private)
        SolverType % deprecated: use Solver
    end

    methods
        function value = get.SolverType(obj)
            value = obj.Solver;
        end

        function obj = set.SolverType(obj, value)
            % Lets objects saved before the rename load their value.
            obj.Solver = value;
        end
    end
end

function [Z, leverage] = whittakerAt(lambda, X, penalty, weights)
    factors = patworks.preprocessing.internal.factorWhittaker(lambda * penalty, weights, "banded");
    Z = patworks.preprocessing.internal.applyWhittakerFactors(factors, X);
    band = patworks.preprocessing.internal.bandedSelectedInverse(factors.Lower, 2);
    leverage = band(:, 1).' .* weights;
end
