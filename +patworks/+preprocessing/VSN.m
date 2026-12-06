classdef VSN < patworks.Transformer
    %VSN - Scatter correction that learns which variables to trust (variable sorting)
    %   OBJ = patworks.preprocessing.VSN() compares random pairs of calibration
    %   spectra and learns, per variable, how often it follows a simple
    %   scatter model (scale plus polynomial baseline). Those probabilities
    %   become weights, and each spectrum is then corrected by a weighted
    %   baseline fit and divided by its weighted spread (variable sorting for
    %   normalization, Rabatel et al. 2020, J. Chemom.). Use it instead of SNV
    %   when bands that change with the analyte would bias the scaling.
    %
    %   Options:
    %       NumParameters - scatter model: 1 = scale only, 2..5 = scale plus a
    %                       polynomial baseline with NumParameters-1 terms
    %                       (default 2), or "auto" to choose
    %       ResidualTolerance - residual limit for a variable to count as fitting
    %                       (default "auto": several candidates, best kept)
    %       NumCouples    - spectrum pairs drawn (default "auto" = 200*log10(n))
    %       NumIterations - random trials per pair (default "auto" = 100*log10(p))
    %       Seed          - seed (default 2300); fits are reproducible
    %       NJobs         - workers: "auto" (default; a thread pool only if
    %                       Parallel Computing Toolbox is installed), a count,
    %                       or 1 = serial; results do not depend on it
    %       BatchSize     - trials per computing batch (default 64)
    %       MaxMemoryMB   - fit errors if its planned memory exceeds this (default 128)
    %       ZeroScale     - spectrum with zero weighted spread: "error" (default)
    %                       or "zero" (zeros)
    %
    %   Properties:
    %       Weights             - weight of each variable (probability squared)
    %       InlierProbability   - how often each variable fitted the model
    %       NumParametersFitted, ToleranceFitted - settings used
    %       Execution           - how the fit was run (serial or parallel)
    %   diagnostics(FITTED,X) reports each spectrum's divisor.
    %
    %   Notes:
    %       The weights are learned from the calibration spectra; fit VSN
    %       inside the training folds (Pipeline). Fitting takes longer than
    %       SNV; reduce NumCouples and NumIterations for quick trials.
    %       RandomState= (option and property) is a deprecated alias of Seed.
    %       Tolerance (option and property) is a deprecated alias of ResidualTolerance.
    %
    %   Example:
    %       d = patworks.datasets.load("beer");
    %       cal = d.role("calibration");
    %       fitted = fit(patworks.preprocessing.VSN(NumCouples=50, NumIterations=50), cal);
    %       patworks.plot.spectra(transform(fitted, d.role("test")));
    %
    %   See also SNV, RNV, SubsetSNV, normalizationReport

    properties (SetAccess = private)
        NumParameters = 2
        ResidualTolerance = "auto"
        NumCouples = "auto"
        NumIterations = "auto"
        Seed = 2300
        NJobs = "auto"
        BatchSize = 64
        MaxMemoryMB = 128
        ZeroScale = "error"
        Weights = []
        InlierProbability = []
        NumParametersFitted = 0
        ToleranceFitted = NaN
        PairIndices = []
        Result = struct()
        Execution = struct()
    end

    properties (Access = private)
        BaselineDesign = []
        BaselineProjection = []
    end

    methods
        function obj = VSN(options)
            arguments
                options.NumParameters = 2
                options.ResidualTolerance = "auto"
                options.Tolerance   % deprecated alias of ResidualTolerance
                options.NumCouples = "auto"
                options.NumIterations = "auto"
                options.Seed (1,1) {mustBeNumeric, mustBeReal, mustBeFinite, mustBeInteger, mustBeNonnegative, mustBeLessThanOrEqual(options.Seed, 4294967295)} = 2300
                options.RandomState (1,1) {mustBeNumeric, mustBeReal, mustBeFinite, mustBeInteger, mustBeNonnegative, mustBeLessThanOrEqual(options.RandomState, 4294967295)}   % deprecated alias of Seed
                options.NJobs {patworks.internal.mustBeParallelJobs} = "auto"
                options.BatchSize (1,1) {mustBeNumeric, mustBeReal, mustBeFinite, mustBeInteger, mustBePositive} = 64
                options.MaxMemoryMB (1,1) {mustBeNumeric, mustBeReal, mustBeFinite, mustBePositive} = 128
                options.ZeroScale {mustBeTextScalar, mustBeMember(options.ZeroScale, ["error", "zero"])} = "error"
            end
            options = patworks.internal.deprecatedOption(options, "Tolerance", "ResidualTolerance", "patworks.preprocessing.VSN", "auto");
            options = patworks.internal.deprecatedOption(options, "RandomState", "Seed", "patworks.preprocessing.VSN", 2300);
            obj.NumParameters = validatedSetting(options.NumParameters, "NumParameters", true);
            obj.ResidualTolerance = validatedSetting(options.ResidualTolerance, "ResidualTolerance", false);
            obj.NumCouples = validatedSetting(options.NumCouples, "NumCouples", true);
            obj.NumIterations = validatedSetting(options.NumIterations, "NumIterations", true);
            obj.Seed = options.Seed;
            obj.NJobs = options.NJobs;
            obj.BatchSize = options.BatchSize;
            obj.MaxMemoryMB = options.MaxMemoryMB;
            obj.ZeroScale = string(options.ZeroScale);
        end

        function details = diagnostics(obj, X)
            %diagnostics - Report normalization factors with calibrated weights
            X = patworks.internal.unwrapData(X);
            X = obj.validateTransformInput(X);
            [~, details] = obj.normalizeRows(X);
            details.NumParameters = obj.NumParametersFitted;
            details.Tolerance = obj.ToleranceFitted;
        end
    end

    methods (Hidden)
        function [Y, d] = normalizeRows(obj, X)
            %normalizeRows - Weighted baseline removal and weighted-spread division
            [Y, d] = patworks.preprocessing.internal.applyVariableSorting( ...
                X, obj.Weights, obj.BaselineDesign, obj.BaselineProjection, obj.ZeroScale);
        end
    end

    methods (Access = protected)
        function obj = fitCore(obj, X)
            settings = struct();
            settings.NumParameters = obj.NumParameters;
            settings.Tolerance = obj.ResidualTolerance;
            settings.NumCouples = obj.NumCouples;
            settings.NumIterations = obj.NumIterations;
            settings.Seed = obj.Seed;
            settings.NJobs = obj.NJobs;
            settings.BatchSize = obj.BatchSize;
            settings.MaxMemoryMB = obj.MaxMemoryMB;
            model = patworks.preprocessing.internal.fitVariableSorting(X, settings);
            obj.Weights = model.Weights;
            obj.InlierProbability = model.InlierProbability;
            obj.NumParametersFitted = model.NumParameters;
            obj.ToleranceFitted = model.Tolerance;
            obj.PairIndices = model.PairIndices;
            obj.BaselineDesign = model.BaselineDesign;
            obj.BaselineProjection = model.BaselineProjection;
            obj.Result = model.Result;
            obj.Execution = model.Execution;
        end

        function Y = transformCore(obj, X)
            [Y, d] = obj.normalizeRows(X);
            if any(d.Action == "reject")
                error('patworks:preprocessing:VSNZeroScale', ...
                    ['%d spectra have zero or unresolved weighted spread after ' ...
                     'baseline removal. Use ZeroScale="zero" to map them to zeros.'], ...
                    nnz(d.Action == "reject"));
            end
        end
    end

    properties (Dependent, Hidden, SetAccess = private)
        RandomState % deprecated: use Seed
    end

    methods
        function value = get.RandomState(obj)
            value = obj.Seed;
        end

        function obj = set.RandomState(obj, value)
            % Lets objects saved before the rename load their value.
            obj.Seed = value;
        end
    end

    properties (Dependent, Hidden, SetAccess = private)
        Tolerance % deprecated: use ResidualTolerance
    end

    methods
        function value = get.Tolerance(obj)
            value = obj.ResidualTolerance;
        end

        function obj = set.Tolerance(obj, value)
            % Lets objects saved before the rename load their value.
            obj.ResidualTolerance = value;
        end
    end
end

function value = validatedSetting(value, name, requireInteger)
    isAutoText = (ischar(value) && isrow(value)) || ...
        (isstring(value) && isscalar(value) && ~ismissing(value));
    if (isnumeric(value) && isempty(value)) || (isAutoText && strcmp(value, 'auto'))
        value = "auto";
        return
    end
    valid = isnumeric(value) && isreal(value) && isscalar(value) && isfinite(value) && value > 0;
    if valid && requireInteger
        valid = (fix(value) == value);
    end
    if ~valid
        if requireInteger
            kind = "integer";
        else
            kind = "scalar";
        end
        error('patworks:preprocessing:VSNInvalidSetting', ...
            '%s must be a positive numeric %s or auto.', name, kind);
    end
    value = double(value);
end
