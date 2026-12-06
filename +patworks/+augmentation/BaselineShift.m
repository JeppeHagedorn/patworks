classdef BaselineShift < patworks.augmentation.Augmenter
    %BaselineShift - Add a random constant offset to each spectrum
    %   OBJ = patworks.augmentation.BaselineShift(Scale=S) adds one offset,
    %   drawn uniformly from [0,S), to all values of each spectrum, every time
    %   it transforms. Use it to make a model tolerant of baseline offsets; use
    %   ScatterShift for sloped or curved baselines and multiplicative scatter.
    %
    %   Options:
    %       Scale       - largest offset, in spectrum units (default 0: no change);
    %                     offsets are never negative
    %       Seed        - integer seed for a reproducible stream (default []: the
    %                     shared stream, see seedGlobalRandomState)
    %
    %   Notes:
    %       RandomState= is a deprecated alias of Seed= (warns once per session).
    %
    %   Example:
    %       d = patworks.datasets.load("beer");
    %       cal = d.role("calibration");
    %       shifted = fitTransform(patworks.augmentation.BaselineShift(Scale=0.2, Seed=1), cal);
    %       patworks.plot.spectra(shifted);
    %
    %   See also ScatterShift, SpectrumScale, AddNoise, Augmenter

    properties (SetAccess = private)
        Scale = 0 % Nonnegative upper bound for the random offset
    end

    methods
        function obj = BaselineShift(options)
            arguments
                options.Scale (1,1) {mustBeNumeric,mustBeReal,mustBeFinite,mustBeNonnegative} = 0
                options.Seed {patworks.augmentation.internal.mustBeRandomState} = []
                options.RandomState {patworks.augmentation.internal.mustBeRandomState}   % deprecated alias of Seed
            end
            options = patworks.internal.deprecatedOption(options, "RandomState", "Seed", "patworks.augmentation.BaselineShift", []);
            obj.Scale = double(options.Scale);
            obj.Seed = options.Seed;
        end
    end

    methods (Access = protected)
        function Y = transformCore(obj,X)
            offsets = obj.Stream.uniform(0,obj.Scale,[size(X,1),1]);
            Y = X+offsets;
        end
    end
end
