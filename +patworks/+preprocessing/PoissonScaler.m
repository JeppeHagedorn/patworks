classdef PoissonScaler < patworks.Transformer
    %PoissonScaler - Divide by the square root of the mean signal (Poisson scaling)
    %   OBJ = patworks.preprocessing.PoissonScaler() divides each variable by
    %   sqrt(|calibration mean| + offset), the offset being OffsetPercent of the
    %   largest |mean|. For counting data (Raman, MS, photon counts) the noise
    %   variance grows with the signal, and this gives all variables similar
    %   noise. Use it before PCA or MCR of count data; for absorbance spectra
    %   use MeanCenter or ParetoScaler. Nothing is centered.
    %
    %   Options:
    %       OffsetPercent - offset as percent of the largest |mean| (default 3);
    %                       keeps weak variables from being blown up
    %       Dimension     - "variables" (default): one divisor per variable from
    %                       calibration; "samples": each spectrum divided by
    %                       sqrt(|its own mean| + offset), offset from calibration
    %
    %   Properties:
    %       Offset - the fitted offset
    %       Scale  - divisor of each variable (Dimension="variables")
    %   scaleFactors(FITTED,X) returns the divisors;
    %   inverseTransform(FITTED,Z,RowFactors=F) undoes the transform (F, the
    %   per-spectrum divisors, is needed for Dimension="samples").
    %
    %   Notes:
    %       Axis (option and property) is a deprecated alias of Dimension.
    %
    %   Example:
    %       level = repmat(linspace(5, 500, 50), 20, 1);
    %       X = level + sqrt(level) .* randn(20, 50);   % noise grows with the signal
    %       fitted = fit(patworks.preprocessing.PoissonScaler(), X);
    %       disp(std(transform(fitted, X)))
    %
    %   See also VastScaler, StandardScaler, VectorNormalizer

    properties (SetAccess = private)
        OffsetPercent
        Dimension
        Offset = []
        Scale = []
    end

    methods
        function obj = PoissonScaler(options)
            arguments
                options.OffsetPercent (1,1) double {mustBeReal, mustBeFinite, mustBeNonnegative} = 3
                options.Dimension (1,1) string {mustBeMember(options.Dimension, ["variables", "samples"])} = "variables"
                options.Axis (1,1) string {mustBeMember(options.Axis, ["variables", "samples"])}   % deprecated alias of Dimension
            end
            options = patworks.internal.deprecatedOption(options, "Axis", "Dimension", "patworks.preprocessing.PoissonScaler", "variables");
            obj.OffsetPercent = options.OffsetPercent;
            obj.Dimension = options.Dimension;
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
            if obj.Dimension == "variables"
                if ~isempty(options.RowFactors)
                    error('patworks:preprocessing:UnexpectedRowFactors', ...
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
            if obj.Dimension == "variables"
                levels = abs(mean(X, 1));
            else
                levels = abs(mean(X, 2));
            end
            obj.Offset = (obj.OffsetPercent / 100) * max(levels);
            if ~isfinite(obj.Offset)
                error('patworks:preprocessing:NumericalRange', ...
                    'Poisson offset exceeds floating-point range.');
            end
            if obj.Dimension == "variables"
                obj.Scale = poissonDivisors(levels, obj.Offset);
            end
        end

        function Y = transformCore(obj, X)
            Y = X ./ obj.divisors(X);
        end
    end

    methods (Access = private)
        function scale = divisors(obj, X)
            if obj.Dimension == "variables"
                scale = obj.Scale;
            else
                scale = poissonDivisors(abs(mean(X, 2)), obj.Offset);
            end
        end
    end

    methods (Hidden)
        function [Y, d] = normalizeRows(obj, X)
            if obj.Dimension ~= "samples"
                error('patworks:preprocessing:NormalizationMethod', ...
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

    properties (Dependent, Hidden, SetAccess = private)
        Axis % deprecated: use Dimension
    end

    methods
        function value = get.Axis(obj)
            value = obj.Dimension;
        end

        function obj = set.Axis(obj, value)
            % Lets objects saved before the rename load their value.
            obj.Dimension = value;
        end
    end
end

function [scale, raw] = poissonDivisors(levels, offset, strict)
    % hypot(sqrt(a), sqrt(b)) avoids overflow in a + b for large counts.
    scale = hypot(sqrt(levels), sqrt(offset));
    raw = scale;
    if (nargin < 3 || strict) && any(~isfinite(scale))
        error('patworks:preprocessing:NumericalRange', ...
            'Poisson divisors exceed floating-point range.');
    end
    scale(scale == 0) = 1;
end
