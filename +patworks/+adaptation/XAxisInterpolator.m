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
    %       CommonXAxis - output axis, at least two strictly increasing values (required)
    %       Method      - "cubic" (default; not-a-knot spline), "pchip" (no
    %                     overshoot near sharp bands) or "linear"
    %       Left, Right - value outside the input axis on each side (default NaN;
    %                     [] repeats the spectrum's first or last value)
    %       NJobs       - "auto" (default: parallel row chunks when Parallel
    %                     Computing Toolbox is available), 1 or [] for serial, or
    %                     a worker count (negative counts back from the CPU count)
    %
    %   Properties:
    %       CommonXAxis, Method, Left, Right, NJobs - the settings
    %       NumFeaturesOut - number of grid points
    %
    %   Notes:
    %       fit learns nothing from the spectra. The input axis must be strictly
    %       increasing; flip descending (wavenumber) axes first.
    %       NJobs="auto" starts a thread pool on first use when Parallel
    %       Computing Toolbox is installed, even for a few spectra; pass NJobs=1
    %       for small data.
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

    methods (Access = protected)
        function obj = fitCore(obj, ~)
            if ~isvector(obj.CommonXAxis) || numel(obj.CommonXAxis) < 2 || ...
                    any(diff(obj.CommonXAxis(:)) <= 0)
                error('patworks:adaptation:InvalidAxis', ...
                    'CommonXAxis needs at least two strictly increasing coordinates.');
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
            if any(diff(coordinates, 1, 2) <= 0, 'all')
                error('patworks:adaptation:InvalidAxis', ...
                    'XAxis must be strictly increasing along each spectrum.');
            end
            if ~isempty(obj.NJobs) && ~(isnumeric(obj.NJobs) && obj.NJobs==1)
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
            %interpolateRows - Resample rows sharing an axis and apply fills
            if isscalar(coordinates) && obj.Method == "linear"
                Y = repmat(X(:, 1), 1, obj.NumFeaturesOut);
            else
                switch obj.Method
                    case "linear"
                        Y = interp1(coordinates, X.', obj.CommonXAxis.', 'linear').';
                    case "cubic"
                        Y = spline(coordinates, X, obj.CommonXAxis);
                    case "pchip"
                        Y = pchip(coordinates, X, obj.CommonXAxis);
                end
            end
            before = obj.CommonXAxis < coordinates(1);
            after = obj.CommonXAxis > coordinates(end);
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
                error('patworks:NotFitted', ...
                    'Fit the interpolator before requesting output metadata.');
            end
        end
    end
end
