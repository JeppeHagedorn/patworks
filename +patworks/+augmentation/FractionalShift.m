classdef FractionalShift < patworks.augmentation.Augmenter
    %FractionalShift - Shift spectra using random not-a-knot cubic splines
    %   OBJ = FractionalShift() creates zero shifts with linear padding.
    %
    %   OBJ = FractionalShift(Shift=S,MinShift=M,PaddingMode=P,PadValue=V)
    %   draws shifts uniformly from [-S,S) when M is empty. Otherwise it
    %   draws a magnitude from [M,S) followed by an independent random sign.
    %   Positive shifts evaluate at increasing indices and move data left.
    %
    %   P is "linear", "zeros", "constant", "extend", or "mirror".
    %   The upstream endpoint mask includes the final original coordinate;
    %   zero shifts can therefore replace the final sample. Linear padding
    %   uses integer regression extrapolation, not fractional coordinates.
    %
    %   OBJ = FractionalShift(...,RandomState=R) uses an integer seed, native
    %   RandomState handle, or shared stream when empty. Transforms advance it.
    %
    %   FractionalShift functions:
    %       fit            - Initialize or reuse the configured stream
    %       transform      - Draw shifts and apply spline and padding rules
    %       fitTransform   - Fit and augment calibration spectra
    %       getRandomState - Export the advancing stream's numeric state
    %
    %   FractionalShift properties:
    %       Shift         - Maximum absolute random shift
    %       MinShift      - Optional minimum absolute shift
    %       PaddingMode   - Strategy for endpoint values
    %       PadValue      - Value used by constant padding
    %       RandomState   - Integer seed, shared stream, or empty
    %       IsFitted      - Whether fit has completed
    %       NumFeaturesIn - Number of spectral variables during fitting
    %
    %   See also IndexShift, GaussianBroadening, seedGlobalRandomState

    properties (SetAccess = private)
        Shift = 0 % Maximum absolute random shift
        MinShift = [] % Optional minimum absolute shift
        PaddingMode = "linear" % Strategy for endpoint values
        PadValue = 0 % Value used by constant padding
    end

    methods
        function obj = FractionalShift(options)
            arguments
                options.Shift (1,1) {mustBeNumeric,mustBeReal,mustBeFinite,mustBeNonnegative} = 0
                options.MinShift {mustBeNumeric,mustBeReal,mustBeFinite,mustBeNonnegative} = []
                options.PaddingMode {mustBeTextScalar,mustBeMember(options.PaddingMode,["linear","zeros","constant","extend","mirror"])} = "linear"
                options.PadValue (1,1) {mustBeNumeric,mustBeReal,mustBeFinite} = 0
                options.RandomState {patworks.augmentation.internal.mustBeRandomState} = []
            end
            if ~isempty(options.MinShift) && ...
                    (~isscalar(options.MinShift) || options.MinShift > options.Shift)
                error('patworks:augmentation:InvalidMinimumShift', ...
                    'MinShift must be empty or a scalar no greater than Shift.');
            end
            obj.Shift = double(options.Shift);
            obj.MinShift = double(options.MinShift);
            obj.PaddingMode = string(options.PaddingMode);
            obj.PadValue = double(options.PadValue);
            obj.RandomState = options.RandomState;
        end
    end

    methods (Access = protected)
        function Y = transformCore(obj,X)
            Y = zeros(size(X));
            for row = 1:size(X,1)
                if isempty(obj.MinShift)
                    shift = obj.Stream.uniform(-obj.Shift,obj.Shift);
                else
                    magnitude = obj.Stream.uniform(obj.MinShift,obj.Shift);
                    sign = obj.Stream.choice([-1,1]);
                    shift = sign*magnitude;
                end
                Y(row,:) = patworks.augmentation.internal.fractionalShiftRow( ...
                    X(row,:),shift,obj.PaddingMode,obj.PadValue);
            end
        end
    end
end
