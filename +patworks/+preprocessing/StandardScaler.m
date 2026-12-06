classdef StandardScaler < patworks.preprocessing.internal.ColumnAffine
    %StandardScaler - Center each variable and scale it to unit variance (autoscaling)
    %   OBJ = patworks.preprocessing.StandardScaler() subtracts the calibration
    %   mean of each variable and divides by its calibration standard
    %   deviation. Use it for variables in different units (process data,
    %   multiblock inputs); for spectra it inflates noise in flat regions, so
    %   prefer MeanCenter or ParetoScaler there.
    %
    %   Options:
    %       WithMean - subtract the mean (default true)
    %       WithStd  - divide by the standard deviation (default true)
    %
    %   Properties:
    %       Mean          - subtracted means (zeros if WithMean=false)
    %       Scale         - divisor of each variable
    %       UnitScaleMask - constant variables, left unscaled
    %   inverseTransform(FITTED,Z) restores the original units.
    %
    %   Notes:
    %       Uses the population standard deviation (divide by N). Constant
    %       variables keep a scale of 1.
    %
    %   Example:
    %       X = [1 100; 2 300; 3 200; 4 400];
    %       fitted = fit(patworks.preprocessing.StandardScaler(), X);
    %       disp(transform(fitted, X))
    %
    %   See also MeanCenter, ParetoScaler, BlockScaler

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
