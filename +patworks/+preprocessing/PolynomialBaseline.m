classdef PolynomialBaseline < patworks.Transformer
    %PolynomialBaseline - Fit and subtract a polynomial baseline from each spectrum
    %   OBJ = patworks.preprocessing.PolynomialBaseline(Order=K, Indices=I)
    %   fits a degree-K polynomial to each spectrum at the variables I by least
    %   squares and subtracts it from the whole spectrum. Choose I in regions
    %   without absorption. With all variables (default) it removes a trend
    %   (detrending), including part of the broad bands. Use it for smooth,
    %   low-order drifts; AsLS, ArPLS and AirPLS need no anchor regions.
    %
    %   Options:
    %       Order   - polynomial degree (default 1)
    %       Indices - 1-based variables used for the fit (default all); at least
    %                 Order + 1 distinct ones
    %
    %   Notes:
    %       The polynomial runs over variable position scaled to [-1, 1], not
    %       over axis units.
    %
    %   References:
    %       Barnes, R.J., Dhanoa, M.S. and Lister, S.J. (1989). Standard normal
    %         variate transformation and de-trending of near-infrared diffuse
    %         reflectance spectra. Appl. Spectrosc. 43, 772-777 (detrending).
    %       Fitting only at the anchor variables Indices is a variant; the paper
    %       fits all variables.
    %
    %   Example:
    %       d = patworks.datasets.load("beer");
    %       cal = d.role("calibration");
    %       anchors = [1:50, 400:450];            % regions assumed free of absorption
    %       fitted = fit(patworks.preprocessing.PolynomialBaseline(Order=2, Indices=anchors), cal);
    %       patworks.plot.spectra(transform(fitted, cal));
    %
    %   See also LinearBaseline, SplineBaseline, AsLS

    properties (SetAccess = private)
        Order (1,1) double = 1
        Indices double = []
    end

    properties (Access = private)
        Design double = []
        BaselineIndices double = []
    end

    methods
        function obj = PolynomialBaseline(options)
            arguments
                options.Order (1,1) {mustBeNumeric, mustBeReal, mustBeFinite, mustBeInteger, mustBeNonnegative} = 1
                options.Indices {mustBeNumeric, mustBeReal, mustBeFinite, mustBeInteger, mustBePositive} = []
            end
            if ~isempty(options.Indices) && ~isvector(options.Indices)
                error('patworks:preprocessing:InvalidIndices', 'Indices must be a vector.');
            end
            obj.Order = options.Order;
            obj.Indices = reshape(double(options.Indices), 1, []);
        end
    end

    methods (Access = protected)
        function obj = fitCore(obj, X)
            n = size(X, 2);
            positions = obj.Indices;
            if isempty(positions)
                positions = 1:n;
            end
            if any(positions > n) || numel(unique(positions)) < obj.Order + 1
                error('patworks:preprocessing:InvalidIndices', ...
                    'Need Order+1 distinct indices within the spectral width.');
            end
            grid = linspace(-1, 1, n).';
            obj.Design = grid .^ (0:obj.Order);
            obj.BaselineIndices = positions;
        end

        function Y = transformCore(obj, X)
            coefficients = obj.Design(obj.BaselineIndices, :) \ X(:, obj.BaselineIndices).';
            Y = X - (obj.Design * coefficients).';
        end
    end
end
