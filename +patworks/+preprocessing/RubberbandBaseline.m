classdef RubberbandBaseline < patworks.Transformer
    %RubberbandBaseline - Subtract the lower convex hull of each spectrum
    %   OBJ = RubberbandBaseline(NJobs=J) interpolates and subtracts the
    %   lower convex hull of each row independently in feature-index space.
    %
    %   See also SplineBaseline, PolynomialBaseline

    properties (SetAccess = private)
        NJobs = "auto"
    end

    methods
        function obj = RubberbandBaseline(options)
            arguments
                options.NJobs {patworks.internal.mustBeParallelJobs} = "auto"
            end
            obj.NJobs = options.NJobs;
        end
    end

    methods (Access = protected)
        function Y = transformCore(obj, X)
            if isempty(obj.NJobs) || (isnumeric(obj.NJobs) && obj.NJobs == 1)
                Y = obj.correctRows(X);
            else
                Y = patworks.internal.parallelRows(size(X, 1), obj.NJobs, ...
                    @(first, last) obj.correctRows(X(first:last, :)));
            end
        end

        function Y = correctRows(~, X)
            Y = zeros(size(X));
            for rowIndex = 1:size(X, 1)
                baseline = patworks.preprocessing.internal.lowerConvexBaseline(X(rowIndex, :));
                Y(rowIndex, :) = X(rowIndex, :) - baseline;
            end
        end
    end
end
