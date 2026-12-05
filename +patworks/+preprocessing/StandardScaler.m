classdef StandardScaler < patworks.preprocessing.internal.ColumnAffine
    %StandardScaler - Center and scale variables using calibration statistics
    %   OBJ = StandardScaler(WithMean=FLAG, WithStd=FLAG) centers and scales
    %   columns by calibration means and population standard deviations
    %   (both flags default to true; constant columns use unit scale).
    %
    %   See also MeanCenter, ParetoScaler, MinMaxScaler

    properties (SetAccess = private)
        WithMean (1,1) logical = true
        WithStd (1,1) logical = true
        Mean double = []
    end

    methods
        function obj = StandardScaler(options)
            arguments
                options.WithMean (1,1) {mustBeA(options.WithMean, 'logical')} = true
                options.WithStd (1,1) {mustBeA(options.WithStd, 'logical')} = true
            end
            obj.WithMean = options.WithMean;
            obj.WithStd = options.WithStd;
        end
    end

    methods (Access = protected)
        function obj = fitCore(obj, X)
            nFeatures = size(X, 2);
            mu = zeros(1, nFeatures);
            scale = ones(1, nFeatures);
            constant = false(1, nFeatures);
            if obj.WithStd
                [variance, sampleMean] = var(X, 1, 1);
                n = size(X, 1);
                % Match scikit-learn's numerical constant-feature bound.
                constant = variance <= n .* eps .* variance + (n .* sampleMean .* eps).^2;
                scale = sqrt(variance);
                if obj.WithMean
                    mu = sampleMean;
                end
            elseif obj.WithMean
                mu = mean(X, 1);
            end
            obj.Mean = mu;
            obj = obj.setAffine(mu, scale, constant);
        end
    end
end
