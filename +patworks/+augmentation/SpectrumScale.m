classdef SpectrumScale < patworks.augmentation.Augmenter
    %SpectrumScale - Multiply each spectrum by a random factor near one
    %   OBJ = patworks.augmentation.SpectrumScale(Scale=S) multiplies every
    %   spectrum by one factor drawn uniformly from [1-S,1+S), every time it
    %   transforms. Use it to make a model tolerant of intensity or path-length
    %   changes; use ScatterShift to add a baseline at the same time.
    %
    %   Options:
    %       Scale       - half-width of the factor range (default 0: no change)
    %       Seed        - integer seed for a reproducible stream (default []: the
    %                     shared stream, see seedGlobalRandomState)
    %
    %   Notes:
    %       RandomState= is a deprecated alias of Seed= (warns once per session).
    %
    %   Example:
    %       d = patworks.datasets.load("beer");
    %       cal = d.role("calibration");
    %       scaled = fitTransform(patworks.augmentation.SpectrumScale(Scale=0.1, Seed=1), cal);
    %       patworks.plot.spectra(scaled);
    %
    %   See also ScatterShift, BaselineShift, AddNoise, Augmenter

    properties (SetAccess = private)
        Scale = 0 % Nonnegative half-width around a multiplier of one
    end

    methods
        function obj = SpectrumScale(options)
            arguments
                options.Scale (1,1) {mustBeNumeric,mustBeReal,mustBeFinite,mustBeNonnegative} = 0
                options.Seed {patworks.augmentation.internal.mustBeRandomState} = []
                options.RandomState {patworks.augmentation.internal.mustBeRandomState}   % deprecated alias of Seed
            end
            options = patworks.internal.deprecatedOption(options, "RandomState", "Seed", "patworks.augmentation.SpectrumScale", []);
            obj.Scale = double(options.Scale);
            obj.Seed = options.Seed;
        end
    end

    methods (Access = protected)
        function Y = transformCore(obj,X)
            multipliers = obj.Stream.uniform(1-obj.Scale,1+obj.Scale,[size(X,1),1]);
            Y = X.*multipliers;
        end
    end
end
