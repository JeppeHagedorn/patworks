classdef ParetoScaler < patworks.preprocessing.internal.ColumnAffine
    %ParetoScaler - Scale variables by a power of population standard deviation
    %   OBJ = ParetoScaler(P=P, WithMean=FLAG) centers columns when FLAG is
    %   true (default) and divides by population standard deviation raised to
    %   exponent P in [0, 1] (default P=0.5). Near-zero scales use 1.
    %
    %   See also StandardScaler, VectorNormalizer, PeakNormalizer

    properties (SetAccess = private)
        P = 0.5
        WithMean = true
        Mean = []
    end

    methods
        function obj = ParetoScaler(options)
            arguments
                options.P (1,1) {mustBeNumeric, mustBeReal, mustBeFinite, mustBeGreaterThanOrEqual(options.P, 0), mustBeLessThanOrEqual(options.P, 1)} = 0.5
                options.WithMean (1,1) {mustBeA(options.WithMean, 'logical')} = true
            end
            obj.P = double(options.P);
            obj.WithMean = options.WithMean;
        end
    end

    methods (Access = protected)
        function obj = fitCore(obj, X)
            if obj.WithMean
                mu = mean(X, 1);
            else
                mu = zeros(1, size(X, 2));
            end
            scale = std(X, 1, 1) .^ obj.P;
            zeroScale = abs(scale) <= 1e-8;
            if any(zeroScale)
                warning('patworks:scale:ConstantFeatures', ...
                    'Scale is zero for %d variable(s); these variables will not be scaled.', ...
                    nnz(zeroScale));
            end
            obj.Mean = mu;
            obj = obj.setAffine(mu, scale, zeroScale);
        end
    end
end
