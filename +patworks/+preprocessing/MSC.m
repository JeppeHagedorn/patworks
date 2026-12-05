classdef MSC < patworks.Transformer
    %MSC - Correct offsets and multiplicative scaling effects
    %   OBJ = MSC(Method=M, Reference=R, Weights=W) learns a "mean" (default)
    %   or "median" reference spectrum (or uses R) and removes additive and
    %   multiplicative scatter with optional Weights.
    %
    %   See also SNV, EMSC

    properties (SetAccess = private)
        Method = "mean"
        Reference = []
        Weights = []
        ReferenceSpectrum = []
        FittedWeights = []
    end

    properties (Access = private)
        RegressionOperator = []
    end

    methods
        function obj = MSC(options)
            arguments
                options.Method {mustBeTextScalar, mustBeMember(options.Method, ["mean", "median"])} = "mean"
                options.Reference {mustBeNumeric, mustBeReal, mustBeFinite} = []
                options.Weights {mustBeNumeric, mustBeReal, mustBeFinite} = []
            end
            obj.Method = string(options.Method);
            obj.Reference = patworks.preprocessing.internal.optionalRowVector(options.Reference, 'Reference');
            obj.Weights = patworks.preprocessing.internal.optionalRowVector(options.Weights, 'Weights');
        end
    end

    methods (Access = protected)
        function obj = fitCore(obj, X)
            nFeatures = size(X, 2);
            [obj.ReferenceSpectrum, obj.FittedWeights] = ...
                patworks.preprocessing.internal.resolveReferenceAndWeights( ...
                    X, obj.Method, obj.Reference, obj.Weights);
            design = [obj.ReferenceSpectrum(:), ones(nFeatures, 1)];
            weightedDesign = design .* obj.FittedWeights(:);
            if rank(weightedDesign) < 2
                error('patworks:scatter:SingularReference', ...
                    'Weighted MSC reference must be nonconstant and have rank two.');
            end
            % Thin QR avoids squaring the condition number of a nearly constant reference.
            [Q, R] = qr(weightedDesign, 'econ');
            obj.RegressionOperator = R \ Q.';
        end

        function Y = transformCore(obj, X)
            Y = obj.normalizeRows(X);
        end
    end

    methods (Hidden)
        function [Y, d] = normalizeRows(obj, X)
            coefficients = obj.RegressionOperator * (X .* obj.FittedWeights).';
            slope = coefficients(1, :).';
            Y = (X - coefficients(2, :).') ./ slope;
            if nargout > 1
                indices = find(obj.FittedWeights ~= 0);
                d = patworks.preprocessing.internal.normalizationDetails(slope, slope, indices);
                d.Weights = obj.FittedWeights;
            end
        end
    end
end
