classdef XAxisInterpolator < patworks.Transformer
    %XAxisInterpolator - Resample spectra onto a common axis grid
    %   OBJ = patworks.adaptation.XAxisInterpolator(CommonXAxis=GRID) creates a
    %   step that resamples every spectrum onto GRID. transform(FITTED,X,Metadata=M)
    %   reads the current axis from M.XAxis (or from a SpectralData X), either
    %   one axis for all rows or one row of axis values per spectrum. Use it to
    %   put spectra from two instruments, or with irregular axes, on the same
    %   variables before transfer or modelling; use SpectralRegistration to
    %   correct a shift, and patworks.preprocessing.RangeSelector to cut a range.
    %
    %   Options:
    %       CommonXAxis - output axis, at least two strictly increasing or strictly
    %                     decreasing values (required); output columns follow
    %                     its order
    %       Method      - "cubic" (default; not-a-knot spline), "pchip" (no
    %                     overshoot near sharp bands) or "linear"
    %       Left, Right - value below the lowest / above the highest input axis
    %                     value (default NaN; [] repeats the spectrum's value at
    %                     that end of the axis)
    %       NJobs       - "auto" (default: serial, except parallel row chunks for
    %                     at least 500 spectra with one axis per spectrum when
    %                     Parallel Computing Toolbox is available), 1 or [] for
    %                     serial, or a worker count (negative counts back from
    %                     the CPU count)
    %
    %   Properties:
    %       CommonXAxis, Method, Left, Right, NJobs - the settings
    %       NumFeaturesOut - number of grid points
    %
    %   Notes:
    %       fit learns nothing from the spectra, and transform accepts
    %       spectra of any length (also inside a Pipeline that starts with
    %       this step): the width is checked against Metadata.XAxis, not
    %       against the fit data. Up to 0.20 a fitted step rejected spectra
    %       with a different number of points. Each input axis must be
    %       strictly monotonic: descending (wavenumber) axes are sorted
    %       internally, so no flipping is needed.
    %       A shared axis is one vectorized call and is never sent to a pool
    %       with NJobs="auto"; no pool is started for small transforms.
    %       A SpectralData input returns SpectralData on GRID; output variables
    %       are named x_<value>.
    %
    %   Example:
    %       d = patworks.datasets.load("beer");
    %       cal = d.role("calibration");
    %       step = patworks.adaptation.XAxisInterpolator(CommonXAxis=500:5:2200, Method="pchip", NJobs=1);
    %       patworks.plot.spectra(fitTransform(step, cal));
    %
    %   See also SpectralRegistration, PiecewiseSpectralRegistration,
    %   patworks.preprocessing.RangeSelector

    properties (SetAccess = private)
        CommonXAxis = [] % Output coordinate vector
        Method = "cubic" % Interpolation method
        Left = NaN % Left fill, or empty for the first intensity
        Right = NaN % Right fill, or empty for the last intensity
        NJobs = "auto"
    end

    methods
        function obj = XAxisInterpolator(options)
            arguments
                options.CommonXAxis {mustBeNumeric, mustBeReal, mustBeFinite} = []
                options.Method {mustBeTextScalar, ...
                    mustBeMember(options.Method, ["linear", "cubic", "pchip"])} = "cubic"
                options.Left {mustBeNumeric, mustBeReal} = NaN
                options.Right {mustBeNumeric, mustBeReal} = NaN
                options.NJobs {patworks.internal.mustBeParallelJobs} = "auto"
            end
            if ~(isempty(options.Left) || isscalar(options.Left)) || ...
                    ~(isempty(options.Right) || isscalar(options.Right))
                error('patworks:adaptation:InvalidFill', ...
                    'Left and Right must be numeric scalars or empty.');
            end
            obj.CommonXAxis = double(options.CommonXAxis);
            obj.Method = string(options.Method);
            obj.Left = double(options.Left);
            obj.Right = double(options.Right);
            obj.NJobs = options.NJobs;
        end

        function metadata = transformMetadata(obj, metadata)
            %transformMetadata - Set the common output axis and feature names
            %   M = transformMetadata(OBJ,M) replaces XAxis and FeatureNames
            %   with the fitted output coordinates and their generated names.
            arguments
                obj (1,1) patworks.adaptation.XAxisInterpolator
                metadata (1,1) {mustBeA(metadata, 'struct')}
            end
            obj.requireFitted();
            metadata.XAxis = obj.CommonXAxis;
            metadata.FeatureNames = obj.getFeatureNamesOut();
        end

        function names = getFeatureNamesOut(obj, inputFeatures)
            %getFeatureNamesOut - Name output variables by common coordinates
            %   NAMES = getFeatureNamesOut(OBJ) returns names using x_%g
            %   formatting, matching the upstream coordinate labels.
            %   Optional INPUTFEATURES is ignored, matching the source.
            arguments
                obj
                inputFeatures = [] %#ok<INUSA>
            end
            obj.requireFitted();
            names = compose("x_%g", obj.CommonXAxis);
        end
    end

    methods (Hidden)
        function tf = acceptsAnyInputWidth(~)
            %acceptsAnyInputWidth - Spectra of any length can be resampled
            %   The input width is set by Metadata.XAxis at transform, which
            %   must have one value per column of X; it need not match the
            %   width of the fit data (another instrument's grid).
            tf = true;
        end
    end

    methods (Access = protected)
        function obj = fitCore(obj, ~)
            steps = diff(obj.CommonXAxis(:));
            if ~isvector(obj.CommonXAxis) || numel(obj.CommonXAxis) < 2 || ...
                    ~(all(steps > 0) || all(steps < 0))
                error('patworks:adaptation:InvalidAxis', ...
                    'CommonXAxis needs at least two strictly monotonic coordinates.');
            end
            obj.CommonXAxis = obj.CommonXAxis(:).';
            obj.NumFeaturesOut = numel(obj.CommonXAxis);
        end

        function Y = transformCore(obj, X)
            Y = obj.transformWithContextCore(X, struct());
        end

        function Y = transformWithContextCore(obj, X, metadata)
            if ~isfield(metadata, 'XAxis') || isempty(metadata.XAxis)
                error('patworks:adaptation:MissingAxis', ...
                    'Metadata.XAxis is required for spectral interpolation.');
            end
            coordinates = patworks.internal.matrix(metadata.XAxis);
            if isvector(coordinates) && numel(coordinates) == size(X, 2)
                coordinates = coordinates(:).';
                shared = true;
            elseif isequal(size(coordinates), size(X))
                shared = false;
            else
                error('patworks:adaptation:AxisSize', ...
                    'XAxis must be a spectral vector or a matrix the same size as X.');
            end
            % Descending axes (wavenumbers): sort each spectrum's axis and
            % values ascending; the output follows CommonXAxis.
            steps = diff(coordinates, 1, 2);
            descending = all(steps < 0, 2);
            if any(~(all(steps > 0, 2) | descending))
                error('patworks:adaptation:InvalidAxis', ...
                    'XAxis must be strictly monotonic along each spectrum.');
            end
            if shared && descending
                coordinates = fliplr(coordinates);
                X = fliplr(X);
            elseif ~shared && any(descending)
                coordinates(descending, :) = fliplr(coordinates(descending, :));
                X(descending, :) = fliplr(X(descending, :));
            end
            if usePool(obj.NJobs, shared, size(X, 1))
                Y = patworks.internal.parallelRows(size(X,1),obj.NJobs, ...
                    @(first,last) obj.interpolateBlock( ...
                    X(first:last,:),coordinates,shared,first,last));
            elseif shared
                Y = interpolateRows(obj, coordinates, X);
            else
                Y = zeros(size(X, 1), obj.NumFeaturesOut);
                for rowIndex = 1:size(X, 1)
                    Y(rowIndex, :) = interpolateRows( ...
                        obj, coordinates(rowIndex, :), X(rowIndex, :));
                end
            end
        end
    end

    methods (Access = private)
        function Y = interpolateBlock(obj,X,coordinates,shared,first,last)
            if shared
                Y = obj.interpolateRows(coordinates,X);
            else
                coordinates = coordinates(first:last,:);
                Y = zeros(size(X,1),obj.NumFeaturesOut);
                for rowIndex = 1:size(X,1)
                    Y(rowIndex,:) = obj.interpolateRows( ...
                        coordinates(rowIndex,:),X(rowIndex,:));
                end
            end
        end

        function Y = interpolateRows(obj, coordinates, X)
            %interpolateRows - Resample rows sharing an ascending axis and apply fills
            outputAxis = obj.CommonXAxis;
            if isscalar(coordinates) && obj.Method == "linear"
                Y = repmat(X(:, 1), 1, obj.NumFeaturesOut);
            else
                switch obj.Method
                    case "linear"
                        Y = interp1(coordinates, X.', outputAxis.', 'linear').';
                    case "cubic"
                        Y = spline(coordinates, X, outputAxis);
                    case "pchip"
                        Y = pchip(coordinates, X, outputAxis);
                end
            end
            before = outputAxis < coordinates(1);
            after = outputAxis > coordinates(end);
            if isempty(obj.Left)
                Y(:, before) = repmat(X(:, 1), 1, nnz(before));
            else
                Y(:, before) = obj.Left;
            end
            if isempty(obj.Right)
                Y(:, after) = repmat(X(:, end), 1, nnz(after));
            else
                Y(:, after) = obj.Right;
            end
        end

        function requireFitted(obj)
            if ~obj.IsFitted
                error('patworks:estimator:NotFitted', ...
                    'Fit the interpolator before requesting output metadata.');
            end
        end
    end
end

function parallel = usePool(jobs, shared, rows)
    % NJobs="auto" stays serial for a shared axis (one vectorized call) and
    % for fewer than 500 spectra, so small transforms never start a pool.
    % An explicit worker count is honoured.
    if isempty(jobs) || (isnumeric(jobs) && jobs == 1)
        parallel = false;
    elseif isnumeric(jobs)
        parallel = true;
    else
        parallel = ~shared && rows >= 500;
    end
end
