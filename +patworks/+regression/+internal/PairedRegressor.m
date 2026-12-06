classdef (Abstract) PairedRegressor < patworks.Transformer
    %PairedRegressor - Shared input contract for paired spectral calibration.

    properties (SetAccess = protected)
        Center = []
        Intercept = []
        Coefficients = []
        LabeledCount = 0
        PairCount = 0
    end

    methods
        function obj = fitPaired(obj, weak, strong, y)
            % Paired rows describe the same specimen. NaN hides its assay.
            obj = obj.fit(weak, y, Metadata=struct('PairedView', strong));
        end

        function y = predict(obj, X, options)
            arguments
                obj
                X
                options.Metadata (1,1) struct = struct() %#ok<INUSA>
            end
            X = patworks.internal.unwrapData(X);
            y = obj.transform(X);
        end

        function names = getFeatureNamesOut(obj, inputFeatures)
            % transform returns the one predicted response column.
            arguments
                obj
                inputFeatures = []
            end
            getFeatureNamesOut@patworks.Transformer(obj, inputFeatures);
            names = "prediction";
        end
    end

    methods (Access = protected)
        function obj = fitWithContextCore(obj, X, y, metadata)
            if ~isfield(metadata, 'PairedView') || ~isequal(size(metadata.PairedView), size(X))
                error('patworks:regression:Pairs', ...
                    'Supply two aligned samples-by-wavelengths views with fitPaired.');
            end
            other = patworks.internal.matrix(metadata.PairedView);
            if ~isnumeric(y) || ~isreal(y) || ~iscolumn(y) || numel(y) ~= size(X, 1) || ...
                    any(isinf(y)) || nnz(isfinite(y)) < 2 || numel(unique(y(isfinite(y)))) < 2
                error('patworks:regression:Labels', ...
                    'Supply two or more varying finite labels and NaN for unassayed pairs.');
            end
            obj.LabeledCount = nnz(isfinite(y));
            obj.PairCount = numel(y);
            obj = obj.trainPaired(X, other, double(y));
            obj.NumFeaturesOut = 1;
        end

        function y = transformCore(obj, X)
            y = obj.Intercept + (X - obj.Center) * obj.Coefficients;
        end
    end

    methods (Abstract, Access = protected)
        obj = trainPaired(obj, X, other, y)
    end
end
