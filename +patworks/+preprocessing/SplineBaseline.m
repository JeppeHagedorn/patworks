classdef SplineBaseline < patworks.Transformer
    %SplineBaseline - Subtract an interpolated cubic spline baseline
    %   OBJ = SplineBaseline(Indices=I) interpolates a cubic spline
    %   through strictly increasing 1-based anchor indices I (default
    %   endpoints [1, end]) and subtracts it from each spectrum.
    %
    %   See also PolynomialBaseline, LinearBaseline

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
                error('patworks:baseline:InvalidIndices', ...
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
                error('patworks:baseline:InvalidIndices', ...
                    'Need at least two increasing anchor indices within the spectrum.');
            end
            obj.Indices = indices;
        end

        function Y = transformCore(obj, X)
            baseline = spline(obj.Indices, X(:, obj.Indices), 1:size(X, 2));
            Y = X - baseline;
        end
    end
end
