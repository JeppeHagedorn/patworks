classdef VSN < patworks.Transformer
    %VSN - Learn native RANSAC Variable Sorting for Normalization channel weights
    %   OBJ = VSN(NumParameters=K, Tolerance=T, ...) learns unsupervised
    %   spectral weights from random calibration-spectrum couples using
    %   minimal-model consensus (K=1 multiplicative, K=2..5 polynomial
    %   baselines; "auto" selects K and T maximizing inlier probability
    %   contrast). See Rabatel et al. (2020), J. Chemom. 34:e3164.
    %
    %   See also SNV, RNV, patworks.Pipeline

    properties (SetAccess = private)
        NumParameters = 2
        Tolerance = "auto"
        NumCouples = "auto"
        NumIterations = "auto"
        RandomState = 2300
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
                options.Tolerance = "auto"
                options.NumCouples = "auto"
                options.NumIterations = "auto"
                options.RandomState (1,1) {mustBeNumeric, mustBeReal, mustBeFinite, mustBeInteger, mustBeNonnegative, mustBeLessThanOrEqual(options.RandomState, 4294967295)} = 2300
                options.NJobs {patworks.internal.mustBeParallelJobs} = "auto"
                options.BatchSize (1,1) {mustBeNumeric, mustBeReal, mustBeFinite, mustBeInteger, mustBePositive} = 64
                options.MaxMemoryMB (1,1) {mustBeNumeric, mustBeReal, mustBeFinite, mustBePositive} = 128
                options.ZeroScale {mustBeTextScalar, mustBeMember(options.ZeroScale, ["error", "zero"])} = "error"
            end
            obj.NumParameters = validatedSetting(options.NumParameters, "NumParameters", true);
            obj.Tolerance = validatedSetting(options.Tolerance, "Tolerance", false);
            obj.NumCouples = validatedSetting(options.NumCouples, "NumCouples", true);
            obj.NumIterations = validatedSetting(options.NumIterations, "NumIterations", true);
            obj.RandomState = options.RandomState;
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
            settings.Tolerance = obj.Tolerance;
            settings.NumCouples = obj.NumCouples;
            settings.NumIterations = obj.NumIterations;
            settings.RandomState = obj.RandomState;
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
                error('patworks:scatter:VSNZeroScale', ...
                    ['%d spectra have zero or unresolved weighted spread after ' ...
                     'baseline removal. Use ZeroScale="zero" to map them to zeros.'], ...
                    nnz(d.Action == "reject"));
            end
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
        error('patworks:scatter:VSNInvalidSetting', ...
            '%s must be a positive numeric %s or auto.', name, kind);
    end
    value = double(value);
end
