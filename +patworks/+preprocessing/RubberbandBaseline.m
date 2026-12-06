classdef RubberbandBaseline < patworks.Transformer
    %RubberbandBaseline - Subtract the lower convex hull of each spectrum
    %   OBJ = patworks.preprocessing.RubberbandBaseline() stretches a "rubber
    %   band" under each spectrum (its lower convex hull over variable
    %   position), interpolates it linearly and subtracts it. Each spectrum
    %   ends up touching zero at its hull points. Use it for convex,
    %   broad backgrounds in FTIR or Raman when no parameter tuning is wanted;
    %   a concave background is not removed (use AsLS or ArPLS).
    %
    %   Options:
    %       NJobs - workers over spectra: "auto" (default; a thread pool only if
    %               Parallel Computing Toolbox is installed), a count, or 1 = serial
    %
    %   Example:
    %       d = patworks.datasets.load("beer");
    %       cal = d.role("calibration");
    %       fitted = fit(patworks.preprocessing.RubberbandBaseline(), cal);
    %       patworks.plot.spectra(transform(fitted, cal));
    %
    %   See also AsLS, SplineBaseline, PolynomialBaseline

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
