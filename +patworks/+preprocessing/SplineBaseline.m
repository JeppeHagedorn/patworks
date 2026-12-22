classdef SplineBaseline < patworks.Transformer
    %SplineBaseline - Subtract a cubic spline drawn through anchor points
    %   OBJ = patworks.preprocessing.SplineBaseline(Indices=I) draws a cubic
    %   spline through each spectrum's values at the anchor variables I and
    %   subtracts it. Use it when you know points where the spectrum should be
    %   zero and the baseline is too curved for a polynomial; AsLS and ArPLS
    %   need no anchors.
    %
    %   Options:
    %       Indices - strictly increasing 1-based anchor variables (default the
    %                 first and last variable, which gives a straight line)
    %
    %   Example:
    %       d = patworks.datasets.load("beer");
    %       cal = d.role("calibration");
    %       fitted = fit(patworks.preprocessing.SplineBaseline(Indices=[1 150 450 700 926]), cal);
    %       patworks.plot.spectra(transform(fitted, cal));
    %
    %   See also PolynomialBaseline, LinearBaseline, RubberbandBaseline

    properties (SetAccess = private)
        Indices = []
    end

    properties (Access = private)
        SuppliedIndices = []
    end

    methods
        function obj = SplineBaseline(options)
            arguments
                options.Indices {mustBeNumeric, mustBeReal, mustBeFinite, mustBeInteger, mustBePositive} = []
            end
            if ~isempty(options.Indices) && ~isvector(options.Indices)
                error('patworks:preprocessing:InvalidIndices', ...
                    'Indices must be a vector or empty.');
            end
            obj.SuppliedIndices = double(options.Indices(:).');
            obj.Indices = obj.SuppliedIndices;
        end
    end

    methods (Access = protected)
        function obj = fitCore(obj, X)
            if isempty(obj.SuppliedIndices)
                indices = [1, size(X, 2)];
            else
                indices = obj.SuppliedIndices;
            end
            if numel(indices) < 2 || any(diff(indices) <= 0) || ...
                    indices(end) > size(X, 2)
                error('patworks:preprocessing:InvalidIndices', ...
                    'Need at least two increasing anchor indices within the spectrum.');
            end
            obj.Indices = indices;
        end

        function Y = transformCore(obj, X)
            baseline = spline(obj.Indices, X(:, obj.Indices), 1:size(X, 2));
            Y = X - baseline;
            % The spline passes through its anchors. Exact zeros keep a later
            % scaling step from turning rounding noise into a predictor.
            Y(:, obj.Indices) = 0;
        end
    end
end
