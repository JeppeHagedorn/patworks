classdef SpectralBandFeatures < patworks.Transformer
    %SpectralBandFeatures - Measure area, height and peak position of named bands
    %   OBJ = patworks.preprocessing.SpectralBandFeatures(Bands=W) turns each
    %   spectrum into a few numbers per band: its area, its maximum height and
    %   the axis position of the maximum, for each [low high] row of W in axis
    %   units. Use it when a model should use known band features instead of
    %   the whole spectrum, or to follow a peak over time.
    %
    %   The axis and its units come from SpectralData (or Metadata.XAxis and
    %   Metadata.XAxisUnits) and are required. transform returns a matrix with
    %   one column per band and measure, named "<band>_<measure>"
    %   (getFeatureNamesOut).
    %
    %   Options:
    %       Bands              - k-by-2 [low high] axis limits, one band per row
    %       BandNames          - k distinct names (default "Band1", "Band2", ...)
    %       Measures           - any of "area", "height" and "position" (default all)
    %       BaselineCorrection - subtract the straight line between the band
    %                            limits first (default true)
    %
    %   Properties:
    %       OutputNames, OutputUnits - names and units of the output columns
    %       InputAxis, AxisUnits     - axis learned at fit
    %   [Z, DETAILS] = extract(FITTED, X, Metadata=M) also returns
    %   DETAILS.PeakDefined and DETAILS.AtEdge (maximum at a band limit).
    %
    %   Notes:
    %       Values at the band limits are interpolated. "position" errors when
    %       a band has no single maximum; find such spectra with extract.
    %       The axis and units in transform must match those at fit.
    %
    %   Example:
    %       d = patworks.datasets.load("beer");
    %       cal = d.role("calibration");
    %       step = patworks.preprocessing.SpectralBandFeatures(Bands=[1150 1250; 1650 1750], Measures=["area" "height"]);
    %       fitted = fit(step, cal);
    %       Z = transform(fitted, cal);
    %       disp(array2table(Z(1:3, :), VariableNames=getFeatureNamesOut(fitted)))
    %
    %   See also BandNormalizer, RangeSelector, PeakNormalizer

    properties (SetAccess = private)
        Bands = []
        BandNames = strings(1, 0)
        Measures = ["area", "height", "position"]
        BaselineCorrection = true
        InputAxis = []
        AxisUnits = ""
        OutputNames = strings(1, 0)
        OutputUnits = strings(1, 0)
    end

    properties (Access = private)
        Schema
        Order = []
        BandIndices = {}
        BandAxes = {}
    end

    methods
        function obj = SpectralBandFeatures(options)
            arguments
                options.Bands (:,2) double {mustBeReal, mustBeFinite} = zeros(0, 2)
                options.BandNames string = strings(1, 0)
                options.Measures string {mustBeMember(options.Measures, ["area", "height", "position"])} = ["area", "height", "position"]
                options.BaselineCorrection (1,1) {mustBeA(options.BaselineCorrection, 'logical')} = true
            end
            nBands = size(options.Bands, 1);
            if nBands == 0 || any(options.Bands(:, 1) >= options.Bands(:, 2))
                error('patworks:preprocessing:BandWindows', ...
                    'Supply lower and upper coordinates for each band.');
            end
            names = options.BandNames;
            if isempty(names)
                names = "Band" + (1:nBands);
            end
            invalidNames = ~isvector(names) || numel(names) ~= nBands || ...
                any(ismissing(names) | strlength(strtrim(names)) == 0) || ...
                numel(unique(names)) ~= nBands;
            if invalidNames
                error('patworks:preprocessing:BandNames', ...
                    'Supply one distinct name per band.');
            end
            if isempty(options.Measures) || ~isvector(options.Measures) || ...
                    numel(unique(options.Measures)) ~= numel(options.Measures)
                error('patworks:preprocessing:BandMeasures', ...
                    'Choose one or more distinct measures.');
            end
            obj.Bands = options.Bands;
            obj.BandNames = reshape(names, 1, []);
            obj.Measures = reshape(options.Measures, 1, []);
            obj.BaselineCorrection = options.BaselineCorrection;
        end

        function [output, details] = extract(obj, X, options)
            %extract - Return named band features and peak diagnostics
            arguments
                obj
                X {mustBeNumeric, mustBeReal, mustBeFinite, mustBeNonempty}
                options.Metadata (1,1) struct = struct()
            end
            X = obj.validateTransformInput(X);
            [output, details] = obj.extractBands(X, options.Metadata, false);
        end

        function names = getFeatureNamesOut(obj, ~)
            %getFeatureNamesOut - Return the fitted band and measure names
            if ~obj.IsFitted
                error('patworks:estimator:NotFitted', 'Fit the band features first.');
            end
            names = obj.OutputNames;
        end

        function metadata = transformMetadata(obj, metadata)
            %transformMetadata - Replace spectral coordinates with named features
            if ~obj.IsFitted
                error('patworks:estimator:NotFitted', 'Fit the band features first.');
            end
            metadata = obj.Schema.transformMetadata(metadata);
            metadata = rmfield(metadata, {'XAxis', 'XAxisUnits'});
            metadata.FeatureNames = obj.OutputNames;
            if all(strlength(obj.OutputUnits) > 0)
                metadata.FeatureUnits = obj.OutputUnits;
            elseif isfield(metadata, 'FeatureUnits')
                metadata = rmfield(metadata, 'FeatureUnits');
            end
        end
    end

    methods (Access = protected)
        function obj = fitWithContextCore(obj, X, ~, metadata)
            [obj.Schema, obj.InputAxis, obj.AxisUnits] = ...
                patworks.internal.fitSpectralSchema(X, metadata);
            [sortedAxis, obj.Order] = sort(obj.InputAxis);
            measures = obj.Measures;
            nBands = numel(obj.BandNames);
            nMeasures = numel(measures);

            obj.NumFeaturesOut = nBands * nMeasures;
            obj.OutputNames = strings(1, obj.NumFeaturesOut);
            obj.OutputUnits = strings(1, obj.NumFeaturesOut);
            obj.BandAxes = cell(1, nBands);
            obj.BandIndices = cell(1, nBands);

            for k = 1:nBands
                [ix, bandAxis] = resolveBandSupport( ...
                    sortedAxis, obj.Bands(k, 1), obj.Bands(k, 2), obj.BandNames(k));
                obj.BandIndices{k} = ix;
                obj.BandAxes{k} = bandAxis;

                cols = (k - 1) * nMeasures + (1:nMeasures);
                obj.OutputNames(cols) = obj.BandNames(k) + "_" + measures;
                obj.OutputUnits(cols(measures == "position")) = obj.AxisUnits;
                if isfield(obj.Schema.Schema, 'FeatureUnits')
                    units = unique(obj.Schema.Schema.FeatureUnits(obj.Order(ix)));
                    if numel(units) ~= 1
                        error('patworks:preprocessing:BandUnits', ...
                            'All contributing channels in one band need common intensity units.');
                    end
                    obj.OutputUnits(cols(measures == "height")) = units;
                    obj.OutputUnits(cols(measures == "area")) = units + "*" + obj.AxisUnits;
                end
            end
        end

        function output = transformCore(obj, X)
            output = obj.transformWithContextCore(X, struct());
        end

        function output = transformWithContextCore(obj, X, metadata)
            output = obj.extractBands(X, metadata, true);
        end
    end

    methods (Access = private)
        function [output, details] = extractBands(obj, X, metadata, strict)
            obj.Schema.transformMetadata(metadata);
            nSamples = size(X, 1);
            nBands = numel(obj.BandNames);
            nMeasures = numel(obj.Measures);
            output = zeros(nSamples, obj.NumFeaturesOut);
            needDetails = nargout > 1;
            if needDetails
                details = struct('BandNames', obj.BandNames, ...
                    'PeakDefined', false(nSamples, nBands), 'AtEdge', false(nSamples, nBands), ...
                    'FeatureNames', obj.OutputNames, 'FeatureUnits', obj.OutputUnits);
            end

            hasArea = any(obj.Measures == "area");
            hasHeight = any(obj.Measures == "height");
            hasPosition = any(obj.Measures == "position");

            for k = 1:nBands
                axis = obj.BandAxes{k};
                channels = obj.Order(obj.BandIndices{k});
                values = interp1(obj.InputAxis(channels), X(:, channels).', axis(:), 'linear').';
                % Guard against ULP baseline-subtraction noise on flat intervals.
                peakTolerance = 8 * eps(max(abs(values), [], 2));
                if obj.BaselineCorrection
                    fraction = (axis - axis(1)) / (axis(end) - axis(1));
                    values = values - values(:, 1) - (values(:, end) - values(:, 1)) .* fraction;
                    values(:, [1, end]) = 0;
                end

                cols = (k - 1) * nMeasures + (1:nMeasures);
                if hasArea
                    output(:, cols(obj.Measures == "area")) = trapz(axis, values, 2);
                end
                height = max(values, [], 2);
                if hasHeight
                    output(:, cols(obj.Measures == "height")) = height;
                end
                if hasPosition || needDetails
                    [position, atEdge] = peakPosition(axis, values, height, peakTolerance);
                    if needDetails
                        details.PeakDefined(:, k) = isfinite(position);
                        details.AtEdge(:, k) = atEdge;
                    end
                    if hasPosition
                        if strict && any(isnan(position))
                            badRow = find(isnan(position), 1);
                            error('patworks:preprocessing:BandPeak', ...
                                'Row %d, band "%s" has no unique peak. Inspect with extract.', ...
                                badRow, obj.BandNames(k));
                        end
                        output(:, cols(obj.Measures == "position")) = position;
                    end
                end
            end
        end
    end
end

function [indices, bandAxis] = resolveBandSupport(sortedAxis, lo, hi, bandName)
    interior = sortedAxis(sortedAxis > lo & sortedAxis < hi);
    if lo < sortedAxis(1) || hi > sortedAxis(end) || isempty(interior)
        error('patworks:preprocessing:BandSupport', ...
            'Band "%s" needs both endpoints in range and at least one measured interior channel.', ...
            bandName);
    end
    first = find(sortedAxis <= lo, 1, 'last');
    last = find(sortedAxis >= hi, 1);
    indices = first:last;
    bandAxis = [lo, interior, hi];
end

function [position, atEdge] = peakPosition(axis, values, height, tolerance)
    % Contiguous plateaus resolve to their midpoint; separated maxima or flat bands yield NaN.
    maxima = (height - values) <= tolerance;
    [~, first] = max(maxima, [], 2);
    [~, fromEnd] = max(fliplr(maxima), [], 2);
    last = numel(axis) + 1 - fromEnd;
    defined = (sum(maxima, 2) == last - first + 1) & ~all(maxima, 2);
    position = (reshape(axis(first), [], 1) + reshape(axis(last), [], 1)) / 2;
    position(~defined) = NaN;
    atEdge = defined & (first == 1 | last == numel(axis));
end
