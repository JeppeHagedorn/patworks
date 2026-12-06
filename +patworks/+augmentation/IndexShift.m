classdef IndexShift < patworks.augmentation.Augmenter
    %IndexShift - Shift each spectrum by a random whole number of variables
    %   OBJ = patworks.augmentation.IndexShift(Shift=S) moves each spectrum by an
    %   integer drawn from -S..S variables (positive moves the data towards
    %   higher variable numbers) and fills the vacated end. New shifts are
    %   drawn at every transform. Use it to make a model tolerant of small
    %   axis shifts; use FractionalShift for shifts of a fraction of a variable.
    %
    %   Options:
    %       Shift       - largest shift, in variables (default 0)
    %       PaddingMode - how the vacated end is filled: "linear" (default; line
    %                     fitted to the end values), "zeros", "constant",
    %                     "extend" (repeat the end value), "mirror" or "wrap"
    %                     (circular)
    %       PadValue    - value used by "constant" (default 0)
    %       Seed        - integer seed for a reproducible stream (default []: the
    %                     shared stream, see seedGlobalRandomState)
    %
    %   Notes:
    %       Only the vacated end is padded ("constant" no longer replaces
    %       genuine zeros inside the spectrum), and a zero shift returns the
    %       spectrum unchanged in every mode. "mirror" still errors
    %       (patworks:augmentation:InvalidMirrorShift) for a negative shift as
    %       long as the spectrum. Positive shifts move bands to higher variable
    %       numbers, as in FractionalShift.
    %       RandomState= is a deprecated alias of Seed= (warns once per session).
    %
    %   Example:
    %       d = patworks.datasets.load("beer");
    %       cal = d.role("calibration");
    %       shifted = fitTransform(patworks.augmentation.IndexShift(Shift=3, Seed=1), cal);
    %       patworks.plot.spectra(shifted);
    %
    %   See also FractionalShift, GaussianBroadening, Augmenter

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
                options.Seed {patworks.augmentation.internal.mustBeRandomState} = []
                options.RandomState {patworks.augmentation.internal.mustBeRandomState}   % deprecated alias of Seed
            end
            options = patworks.internal.deprecatedOption(options, "RandomState", "Seed", "patworks.augmentation.IndexShift", []);
            obj.Shift = double(options.Shift);
            obj.PaddingMode = string(options.PaddingMode);
            obj.PadValue = double(options.PadValue);
            obj.Seed = options.Seed;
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
