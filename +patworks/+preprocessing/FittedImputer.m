classdef FittedImputer < patworks.Transformer
    %FittedImputer - Fill missing values from calibration statistics or by interpolation
    %   OBJ = patworks.preprocessing.FittedImputer(Strategy=S) learns one fill
    %   value per variable from the calibration data, ignoring NaN, and
    %   replaces the NaN entries of new data with it. Use it as the first
    %   Pipeline step when some variables have gaps, so the fill values are
    %   learned inside each training fold. Strategy="interpolate" instead
    %   fills each gap within its own spectrum, by linear interpolation along
    %   the spectral axis; it learns nothing from the calibration data.
    %
    %   Options:
    %       Strategy   - "mean" (default), "median", "constant" (FillValue) or
    %                    "interpolate" (linear along the axis within each row;
    %                    gaps at either end take the nearest observed value)
    %       FillValue  - the constant fill value (default 0)
    %       AllMissing - a variable with no calibration values: "error" (default)
    %                    or "constant" (fill it with FillValue); with
    %                    "interpolate" it applies to a row with no values
    %
    %   Properties:
    %       Statistics     - fill value of each variable ([] for "interpolate")
    %       MissingCounts  - NaN count of each variable in the calibration data
    %       AllMissingMask - variables with no calibration values
    %       Axis           - spectral axis seen at fit ([] when none was given)
    %   fit and transform accept Metadata=M like other steps. Only
    %   "interpolate" uses it: the axis is Metadata.XAxis (or the axis of a
    %   SpectralData) at transform, else the axis seen at fit, else the
    %   variable index 1..p.
    %
    %   Notes:
    %       As the first step of a Pipeline it lets the Pipeline fit,
    %       predict and cross-validate data with NaN (crossValidate refits
    %       it on each training fold).
    %       "interpolate" fills a row from that row only, so it cannot leak
    %       information between samples; it suits spectra with a few missing
    %       or removed channels (spikes, detector gaps). Variables must be in
    %       axis order for the interpolation to be meaningful; the axis may be
    %       increasing or decreasing and unevenly spaced.
    %
    %   Example:
    %       X = magic(5);
    %       X(2, 3) = NaN;
    %       fitted = fit(patworks.preprocessing.FittedImputer(Strategy="median"), X);
    %       disp(transform(fitted, X))
    %       row = [1 NaN 3 NaN NaN 6];
    %       step = fit(patworks.preprocessing.FittedImputer(Strategy="interpolate"), row);
    %       disp(transform(step, row))          % 1 2 3 4 5 6
    %
    %   See also patworks.preprocessing.PCAImputer,
    %       patworks.modelSelection.imputedCrossValidate, patworks.Pipeline

    properties (SetAccess = private)
        Strategy = "mean"
        AllMissing = "error"
        FillValue = 0
        Statistics = []
        MissingCounts = []
        AllMissingMask = []
        Axis = []
    end

    methods
        function obj = FittedImputer(options)
            arguments
                options.Strategy {mustBeTextScalar, mustBeMember(options.Strategy, ["mean", "median", "constant", "interpolate"])} = "mean"
                options.AllMissing {mustBeTextScalar, mustBeMember(options.AllMissing, ["error", "constant"])} = "error"
                options.FillValue (1,1) {mustBeNumeric, mustBeReal, mustBeFinite} = 0
            end
            obj.Strategy = string(options.Strategy);
            obj.AllMissing = string(options.AllMissing);
            obj.FillValue = double(options.FillValue);
        end

        function obj = fit(obj, X, y, options)
            %fit - Learn one replacement value per calibration variable
            arguments
                obj
                X
                y = [] %#ok<INUSA>
                options.Metadata (1,1) {mustBeA(options.Metadata, 'struct')} = struct()
            end
            [X, ~, metadata] = patworks.internal.unwrapData(X, [], options.Metadata);
            X = patworks.preprocessing.internal.missingMatrix(X);
            nFeatures = size(X, 2);
            obj.IsFitted = false;
            obj.NumFeaturesIn = nFeatures;
            obj.NumFeaturesOut = nFeatures;
            obj.MissingCounts = sum(isnan(X), 1);
            obj.AllMissingMask = (obj.MissingCounts == size(X, 1));
            obj.Axis = [];

            if obj.Strategy == "interpolate"
                % Nothing is learned from the values; only the axis is kept.
                obj.Statistics = [];
                obj.Axis = interpolationAxis(metadata, nFeatures, []);
            elseif obj.Strategy == "constant"
                obj.Statistics = repmat(obj.FillValue, 1, nFeatures);
            else
                if any(obj.AllMissingMask) && obj.AllMissing == "error"
                    error('patworks:preprocessing:AllMissingColumn', ...
                        'An entirely missing calibration variable needs an explicit constant fallback.');
                end
                if obj.Strategy == "mean"
                    obj.Statistics = mean(X, 1, 'omitnan');
                else
                    obj.Statistics = median(X, 1, 'omitnan');
                end
                obj.Statistics(obj.AllMissingMask) = obj.FillValue;
            end
            obj.IsFitted = true;
        end

        function Y = transform(obj, X, options)
            %transform - Fill missing entries without relearning statistics
            arguments
                obj
                X
                options.Metadata (1,1) {mustBeA(options.Metadata, 'struct')} = struct()
            end
            [X, ~, metadata, source] = patworks.internal.unwrapData(X, [], options.Metadata);
            if ~obj.IsFitted
                error('patworks:estimator:NotFitted', 'Fit the imputer first.');
            end
            X = patworks.preprocessing.internal.missingMatrix(X);
            if size(X, 2) ~= obj.NumFeaturesIn
                error('patworks:estimator:FeatureMismatch', ...
                    'Input width must match the calibrated imputer.');
            end
            if obj.Strategy == "interpolate"
                Y = obj.interpolateRows(X, interpolationAxis(metadata, size(X, 2), obj.Axis));
            else
                Y = obj.transformCore(X);
            end
            Y = patworks.internal.wrapOutput(Y, source, metadata);
        end

        function [Y, obj] = fitTransform(obj, X, y, options)
            %fitTransform - Learn replacements and return the completed data
            arguments
                obj
                X
                y = []
                options.Metadata (1,1) {mustBeA(options.Metadata, 'struct')} = struct()
            end
            obj = obj.fit(X, y, Metadata=options.Metadata);
            Y = obj.transform(X, Metadata=options.Metadata);
        end
    end

    methods (Hidden)
        function tf = acceptsMissingX(~)
            %acceptsMissingX - An imputer always fits on data with NaN
            tf = true;
        end
    end

    methods (Access = protected)
        function Y = transformCore(obj, X)
            if obj.Strategy == "interpolate"
                Y = obj.interpolateRows(X, obj.Axis);
                return
            end
            Y = X;
            [rows, columns] = find(isnan(Y));
            Y(sub2ind(size(Y), rows, columns)) = obj.Statistics(columns);
        end
    end

    methods (Access = private)
        function Y = interpolateRows(obj, X, positions)
            % Linear interpolation of each row's NaN entries along POSITIONS, with
            % the nearest observed value beyond the first/last observation.
            p = size(X, 2);
            if isempty(positions)
                positions = 1:p;
            end
            [positions, order] = sort(reshape(double(positions), 1, []));
            Y = X(:, order);
            gaps = isnan(Y);
            for row = find(any(gaps, 2)).'
                observed = ~gaps(row, :);
                count = nnz(observed);
                if count == 0
                    if obj.AllMissing == "constant"
                        Y(row, :) = obj.FillValue;
                        continue
                    end
                    error('patworks:preprocessing:AllMissingRow', ...
                        ['Row %d has no observed values to interpolate from; ' ...
                         'use AllMissing="constant" to fill it with FillValue.'], row);
                end
                if count == 1
                    Y(row, gaps(row, :)) = Y(row, observed);
                    continue
                end
                Y(row, gaps(row, :)) = interp1(positions(observed), Y(row, observed), ...
                    positions(gaps(row, :)), 'linear', 'extrap');
                first = find(observed, 1, 'first');
                last = find(observed, 1, 'last');
                Y(row, 1:first-1) = Y(row, first);
                Y(row, last+1:end) = Y(row, last);
            end
            Y(:, order) = Y;
        end
    end
end

function positions = interpolationAxis(metadata, p, fallback)
    % Axis of the interpolation: Metadata.XAxis when it fits, else FALLBACK.
    positions = fallback;
    if isfield(metadata, 'XAxis')
        candidate = metadata.XAxis;
        if isnumeric(candidate) && isvector(candidate) && numel(candidate) == p && ...
                all(isfinite(candidate)) && isreal(candidate)
            values = sort(double(candidate(:)));
            if all(diff(values) > 0)
                positions = reshape(double(candidate), 1, []);
            else
                error('patworks:preprocessing:InvalidAxis', ...
                    'Interpolation needs distinct XAxis values.');
            end
        end
    end
end
