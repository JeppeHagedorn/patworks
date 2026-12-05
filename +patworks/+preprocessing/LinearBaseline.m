classdef LinearBaseline < patworks.Transformer
    %LinearBaseline - Subtract a line through each spectrum's endpoints
    %   OBJ = LinearBaseline() subtracts the line connecting the first and
    %   last variable of each row. Requires at least two spectral variables.
    %
    %   See also PolynomialBaseline, ConstantBaseline

    methods (Access = protected)
        function obj = fitCore(obj, X)
            if size(X, 2) < 2
                error('patworks:baseline:TooFewFeatures', ...
                    'Endpoint correction requires at least two variables.');
            end
        end

        function Y = transformCore(~, X)
            fraction = linspace(0, 1, size(X, 2));
            Y = X - (X(:, 1) + (X(:, end) - X(:, 1)) .* fraction);
        end
    end
end
