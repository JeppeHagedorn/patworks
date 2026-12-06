classdef LinearBaseline < patworks.Transformer
    %LinearBaseline - Subtract the straight line through each spectrum's end points
    %   OBJ = patworks.preprocessing.LinearBaseline() subtracts from each
    %   spectrum the line that joins its first and last values, so both ends
    %   become zero. Use it for a linear drift when both ends of the range are
    %   free of absorption; PolynomialBaseline fits the line (or a curve)
    %   through more points, ConstantBaseline removes an offset only. No
    %   options; nothing is learned. Needs at least two variables.
    %
    %   Example:
    %       d = patworks.datasets.load("beer");
    %       cal = d.role("calibration");
    %       fitted = fit(patworks.preprocessing.LinearBaseline(), cal);
    %       patworks.plot.spectra(transform(fitted, cal));
    %
    %   See also PolynomialBaseline, ConstantBaseline, SplineBaseline

    methods (Access = protected)
        function obj = fitCore(obj, X)
            if size(X, 2) < 2
                error('patworks:preprocessing:TooFewFeatures', ...
                    'Endpoint correction requires at least two variables.');
            end
        end

        function Y = transformCore(~, X)
            fraction = linspace(0, 1, size(X, 2));
            Y = X - (X(:, 1) + (X(:, end) - X(:, 1)) .* fraction);
        end
    end
end
