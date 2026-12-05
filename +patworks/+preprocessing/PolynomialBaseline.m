classdef PolynomialBaseline < patworks.Transformer
    %PolynomialBaseline - Subtract a fitted polynomial from each spectrum
    %   OBJ = PolynomialBaseline(Order=N, Indices=I) fits a degree-N
    %   polynomial (default Order=1) over 1-based Indices (default all
    %   variables) and subtracts it from each spectrum.
    %
    %   See also LinearBaseline, ConstantBaseline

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
                error('patworks:baseline:InvalidIndices', 'Indices must be a vector.');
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
                error('patworks:baseline:InvalidIndices', ...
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
