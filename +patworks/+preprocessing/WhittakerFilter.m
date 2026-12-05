classdef WhittakerFilter < patworks.Transformer
    %WhittakerFilter - Smooth spectra with a second difference penalty
    %   OBJ = WhittakerFilter(Lambda=L, Weights=W, SolverType=S, NJobs=J)
    %   smooths each row using a penalized least-squares fit with positive
    %   Lambda (default 1e4), optional nonnegative per-feature Weights, and
    %   "banded" (default) or "sparse" penalty convention.
    %
    %   See also SavGol, AirPLS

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
