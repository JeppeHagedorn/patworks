classdef FractionalShift < patworks.augmentation.Augmenter
    %FractionalShift - Shift each spectrum by a random fraction of variables
    %   OBJ = patworks.augmentation.FractionalShift(Shift=S) resamples each
    %   spectrum with a cubic spline at positions moved by a shift drawn
    %   uniformly from [-S,S) variables, and fills the ends. New shifts are
    %   drawn at every transform. A positive shift moves the bands towards
    %   higher variable numbers, as in IndexShift. Use it to make
    %   a model tolerant of small axis shifts; use IndexShift for whole-variable
    %   shifts.
    %
    %   Options:
    %       Shift       - largest shift, in variables (default 0)
    %       MinShift    - smallest shift magnitude (default []: none); with it the
    %                     magnitude is drawn from [MinShift,Shift) and the sign at random
    %       PaddingMode - how the ends are filled: "linear" (default; line fitted to
    %                     the last 5 values), "zeros", "constant", "extend" or
    %                     "mirror" (the spectrum reflected about its end variable)
    %       PadValue    - value used by "constant" (default 0)
    %       Seed        - integer seed for a reproducible stream (default []: the
    %                     shared stream, see seedGlobalRandomState)
    %
    %   Notes:
    %       Only positions moved outside the spectrum are padded; a zero shift
    %       returns the spectrum unchanged. Up to 0.18 the last variable was
    %       always padded and positive shifts moved bands the other way, so
    %       seeded results differ from those versions.
    %       RandomState= is a deprecated alias of Seed= (warns once per session).
    %
    %   Example:
    %       d = patworks.datasets.load("beer");
    %       cal = d.role("calibration");
    %       shifted = fitTransform(patworks.augmentation.FractionalShift(Shift=1.5, Seed=1), cal);
    %       patworks.plot.spectra(shifted);
    %
    %   See also IndexShift, GaussianBroadening, Augmenter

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
                options.Seed {patworks.augmentation.internal.mustBeRandomState} = []
                options.RandomState {patworks.augmentation.internal.mustBeRandomState}   % deprecated alias of Seed
            end
            options = patworks.internal.deprecatedOption(options, "RandomState", "Seed", "patworks.augmentation.FractionalShift", []);
            if ~isempty(options.MinShift) && ...
                    (~isscalar(options.MinShift) || options.MinShift > options.Shift)
                error('patworks:augmentation:InvalidMinimumShift', ...
                    'MinShift must be empty or a scalar no greater than Shift.');
            end
            obj.Shift = double(options.Shift);
            obj.MinShift = double(options.MinShift);
            obj.PaddingMode = string(options.PaddingMode);
            obj.PadValue = double(options.PadValue);
            obj.Seed = options.Seed;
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
                    direction = obj.Stream.choice([-1,1]);
                    shift = direction*magnitude;
                end
                Y(row,:) = patworks.augmentation.internal.fractionalShiftRow( ...
                    X(row,:),shift,obj.PaddingMode,obj.PadValue);
            end
        end
    end
end
