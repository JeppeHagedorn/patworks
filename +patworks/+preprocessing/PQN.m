classdef PQN < patworks.Transformer
    %PQN - Probabilistic Quotient Normalization to a fitted reference
    %   OBJ = PQN(InitialNormalization=N, Variables=I, ...) learns a median
    %   reference spectrum (after optional "l1" pre-scaling) and divides
    %   each spectrum by its median quotient to that reference.
    %
    %   See also VectorNormalizer, SNV

    properties (SetAccess = private)
        InitialNormalization
        Variables
        ReferenceSpectrum
        RelativeTolerance
        Reference = []
        UsableVariables = []
    end

    methods
        function obj = PQN(options)
            arguments
                options.InitialNormalization (1,1) string {mustBeMember(options.InitialNormalization, ["l1", "none"])} = "l1"
                options.Variables = []
                options.ReferenceSpectrum = []
                options.RelativeTolerance (1,1) double {mustBeReal, mustBeFinite, mustBeNonnegative, mustBeLessThan(options.RelativeTolerance, 1)} = sqrt(eps)
            end
            obj.InitialNormalization = options.InitialNormalization;
            obj.Variables = options.Variables;
            obj.ReferenceSpectrum = options.ReferenceSpectrum;
            obj.RelativeTolerance = options.RelativeTolerance;
        end

        function factors = dilutionFactors(obj, X)
            %dilutionFactors - Estimate multiplicative dilution per input row
            X = obj.validateTransformInput(X);
            factors = obj.quotients(X, true);
        end

        function X = inverseTransform(obj, Y, factors)
            %inverseTransform - Undo dilution correction with saved factors
            Y = obj.validateTransformInput(Y);
            validateattributes(factors, {'numeric'}, ...
                {'column', 'numel', size(Y, 1), 'real', 'finite', 'positive'});
            X = Y .* double(factors);
        end
    end

    methods (Access = protected)
        function obj = fitCore(obj, X)
            p = size(X, 2);
            indices = patworks.preprocessing.internal.normalizationVariables(obj.Variables, p);
            if ~isempty(obj.ReferenceSpectrum)
                validateattributes(obj.ReferenceSpectrum, {'numeric'}, ...
                    {'real', 'finite', 'vector', 'numel', p, 'nonsparse'});
                calibration = double(obj.ReferenceSpectrum(:).');
            else
                calibration = X;
            end
            if obj.InitialNormalization == "l1"
                norms = sum(abs(calibration(:, indices)), 2);
                if any(~isfinite(norms) | norms <= 0)
                    error('patworks:scale:InvalidPQNCalibration', ...
                        'Reference construction requires finite, positive L1 sums on the selected bands.');
                end
                calibration = calibration ./ norms;
            end
            obj.Reference = median(calibration, 1);
            magnitude = abs(obj.Reference(indices));
            obj.UsableVariables = indices(magnitude > obj.RelativeTolerance * max(magnitude));
            if isempty(obj.UsableVariables)
                error('patworks:scale:EmptyPQNReference', ...
                    'No selected reference band exceeds the relative threshold.');
            end
        end

        function Y = transformCore(obj, X)
            Y = obj.normalizeRows(X);
        end
    end

    methods (Hidden)
        function [Y, d] = normalizeRows(obj, X)
            factors = obj.quotients(X, nargout < 2);
            Y = X ./ factors;
            if nargout > 1
                d = patworks.preprocessing.internal.normalizationDetails(factors, factors, obj.UsableVariables);
                bad = ~isfinite(factors) | factors <= 0;
                d.Action(bad) = "reject";
                d.Reason(bad) = "nonpositive or nonfinite median quotient";
                d.Divisor(bad) = NaN;
                Y(bad, :) = NaN;
            end
        end
    end

    methods (Access = private)
        function factors = quotients(obj, X, strict)
            k = obj.UsableVariables;
            factors = median(X(:, k) ./ obj.Reference(k), 2);
            if strict && any(~isfinite(factors) | factors <= 0)
                error('patworks:scale:InvalidDilution', ...
                    'Each spectrum needs a finite, positive median quotient on the selected reference bands.');
            end
        end
    end
end
