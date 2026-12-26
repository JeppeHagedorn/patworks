classdef BandNormalizer < patworks.Transformer
    %BandNormalizer - Divide each spectrum by the mean or area of one band
    %   OBJ = patworks.preprocessing.BandNormalizer(Start=A, End=B) divides
    %   each spectrum by its mean intensity (or integrated area) over one band,
    %   for example an internal-standard peak. Use it when you know a band
    %   whose true intensity is constant; prefer PeakNormalizer for a single
    %   point and VectorNormalizer or SNV when there is no such band.
    %
    %   Options:
    %       Start, End         - band limits. Defaults: the whole spectrum
    %                            (first through last variable). Axis values:
    %                            every variable in [min(A,B), max(A,B)], End
    %                            included, either axis direction. Indices:
    %                            End is exclusive and End=-1 stops before the
    %                            last variable (as in RangeSelector)
    %       PositionUnits              - how Start and End are read: "auto" (default)
    %                            axis values when an axis is available, else
    %                            1-based variable indices; "index" indices;
    %                            "axis" axis values (error when there is no axis)
    %       Axis               - axis values, one per variable (default none: the
    %                            axis of the data at fit, from SpectralData or a
    %                            Pipeline's metadata); Aggregation="area" needs
    %                            an axis, and integrates over it also when
    %                            Start and End are indices
    %       Aggregation        - "mean" (default) or "area" (trapezoidal integral)
    %       BaselineCorrection - subtract the straight line between the band
    %                            ends before aggregating (default false)
    %
    %   Properties:
    %       Indices    - variables of the fitted band
    %       FittedAxis - axis used at fit: Axis, else the data's axis when the
    %                    limits were axis values or Aggregation="area"; empty
    %                    otherwise
    %
    %   Notes:
    %       On SpectralData, Start and End are axis values; pass PositionUnits="index"
    %       to give variable indices.
    %       A band factor that is zero up to round-off relative to the
    %       spectrum (|f| <= p*eps(max|x|), times the band width for areas)
    %       leaves that spectrum unscaled, with a warning; small but genuine
    %       factors (e.g. derivative spectra around 1e-5) are used as they are.
    %       Areas are integrated over increasing axis values, so a descending
    %       axis does not flip the sign. An axis value more than half a step
    %       outside the axis raises patworks:preprocessing:OutsideAxis.
    %       XAxis (option and property) is a deprecated alias of Axis.
    %
    %   Example:
    %       d = patworks.datasets.load("beer");
    %       cal = d.role("calibration");
    %       step = patworks.preprocessing.BandNormalizer(Start=1150, End=1250);
    %       patworks.plot.spectra(transform(fit(step, cal), cal));
    %
    %   See also PeakNormalizer, VectorNormalizer, normalizationReport

    properties (SetAccess = private)
        Start = []
        End = []
        PositionUnits (1,1) string = "auto"
        Axis = []
        Aggregation = "mean"
        BaselineCorrection = false
        StartIndex = []
        EndIndex = []
        Indices = []
        FittedAxis = []
    end

    methods
        function obj = BandNormalizer(options)
            arguments
                options.Start {mustBeNumeric, mustBeReal, mustBeFinite} = []
                options.End {mustBeNumeric, mustBeReal, mustBeFinite} = []
                options.PositionUnits {mustBeTextScalar, mustBeMember(options.PositionUnits, ["auto","index","axis"])} = "auto"
                options.Axis {mustBeNumeric, mustBeReal, mustBeFinite} = []
                options.XAxis {mustBeNumeric, mustBeReal, mustBeFinite}   % deprecated alias of Axis
                options.Aggregation {mustBeTextScalar, mustBeMember(options.Aggregation, ["mean", "area"])} = "mean"
                options.BaselineCorrection (1,1) {mustBeA(options.BaselineCorrection, 'logical')} = false
            end
            options = patworks.internal.deprecatedOption(options, "XAxis", "Axis", "patworks.preprocessing.BandNormalizer", []);
            if ~isempty(options.Axis) && ~isvector(options.Axis)
                error('patworks:preprocessing:AxisSize', 'Axis must be a vector.');
            end
            if ~isempty(options.Start) && ~isscalar(options.Start)
                error('patworks:preprocessing:InvalidBand', 'Start must be scalar.');
            end
            if ~isempty(options.End) && ~isscalar(options.End)
                error('patworks:preprocessing:InvalidBand', 'End must be scalar.');
            end
            obj.Axis = double(options.Axis(:).');
            obj.Start = double(options.Start);
            obj.End = double(options.End);
            obj.PositionUnits = string(options.PositionUnits);
            obj.Aggregation = string(options.Aggregation);
            obj.BaselineCorrection = options.BaselineCorrection;
        end
    end

    methods (Access = protected)
        function obj = fitWithContextCore(obj, X, ~, metadata)
            nFeatures = size(X, 2);
            [coordinates, useAxis] = patworks.preprocessing.internal.resolvePositionAxis( ...
                obj.PositionUnits, obj.Axis, metadata, nFeatures, "patworks:preprocessing:AxisSize", ...
                [obj.Start(:); obj.End(:)]);
            if obj.Aggregation == "area" && isempty(coordinates)
                % Index limits: the axis of the data is still the
                % integration variable. useAxis stays false.
                coordinates = dataAxis(metadata, nFeatures);
                if isempty(coordinates)
                    error('patworks:preprocessing:AreaRequiresAxis', ...
                        ['Area aggregation needs an axis: give Axis, or fit on ' ...
                        'data that carries one.']);
                end
            end
            obj.FittedAxis = coordinates;
            if useAxis
                % Inclusive value interval, either order, either axis direction.
                obj.Indices = patworks.preprocessing.internal.axisInterval( ...
                    coordinates, obj.Start, obj.End, "patworks:preprocessing:InvalidBand");
                obj.StartIndex = obj.Indices(1);
                obj.EndIndex = obj.Indices(end) + 1;
            else
                [obj.StartIndex, obj.EndIndex] = resolveBandBounds( ...
                    obj.Start, obj.End, nFeatures);
                obj.Indices = obj.StartIndex:min(nFeatures, obj.EndIndex - 1);
                if isempty(obj.Indices)
                    error('patworks:preprocessing:InvalidBand', ...
                        'The band (Start=%d) holds no variable of a %d-variable spectrum.', ...
                        obj.StartIndex, nFeatures);
                end
            end
        end

        function Y = transformCore(obj, X)
            Y = obj.normalizeRows(X);
        end
    end

    methods (Hidden)
        function [Y, d] = normalizeRows(obj, X)
            band = X(:, obj.Indices);
            coordinates = [];
            if ~isempty(obj.FittedAxis)
                coordinates = obj.FittedAxis(obj.Indices);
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
                    error('patworks:preprocessing:EmptyBand', ...
                        'Baseline correction requires a nonempty band.');
                end
                if isempty(coordinates) || coordinates(end) == coordinates(1)
                    fraction = linspace(0, 1, numel(obj.Indices));
                else
                    fraction = (coordinates - coordinates(1)) ./ (coordinates(end) - coordinates(1));
                end
                band = band - (band(:, 1) + (band(:, end) - band(:, 1)) .* fraction);
            end

            span = 1;
            if obj.Aggregation == "mean"
                factor = mean(band, 2);
            else
                factor = trapz(coordinates, band, 2);
                if numel(coordinates) > 1
                    % A descending (wavenumber) axis gives a negative trapz:
                    % integrate over increasing axis values instead.
                    span = coordinates(end) - coordinates(1);
                    factor = factor * sign(span);
                end
            end

            zero = patworks.preprocessing.internal.nearZeroFactor(factor, X, span);
            raw = factor;
            if any(zero) && nargout < 2
                warning('patworks:preprocessing:ZeroBandFactor', ...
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

    properties (Dependent, Hidden, SetAccess = private)
        XAxis % deprecated: use Axis
    end

    methods
        function value = get.XAxis(obj)
            value = obj.Axis;
        end

        function obj = set.XAxis(obj, value)
            % Lets objects saved before the rename load their value.
            obj.Axis = value;
        end
    end
end

function coordinates = dataAxis(metadata, nFeatures)
    % The axis in the metadata, as a row; empty unless it holds one finite
    % real value per variable.
    coordinates = zeros(1, 0);
    if isfield(metadata, 'XAxis')
        value = metadata.XAxis;
        if isnumeric(value) && isreal(value) && isvector(value) && ...
                numel(value) == nFeatures && all(isfinite(value))
            coordinates = reshape(double(value), 1, []);
        end
    end
end

function [startIdx, endIdx] = resolveBandBounds(startVal, endVal, nFeatures)
    % Index units. Defaults (empty) mean the whole spectrum. endIdx is
    % exclusive; End=-1 stops before the last variable.
    if isempty(startVal)
        startIdx = 1;
    else
        if startVal < 1 || fix(startVal) ~= startVal
            error('patworks:preprocessing:InvalidBand', ...
                'Use positive integer indices, or End=-1.');
        end
        startIdx = startVal;
    end
    if isempty(endVal)
        endIdx = nFeatures + 1;
    elseif endVal == -1
        endIdx = nFeatures;
    else
        if endVal < 1 || fix(endVal) ~= endVal
            error('patworks:preprocessing:InvalidBand', ...
                'Use positive integer indices, or End=-1.');
        end
        endIdx = endVal;
        if startIdx >= endIdx
            error('patworks:preprocessing:InvalidBand', ...
                'Start must precede the exclusive End boundary.');
        end
    end
end
