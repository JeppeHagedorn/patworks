classdef ConstantBaseline < patworks.Transformer
    %ConstantBaseline - Subtract each spectrum's mean over a flat region
    %   OBJ = patworks.preprocessing.ConstantBaseline(Start=A, End=B) subtracts
    %   from each spectrum its mean over variables A to B (both included). Use
    %   it to remove a pure offset when a region without absorption exists;
    %   use LinearBaseline or PolynomialBaseline for sloping baselines and SNV
    %   or MSC for scatter.
    %
    %   Options:
    %       Start, End - region limits, both included. Variable indices by
    %                    default (Start=1, End=2); axis values when XAxis is
    %                    given (mapped to the nearest variables)
    %       XAxis      - axis values, one per variable (default none); not taken
    %                    from SpectralData, pass XAxis=D.Axis
    %
    %   Properties:
    %       Indices - variables of the fitted region
    %
    %   Example:
    %       d = patworks.datasets.load("beer");
    %       cal = d.role("calibration");
    %       step = patworks.preprocessing.ConstantBaseline(Start=400, End=500, XAxis=cal.Axis);
    %       patworks.plot.spectra(transform(fit(step, cal), cal));
    %
    %   See also LinearBaseline, PolynomialBaseline, ReferenceBaseline

    properties (SetAccess = private)
        Start (1,1) double = 1
        End (1,1) double = 2
        XAxis double = []
        Indices double = []
    end

    methods
        function obj = ConstantBaseline(options)
            arguments
                options.Start (1,1) {mustBeNumeric, mustBeReal, mustBeFinite} = 1
                options.End (1,1) {mustBeNumeric, mustBeReal, mustBeFinite} = 2
                options.XAxis {mustBeNumeric, mustBeReal, mustBeFinite} = []
            end
            if ~isempty(options.XAxis) && ~isvector(options.XAxis)
                error('patworks:baseline:InvalidAxis', 'XAxis must be a vector.');
            end
            obj.Start = options.Start;
            obj.End = options.End;
            obj.XAxis = reshape(double(options.XAxis), 1, []);
        end
    end

    methods (Access = protected)
        function obj = fitCore(obj, X)
            nFeatures = size(X, 2);
            [first, last] = resolveInclusiveInterval(obj.Start, obj.End, obj.XAxis, nFeatures);
            obj.Indices = first:last;
        end

        function Y = transformCore(obj, X)
            Y = X - mean(X(:, obj.Indices), 2);
        end
    end
end

function [first, last] = resolveInclusiveInterval(startVal, endVal, axis, nFeatures)
    if isempty(axis)
        bounds = [startVal, endVal];
        if any(bounds < 1) || any(fix(bounds) ~= bounds)
            error('patworks:baseline:InvalidInterval', ...
                'Start and End must be positive integer indices.');
        end
        first = startVal;
        last = endVal;
    else
        if numel(axis) ~= nFeatures
            error('patworks:baseline:InvalidAxis', ...
                'XAxis must have one coordinate per variable.');
        end
        [~, first] = min(abs(axis - startVal));
        [~, last] = min(abs(axis - endVal));
    end
    if first > last || last > nFeatures
        error('patworks:baseline:InvalidInterval', ...
            'The baseline interval must be ordered and within the spectrum.');
    end
end
