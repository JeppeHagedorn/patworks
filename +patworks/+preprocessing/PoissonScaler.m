classdef PoissonScaler < patworks.Transformer
    %PoissonScaler - Divide intensities by the square root of a mean signal
    %   OBJ = PoissonScaler(OffsetPercent=P, Axis=A) divides along
    %   Axis="variables" (default) or "samples" by sqrt(|mean| + offset),
    %   where offset is P percent (default 3) of max(|mean|).
    %
    %   See also VastScaler, StandardScaler, VectorNormalizer

    properties (SetAccess = private)
        OffsetPercent
        Axis
        Offset = []
        Scale = []
    end

    methods
        function obj = PoissonScaler(options)
            arguments
                options.OffsetPercent (1,1) double {mustBeReal, mustBeFinite, mustBeNonnegative} = 3
                options.Axis (1,1) string {mustBeMember(options.Axis, ["variables", "samples"])} = "variables"
            end
            obj.OffsetPercent = options.OffsetPercent;
            obj.Axis = options.Axis;
        end

        function factors = scaleFactors(obj, X)
            %scaleFactors - Return divisors in the fitted or sample dimension
            X = obj.validateTransformInput(X);
            factors = obj.divisors(X);
        end

        function X = inverseTransform(obj, Y, options)
            %inverseTransform - Restore units using the original divisors
            arguments
                obj (1,1) patworks.preprocessing.PoissonScaler
                Y
                options.RowFactors = []
            end
            Y = obj.validateTransformInput(Y);
            if obj.Axis == "variables"
                if ~isempty(options.RowFactors)
                    error('patworks:scale:UnexpectedRowFactors', ...
                        'Variable-mode inverse uses its stored column factors.');
                end
                X = Y .* obj.Scale;
            else
                factors = options.RowFactors;
                validateattributes(factors, {'numeric'}, ...
                    {'column', 'numel', size(Y, 1), 'real', 'finite', 'positive'});
                X = Y .* double(factors);
            end
        end
    end

    methods (Access = protected)
        function obj = fitCore(obj, X)
            if obj.Axis == "variables"
                levels = abs(mean(X, 1));
            else
                levels = abs(mean(X, 2));
            end
            obj.Offset = (obj.OffsetPercent / 100) * max(levels);
            if ~isfinite(obj.Offset)
                error('patworks:scale:NumericalRange', ...
                    'Poisson offset exceeds floating-point range.');
            end
            if obj.Axis == "variables"
                obj.Scale = poissonDivisors(levels, obj.Offset);
            end
        end

        function Y = transformCore(obj, X)
            Y = X ./ obj.divisors(X);
        end
    end

    methods (Access = private)
        function scale = divisors(obj, X)
            if obj.Axis == "variables"
                scale = obj.Scale;
            else
                scale = poissonDivisors(abs(mean(X, 2)), obj.Offset);
            end
        end
    end

    methods (Hidden)
        function [Y, d] = normalizeRows(obj, X)
            if obj.Axis ~= "samples"
                error('patworks:scale:NormalizationMethod', ...
                    'Poisson reporting requires Axis="samples".');
            end
            [divisor, raw] = poissonDivisors(abs(mean(X, 2)), obj.Offset, false);
            Y = X ./ divisor;
            d = patworks.preprocessing.internal.normalizationDetails(raw, divisor, 1:size(X, 2));
            d.Action(raw == 0) = "use unit divisor";
            d.Reason(raw == 0) = "zero Poisson divisor";
            bad = ~isfinite(raw);
            d.Action(bad) = "reject";
            d.Reason(bad) = "Poisson divisor outside numeric range";
            d.Divisor(bad) = NaN;
            Y(bad, :) = NaN;
        end
    end
end

function [scale, raw] = poissonDivisors(levels, offset, strict)
    % hypot(sqrt(a), sqrt(b)) avoids overflow in a + b for large counts.
    scale = hypot(sqrt(levels), sqrt(offset));
    raw = scale;
    if (nargin < 3 || strict) && any(~isfinite(scale))
        error('patworks:scale:NumericalRange', ...
            'Poisson divisors exceed floating-point range.');
    end
    scale(scale == 0) = 1;
end
