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
    %       SolverType - "banded" (Cholesky, default) or "sparse" (LU)
    %       NJobs      - workers over spectra, used with SolverType="sparse":
    %                    "auto" (default; a thread pool only if Parallel
    %                    Computing Toolbox is installed), a count, or 1 = serial
    %
    %   Notes:
    %       Lambda acts on variable position, not axis units.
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
        SolverType = "banded"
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
                options.SolverType {mustBeTextScalar, mustBeMember(options.SolverType, ["banded", "sparse"])} = "banded"
                options.NJobs {patworks.internal.mustBeParallelJobs} = "auto"
            end
            if ~isempty(options.Weights) && ~isvector(options.Weights)
                error('patworks:InvalidWeights', 'Weights must be a vector.');
            end
            obj.Lambda = double(options.Lambda);
            obj.SuppliedWeights = double(options.Weights(:).');
            obj.Weights = obj.SuppliedWeights;
            obj.SolverType = string(options.SolverType);
            obj.NJobs = options.NJobs;
        end
    end

    methods (Access = protected)
        function obj = fitCore(obj, X)
            nFeatures = size(X, 2);
            if isempty(obj.SuppliedWeights)
                obj.Weights = ones(1, nFeatures);
            elseif numel(obj.SuppliedWeights) ~= nFeatures
                error('patworks:InvalidWeights', ...
                    'Weights must contain one value per feature.');
            else
                obj.Weights = obj.SuppliedWeights;
            end
            penalty = patworks.preprocessing.internal.whittakerPenalty(nFeatures, obj.SolverType);
            obj.Factors = patworks.preprocessing.internal.factorWhittaker( ...
                obj.Lambda * penalty, obj.Weights, obj.SolverType);
        end

        function Y = transformCore(obj, X)
            useParallel = obj.SolverType == "sparse" && ...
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
end
