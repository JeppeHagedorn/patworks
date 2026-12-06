classdef PeakNormalizer < patworks.Transformer
    %PeakNormalizer - Divide each spectrum by its value at one point
    %   OBJ = patworks.preprocessing.PeakNormalizer(Point=P) divides each
    %   spectrum by its own value at variable P, for example the top of an
    %   internal-standard peak. Use it when one peak's intensity should be
    %   constant; BandNormalizer averages over a band and is less noisy.
    %
    %   Options:
    %       Point - 1-based variable index (default 1), or an axis value when
    %               XAxis is given (the nearest variable is used)
    %       XAxis - axis values, one per variable (default none); not taken from
    %               SpectralData, pass XAxis=D.Axis
    %
    %   Properties:
    %       PointIndex - the variable used
    %
    %   Example:
    %       d = patworks.datasets.load("beer");
    %       cal = d.role("calibration");
    %       fitted = fit(patworks.preprocessing.PeakNormalizer(Point=1450, XAxis=cal.Axis), cal);
    %       patworks.plot.spectra(transform(fitted, cal));
    %
    %   See also BandNormalizer, VectorNormalizer, normalizationReport

    properties (SetAccess = private)
        Point = 1
        XAxis = []
        PointIndex = []
    end

    methods
        function obj = PeakNormalizer(options)
            arguments
                options.Point (1,1) {mustBeNumeric, mustBeReal, mustBeFinite} = 1
                options.XAxis {mustBeNumeric, mustBeReal, mustBeFinite} = []
            end
            if ~isempty(options.XAxis) && ~isvector(options.XAxis)
                error('patworks:scale:AxisSize', ...
                    'XAxis must be a vector or empty.');
            end
            if isempty(options.XAxis)
                mustBeInteger(options.Point);
                mustBePositive(options.Point);
            end
            obj.Point = double(options.Point);
            obj.XAxis = double(options.XAxis(:).');
        end
    end

    methods (Access = protected)
        function obj = fitCore(obj, X)
            nFeatures = size(X, 2);
            if isempty(obj.XAxis)
                if obj.Point > nFeatures
                    error('patworks:scale:PointOutOfRange', ...
                        'Point must be a one-based index within the spectral width.');
                end
                obj.PointIndex = obj.Point;
            else
                if numel(obj.XAxis) ~= nFeatures
                    error('patworks:scale:AxisSize', ...
                        'XAxis must contain one value per spectral variable.');
                end
                [~, obj.PointIndex] = min(abs(obj.XAxis - obj.Point));
            end
        end

        function Y = transformCore(obj, X)
            Y = obj.normalizeRows(X);
        end
    end

    methods (Hidden)
        function [Y, d] = normalizeRows(obj, X)
            factor = X(:, obj.PointIndex);
            Y = X ./ factor;
            if nargout > 1
                d = patworks.preprocessing.internal.normalizationDetails(factor, factor, obj.PointIndex);
            end
        end
    end
end
