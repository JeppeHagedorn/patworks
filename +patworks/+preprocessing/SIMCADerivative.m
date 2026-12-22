classdef SIMCADerivative < patworks.Transformer
    %SIMCADerivative - Take a quadratic first derivative as SIMCA does
    %   OBJ = patworks.preprocessing.SIMCADerivative(Window=W) fits a quadratic
    %   to each window of W variables and returns its slope at the centre: a
    %   Savitzky-Golay first derivative with PolyOrder 2, as in SIMCA. An even
    %   W is rounded up to the next odd number. Use it to reproduce SIMCA
    %   preprocessing; SavGol offers other orders and derivatives.
    %
    %   Options:
    %       Window      - window width in variables, >= 3 (default 17)
    %       PaddingMode - "crop" (default): drop (W-1)/2 variables at each end,
    %                     so the output is narrower and the axis is cropped;
    %                     "nan": keep the width and set the ends to NaN
    %
    %   Properties:
    %       ActualWindow       - odd window used
    %       FilterCoefficients - derivative filter
    %       OutputIndices      - input variables that are kept
    %
    %   Notes:
    %       Derivatives are per variable step, not per axis unit.
    %
    %   References:
    %       Savitzky, A. and Golay, M.J.E. (1964). Smoothing and differentiation
    %         of data by simplified least squares procedures. Anal. Chem. 36,
    %         1627-1639.
    %
    %   Example:
    %       d = patworks.datasets.load("beer");
    %       cal = d.role("calibration");
    %       fitted = fit(patworks.preprocessing.SIMCADerivative(Window=15), cal);
    %       patworks.plot.spectra(transform(fitted, cal));
    %
    %   See also SavGol, NorrisWilliamsDerivative

    properties (SetAccess = private)
        Window = 17
        PaddingMode = "crop"
        ActualWindow = 17
        FilterCoefficients = []
        OutputIndices = []
    end

    methods
        function obj = SIMCADerivative(options)
            arguments
                options.Window (1,1) {mustBeNumeric, mustBeReal, mustBeFinite, mustBeInteger, mustBeGreaterThanOrEqual(options.Window, 3)} = 17
                options.PaddingMode {mustBeTextScalar, mustBeMember(options.PaddingMode, ["crop", "nan"])} = "crop"
            end
            obj.Window = double(options.Window);
            obj.PaddingMode = string(options.PaddingMode);
            obj.ActualWindow = obj.Window + double(mod(obj.Window, 2) == 0);
        end

        function metadata = transformMetadata(obj, metadata)
            %transformMetadata - Retain supported axes and feature labels
            arguments
                obj
                metadata (1,1) {mustBeA(metadata, 'struct')}
            end
            obj.requireFitted();
            for field = ["XAxis", "FeatureNames"]
                if isfield(metadata, field)
                    value = metadata.(field);
                    if isvector(value) && numel(value) == obj.NumFeaturesIn
                        metadata.(field) = value(obj.OutputIndices);
                    elseif ismatrix(value) && size(value, 2) == obj.NumFeaturesIn
                        metadata.(field) = value(:, obj.OutputIndices);
                    else
                        error('patworks:estimator:FeatureMismatch', ...
                            'Feature metadata must match the fitted input width.');
                    end
                end
            end
            for field = ["XSource", "XExternal"]
                if isfield(metadata, field) && isnumeric(metadata.(field)) && ...
                        size(metadata.(field), 2) == obj.NumFeaturesIn
                    metadata.(field) = obj.transform(metadata.(field));
                end
            end
        end

        function names = getFeatureNamesOut(obj, names)
            %getFeatureNamesOut - Name retained derivative variables
            arguments
                obj
                names = []
            end
            obj.requireFitted();
            if isempty(names)
                names = "x" + (0:obj.NumFeaturesIn-1);
            else
                names = reshape(string(names), 1, []);
            end
            if numel(names) ~= obj.NumFeaturesIn
                error('patworks:estimator:FeatureMismatch', ...
                    'Supply one name per original variable.');
            end
            names = names(obj.OutputIndices);
        end
    end

    methods (Access = protected)
        function obj = fitCore(obj, X)
            width = obj.ActualWindow;
            if size(X, 2) < width
                error('patworks:preprocessing:WindowTooWide', ...
                    'The derivative window exceeds the spectral width.');
            end
            half = (width - 1) / 2;
            t = (-half:half).';
            operator = pinv([ones(width, 1), t, t.^2]);
            obj.FilterCoefficients = operator(2, :);
            if obj.PaddingMode == "crop"
                obj.OutputIndices = (half + 1):(size(X, 2) - half);
                obj.NumFeaturesOut = numel(obj.OutputIndices);
            else
                obj.OutputIndices = 1:size(X, 2);
            end
        end

        function Y = transformCore(obj, X)
            valid = conv2(X, fliplr(obj.FilterCoefficients), 'valid');
            % The derivative of a constant is zero, not rounding noise.
            valid(patworks.preprocessing.internal.flatRows(X), :) = 0;
            if obj.PaddingMode == "crop"
                Y = valid;
            else
                half = (obj.ActualWindow - 1) / 2;
                Y = nan(size(X));
                Y(:, half + 1:end - half) = valid;
            end
        end
    end

    methods (Access = private)
        function requireFitted(obj)
            if ~obj.IsFitted
                error('patworks:estimator:NotFitted', ...
                    'Fit the derivative transformer first.');
            end
        end
    end
end
