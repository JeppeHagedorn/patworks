classdef WhittakerFilter < patworks.Transformer
    %WhittakerFilter - Smooth spectra with a Whittaker penalized least squares smoother
    %   OBJ = patworks.preprocessing.WhittakerFilter(Lambda=L) replaces each
    %   spectrum by the smooth curve that balances closeness to the data
    %   against roughness (squared second differences), weighted by Lambda
    %   (Eilers 2003, Anal. Chem.). Use it for strong smoothing with one
    %   parameter and no window edge effects; SavGol preserves narrow peaks
    %   better at light smoothing.
    %
    %   Options:
    %       Lambda     - smoothness (default 1e4); larger = smoother
    %       Weights    - 1-by-p non-negative weight of each variable (default
    %                    all 1); 0 bridges a gap by interpolation
    %       Solver     - "banded" (Cholesky, default) or "sparse" (LU)
    %       NJobs      - workers over spectra, used with Solver="sparse":
    %                    "auto" (default; a thread pool only if Parallel
    %                    Computing Toolbox is installed), a count, or 1 = serial
    %
    %   Notes:
    %       Lambda acts on variable position, not axis units.
    %       SolverType (option and property) is a deprecated alias of Solver.
    %
    %   Example:
    %       d = patworks.datasets.load("beer");
    %       cal = d.role("calibration");
    %       fitted = fit(patworks.preprocessing.WhittakerFilter(Lambda=100), cal);
    %       patworks.plot.spectra(transform(fitted, cal));
    %
    %   See also SavGol, ModifiedSincFilter, AsLS

    properties (SetAccess = private)
        Lambda = 1e4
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
                options.Lambda (1,1) {mustBeNumeric, mustBeReal, mustBeFinite, mustBePositive} = 1e4
                options.Weights {mustBeNumeric, mustBeReal, mustBeFinite, mustBeNonnegative} = []
                options.Solver {mustBeTextScalar, mustBeMember(options.Solver, ["banded", "sparse"])} = "banded"
                options.SolverType {mustBeTextScalar, mustBeMember(options.SolverType, ["banded", "sparse"])}   % deprecated alias of Solver
                options.NJobs {patworks.internal.mustBeParallelJobs} = "auto"
            end
            options = patworks.internal.deprecatedOption(options, "SolverType", "Solver", "patworks.preprocessing.WhittakerFilter", "banded");
            if ~isempty(options.Weights) && ~isvector(options.Weights)
                error('patworks:preprocessing:InvalidWeights', 'Weights must be a vector.');
            end
            obj.Lambda = double(options.Lambda);
            obj.SuppliedWeights = double(options.Weights(:).');
            obj.Weights = obj.SuppliedWeights;
            obj.Solver = string(options.Solver);
            obj.NJobs = options.NJobs;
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
            penalty = patworks.preprocessing.internal.whittakerPenalty(nFeatures, obj.Solver);
            obj.Factors = patworks.preprocessing.internal.factorWhittaker( ...
                obj.Lambda * penalty, obj.Weights, obj.Solver);
        end

        function Y = transformCore(obj, X)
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
