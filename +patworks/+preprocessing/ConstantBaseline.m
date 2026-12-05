classdef ConstantBaseline < patworks.Transformer
    %ConstantBaseline - Subtract the mean in a baseline interval
    %   OBJ = ConstantBaseline(Start=A, End=B, XAxis=AXIS)
    %   subtracts each spectrum's mean over inclusive 1-based indices A:B
    %   (defaults Start=1, End=2), or nearest coordinates when XAxis is set.
    %
    %   See also LinearBaseline, PolynomialBaseline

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
