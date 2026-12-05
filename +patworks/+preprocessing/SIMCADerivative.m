classdef SIMCADerivative < patworks.Transformer
    %SIMCADerivative - Apply a quadratic central first-derivative filter
    %   OBJ = SIMCADerivative(Window=W, PaddingMode=B) fits a local
    %   quadratic polynomial over W points (default 17, rounding even widths
    %   up to odd) and evaluates its central first derivative. PaddingMode="crop"
    %   (default) trims unsupported edges; PaddingMode="nan" pads edges with NaN.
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
                        error('patworks:FeatureMismatch', ...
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
                error('patworks:FeatureMismatch', ...
                    'Supply one name per original variable.');
            end
            names = names(obj.OutputIndices);
        end
    end

    methods (Access = protected)
        function obj = fitCore(obj, X)
            width = obj.ActualWindow;
            if size(X, 2) < width
                error('patworks:derivative:WindowTooWide', ...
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
                error('patworks:NotFitted', ...
                    'Fit the derivative transformer first.');
            end
        end
    end
end
