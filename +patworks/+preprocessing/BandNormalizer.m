classdef BandNormalizer < patworks.Transformer
    %BandNormalizer - Scale spectra by a band's mean or integrated intensity
    %   OBJ = BandNormalizer(Start=A, End=B, XAxis=AXIS, Aggregation=M, BaselineCorrection=TF)
    %   divides each row by the "mean" (default) or trapezoidal "area" over
    %   1-based Start:(End-1) (End=-1 stops before the final variable) or
    %   nearest XAxis coordinates, with optional linear endpoint subtraction.
    %
    %   See also PeakNormalizer, VectorNormalizer, ConstantBaseline

    properties (SetAccess = private)
        Start = 1
        End = -1
        XAxis = []
        Aggregation = "mean"
        BaselineCorrection = false
        StartIndex = []
        EndIndex = []
        Indices = []
    end

    methods
        function obj = BandNormalizer(options)
            arguments
                options.Start {mustBeNumeric, mustBeReal, mustBeFinite} = []
                options.End (1,1) {mustBeNumeric, mustBeReal, mustBeFinite} = -1
                options.XAxis {mustBeNumeric, mustBeReal, mustBeFinite} = []
                options.Aggregation {mustBeTextScalar, mustBeMember(options.Aggregation, ["mean", "area"])} = "mean"
                options.BaselineCorrection (1,1) {mustBeA(options.BaselineCorrection, 'logical')} = false
            end
            if ~isempty(options.XAxis) && ~isvector(options.XAxis)
                error('patworks:scale:AxisSize', 'XAxis must be a vector.');
            end
            if ~isempty(options.Start) && ~isscalar(options.Start)
                error('patworks:scale:InvalidBand', 'Start must be scalar.');
            end
            obj.XAxis = double(options.XAxis(:).');
            if isempty(options.Start)
                obj.Start = double(isempty(obj.XAxis));
            else
                obj.Start = double(options.Start);
            end
            obj.End = double(options.End);
            obj.Aggregation = string(options.Aggregation);
            obj.BaselineCorrection = options.BaselineCorrection;

            validateBandOptions(obj.Start, obj.End, obj.XAxis);
        end
    end

    methods (Access = protected)
        function obj = fitCore(obj, X)
            nFeatures = size(X, 2);
            [obj.StartIndex, obj.EndIndex] = resolveBandBounds( ...
                obj.Start, obj.End, obj.XAxis, nFeatures);
            if obj.Aggregation == "area" && isempty(obj.XAxis)
                error('patworks:scale:AreaRequiresAxis', ...
                    'XAxis is required for area aggregation.');
            end
            obj.Indices = obj.StartIndex:min(nFeatures, obj.EndIndex - 1);
        end

        function Y = transformCore(obj, X)
            Y = obj.normalizeRows(X);
        end
    end

    methods (Hidden)
        function [Y, d] = normalizeRows(obj, X)
            band = X(:, obj.Indices);
            coordinates = [];
            if ~isempty(obj.XAxis)
                coordinates = obj.XAxis(obj.Indices);
            end

            if obj.BaselineCorrection
                if isempty(band)
                    if nargout > 1
                        raw = nan(size(X, 1), 1);
                        Y = nan(size(X));
                        d = patworks.preprocessing.internal.normalizationDetails(raw, raw, obj.Indices);
                        d.Action(:) = "reject";
                        d.Reason(:) = "empty baseline correction band";
                        return
                    end
                    error('patworks:scale:EmptyBand', ...
                        'Baseline correction requires a nonempty band.');
                end
                if isempty(coordinates) || coordinates(end) == coordinates(1)
                    fraction = linspace(0, 1, numel(obj.Indices));
                else
                    fraction = (coordinates - coordinates(1)) ./ (coordinates(end) - coordinates(1));
                end
                band = band - (band(:, 1) + (band(:, end) - band(:, 1)) .* fraction);
            end

            if obj.Aggregation == "mean"
                factor = mean(band, 2);
            else
                factor = trapz(coordinates, band, 2);
            end

            zero = abs(factor) <= 1e-8;
            raw = factor;
            if any(zero) && nargout < 2
                warning('patworks:scale:ZeroBandFactor', ...
                    'The band factor is zero for %d spectra; no scaling.', nnz(zero));
            end
            factor(zero) = 1;
            Y = X ./ factor;
            if nargout > 1
                d = patworks.preprocessing.internal.normalizationDetails(raw, factor, obj.Indices);
                d.Action(zero) = "use unit divisor";
                d.Reason(zero) = "zero or near-zero band factor";
            end
        end
    end
end

function validateBandOptions(startVal, endVal, axis)
    if isempty(axis)
        validStart = startVal >= 1 && fix(startVal) == startVal;
        validEnd = endVal == -1 || (endVal >= 1 && fix(endVal) == endVal);
        if ~validStart || ~validEnd
            error('patworks:scale:InvalidBand', ...
                'Use positive integer indices, or End=-1.');
        end
    elseif startVal < 0 || endVal < -1
        error('patworks:scale:InvalidBand', ...
            'Start must be nonnegative and End at least -1.');
    end
end

function [startIdx, endIdx] = resolveBandBounds(startVal, endVal, axis, nFeatures)
    if isempty(axis)
        startIdx = startVal;
        endIdx = endVal;
        if endIdx ~= -1 && startIdx >= endIdx
            error('patworks:scale:InvalidBand', ...
                'Start must precede the exclusive End boundary.');
        end
        if endIdx == -1
            endIdx = nFeatures;
        end
    else
        if numel(axis) ~= nFeatures
            error('patworks:scale:AxisSize', ...
                'XAxis must contain one value per spectral variable.');
        end
        [~, startIdx] = min(abs(axis - startVal));
        [~, endIdx] = min(abs(axis - endVal));
        if startIdx >= endIdx
            error('patworks:scale:InvalidBand', ...
                'The mapped start must precede the mapped end.');
        end
    end
end
