classdef EMSC < patworks.Transformer
    %EMSC - Remove polynomial scatter and optional spectral interferences
    %   OBJ = EMSC(Method=M, Order=K, ...) fits a degree-K polynomial
    %   baseline (default K=2), a "mean" (default) or "median" reference
    %   (or supplied Reference), and optional rowwise Interferences with
    %   optional wavelength Weights.
    %
    %   See also MSC, SNV

    properties (SetAccess = private)
        Method = "mean"
        Order = 2
        Reference = []
        Interferences = []
        Weights = []
        ReferenceSpectrum = []
        FittedWeights = []
        DesignMatrix = []
    end

    properties (Access = private)
        RegressionOperator = []
    end

    methods
        function obj = EMSC(options)
            arguments
                options.Method {mustBeTextScalar, mustBeMember(options.Method, ["mean", "median"])} = "mean"
                options.Order (1,1) {mustBeNumeric, mustBeReal, mustBeFinite, mustBeInteger, mustBeNonnegative} = 2
                options.Reference {mustBeNumeric, mustBeReal, mustBeFinite} = []
                options.Interferences {mustBeNumeric, mustBeReal, mustBeFinite} = []
                options.Weights {mustBeNumeric, mustBeReal, mustBeFinite} = []
            end
            if ~ismatrix(options.Interferences)
                error('patworks:scatter:InterferenceSize', ...
                    'Interferences must be a two-dimensional matrix.');
            end
            obj.Method = string(options.Method);
            obj.Order = double(options.Order);
            obj.Reference = patworks.preprocessing.internal.optionalRowVector(options.Reference, 'Reference');
            obj.Interferences = double(options.Interferences);
            obj.Weights = patworks.preprocessing.internal.optionalRowVector(options.Weights, 'Weights');
        end
    end

    methods (Access = protected)
        function obj = fitCore(obj, X)
            nFeatures = size(X, 2);
            [obj.ReferenceSpectrum, obj.FittedWeights] = ...
                patworks.preprocessing.internal.resolveReferenceAndWeights( ...
                    X, obj.Method, obj.Reference, obj.Weights);
            axisIndices = linspace(-1, 1, nFeatures).';
            if nFeatures == 1
                axisIndices = -1;
            end
            obj.DesignMatrix = [axisIndices .^ (0:obj.Order), obj.ReferenceSpectrum(:)];
            if ~isempty(obj.Interferences)
                if size(obj.Interferences, 2) ~= nFeatures
                    error('patworks:scatter:InterferenceSize', ...
                        'Interference spectra must match the spectral width.');
                end
                obj.DesignMatrix = [obj.DesignMatrix, obj.Interferences.'];
            end
            weightedDesign = obj.DesignMatrix .* obj.FittedWeights(:);
            [leftVectors, singularValues, rightVectors] = svd(weightedDesign, 'econ');
            singularValues = diag(singularValues);
            rightVectors = rightVectors(:, 1:numel(singularValues));
            % Match NumPy lstsq(rcond=None) rank cutoff.
            tolerance = eps * max(size(weightedDesign)) * max(singularValues);
            keep = singularValues > tolerance;
            obj.RegressionOperator = ...
                (rightVectors(:, keep) ./ singularValues(keep).') * leftVectors(:, keep).';
        end

        function Y = transformCore(obj, X)
            Y = obj.normalizeRows(X);
        end
    end

    methods (Hidden)
        function [Y, d] = normalizeRows(obj, X)
            if all(obj.FittedWeights == 1)
                coefficients = obj.RegressionOperator * X.';
            else
                coefficients = obj.RegressionOperator * (X .* obj.FittedWeights).';
            end
            referenceTerm = obj.Order + 2;
            slopes = coefficients(referenceTerm, :).';
            coefficients(referenceTerm, :) = 0;
            baseline = coefficients.' * obj.DesignMatrix.';
            Y = (X - baseline) ./ slopes;
            if nargout > 1
                indices = find(obj.FittedWeights ~= 0);
                d = patworks.preprocessing.internal.normalizationDetails(slopes, slopes, indices);
                d.Weights = obj.FittedWeights;
            end
        end
    end
end
