classdef ParetoScaler < patworks.preprocessing.internal.ColumnAffine
    %ParetoScaler - Center variables and divide by a power of their standard deviation
    %   OBJ = patworks.preprocessing.ParetoScaler(P=P) subtracts the calibration
    %   mean of each variable and divides by its standard deviation raised to
    %   P (Pareto scaling for the default P = 0.5). P = 1 is autoscaling and
    %   P = 0 centering only. Use it when small variables should count more
    %   than with centering alone, without autoscaling's inflation of noise
    %   (common in metabolomics); for spectra MeanCenter is usually enough.
    %
    %   Options:
    %       P        - exponent of the standard deviation, 0 to 1 (default 0.5)
    %       WithMean - subtract the calibration mean first (default true)
    %
    %   Properties:
    %       Mean         - subtracted means (zeros if WithMean=false)
    %       Scale        - divisor of each variable
    %   inverseTransform(FITTED,Z) restores the original units.
    %
    %   Notes:
    %       Uses the population standard deviation (divide by N). Variables
    %       whose scale is at most 1e-8 are left unscaled, with a warning.
    %
    %   References:
    %       van den Berg, R.A., Hoefsloot, H.C.J., Westerhuis, J.A., Smilde,
    %         A.K. and van der Werf, M.J. (2006). Centering, scaling, and
    %         transformations: improving the biological information content of
    %         metabolomics data. BMC Genomics 7, 142.
    %       The general exponent P is a PATworks generalisation; P = 0.5 is
    %       Pareto scaling.
    %
    %   Example:
    %       d = patworks.datasets.load("beer");
    %       cal = d.role("calibration");
    %       fitted = fit(patworks.preprocessing.ParetoScaler(), cal);
    %       patworks.plot.spectra(transform(fitted, cal));
    %
    %   See also StandardScaler, MeanCenter, VastScaler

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
            % A repeated value far above 1 has a computed SD above that bound.
            constant = all(X == X(1, :), 1) & obj.P > 0;
            zeroScale = abs(scale) <= 1e-8 | constant;
            if any(zeroScale)
                warning('patworks:preprocessing:ConstantFeatures', ...
                    'Scale is zero for %d variable(s); these variables will not be scaled.', ...
                    nnz(zeroScale));
            end
            obj.Mean = mu;
            obj = obj.setAffine(mu, scale, zeroScale);
        end
    end
end
