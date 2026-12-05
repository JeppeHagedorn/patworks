classdef IndexShift < patworks.augmentation.Augmenter
    %IndexShift - Shift spectra by random integer index offsets
    %   OBJ = IndexShift() creates zero index shifts with linear padding.
    %
    %   OBJ = IndexShift(Shift=S,PaddingMode=P,PadValue=V) draws one integer
    %   per row from the inclusive interval [-S,S]. Positive shifts move data
    %   right. P is "linear", "zeros", "constant", "wrap", "extend", or
    %   "mirror". Constant mode replaces all values within 1e-10 of zero,
    %   including original interior zeros, following the upstream behavior.
    %
    %   OBJ = IndexShift(...,RandomState=R) uses an integer seed, native
    %   RandomState handle, or shared stream when empty. Transforms advance it.
    %   The source mirror rule fails for a sampled zero shift and for some
    %   shifts as large as the spectrum; the same cases raise errors here.
    %
    %   IndexShift functions:
    %       fit            - Initialize or reuse the configured stream
    %       transform      - Draw shifts and apply endpoint padding
    %       fitTransform   - Fit and augment calibration spectra
    %       getRandomState - Export the advancing stream's numeric state
    %
    %   IndexShift properties:
    %       Shift         - Maximum absolute integer shift
    %       PaddingMode   - Strategy for endpoint values
    %       PadValue      - Value used by constant padding
    %       RandomState   - Integer seed, shared stream, or empty
    %       IsFitted      - Whether fit has completed
    %       NumFeaturesIn - Number of spectral variables during fitting
    %
    %   See also FractionalShift, GaussianBroadening, seedGlobalRandomState

    properties (SetAccess = private)
        Shift = 0 % Maximum absolute integer shift
        PaddingMode = "linear" % Strategy for endpoint values
        PadValue = 0 % Value used by constant padding
    end

    methods
        function obj = IndexShift(options)
            arguments
                options.Shift (1,1) {mustBeNumeric,mustBeReal,mustBeFinite,mustBeInteger,mustBeNonnegative} = 0
                options.PaddingMode {mustBeTextScalar,mustBeMember(options.PaddingMode,["linear","zeros","constant","wrap","extend","mirror"])} = "linear"
                options.PadValue (1,1) {mustBeNumeric,mustBeReal,mustBeFinite} = 0
                options.RandomState {patworks.augmentation.internal.mustBeRandomState} = []
            end
            obj.Shift = double(options.Shift);
            obj.PaddingMode = string(options.PaddingMode);
            obj.PadValue = double(options.PadValue);
            obj.RandomState = options.RandomState;
        end
    end

    methods (Access = protected)
        function Y = transformCore(obj,X)
            Y = zeros(size(X));
            for row = 1:size(X,1)
                shift = obj.Stream.randint(-obj.Shift,obj.Shift+1);
                Y(row,:) = patworks.augmentation.internal.indexShiftRow( ...
                    X(row,:),shift,obj.PaddingMode,obj.PadValue);
            end
        end
    end
end
