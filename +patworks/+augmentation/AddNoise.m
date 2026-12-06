classdef AddNoise < patworks.augmentation.Augmenter
    %AddNoise - Add random noise to spectra
    %   OBJ = patworks.augmentation.AddNoise(Scale=S) adds independent random
    %   noise to every value of every spectrum each time it transforms. Use it
    %   to create noisy copies of calibration spectra so the model tolerates
    %   detector noise; use BaselineShift, SpectrumScale or ScatterShift for
    %   offsets and scatter.
    %
    %   Options:
    %       Scale        - noise size (default 0: nothing is added): SD for
    %                      "gaussian", SD (and mean of the underlying
    %                      exponential draw) for "exponential", multiplier of
    %                      the counts for "poisson"; in spectrum units
    %       Distribution - "gaussian" (default), "poisson" (counts drawn with each
    %                      value as rate, times Scale; needs nonnegative spectra)
    %                      or "exponential" (skewed, zero-mean: an exponential
    %                      draw minus its mean Scale)
    %       Seed         - integer seed for a reproducible stream (default []: the
    %                      shared stream, see seedGlobalRandomState)
    %
    %   Notes:
    %       Exponential noise is centred (draw - Scale), so like Gaussian noise
    %       it does not raise the baseline; up to 0.18 it was the raw positive
    %       draw (mean Scale). Each transform draws new noise, also with Scale=0 (the
    %       stream still advances). See Augmenter for use in pipelines.
    %       RandomState= is a deprecated alias of Seed= (warns once per session).
    %
    %   Example:
    %       d = patworks.datasets.load("beer");
    %       cal = d.role("calibration");
    %       noisy = fitTransform(patworks.augmentation.AddNoise(Scale=0.01, Seed=1), cal);
    %       patworks.plot.spectra(noisy);
    %
    %   See also BaselineShift, SpectrumScale, Augmenter, seedGlobalRandomState

    properties (SetAccess = private)
        Distribution = "gaussian" % Gaussian, Poisson, or exponential noise
        Scale = 0 % Nonnegative distribution scale
    end

    methods
        function obj = AddNoise(options)
            arguments
                options.Distribution {mustBeTextScalar,mustBeMember(options.Distribution,["gaussian","poisson","exponential"])} = "gaussian"
                options.Scale (1,1) {mustBeNumeric,mustBeReal,mustBeFinite,mustBeNonnegative} = 0
                options.Seed {patworks.augmentation.internal.mustBeRandomState} = []
                options.RandomState {patworks.augmentation.internal.mustBeRandomState}   % deprecated alias of Seed
            end
            options = patworks.internal.deprecatedOption(options, "RandomState", "Seed", "patworks.augmentation.AddNoise", []);
            obj.Distribution = string(options.Distribution);
            obj.Scale = double(options.Scale);
            obj.Seed = options.Seed;
        end
    end

    methods (Access = protected)
        function Y = transformCore(obj,X)
            switch obj.Distribution
                case "gaussian"
                    noise = obj.Stream.normal(0,obj.Scale,size(X));
                case "poisson"
                    noise = obj.Stream.poisson(X)*obj.Scale;
                case "exponential"
                    % Centred: zero mean, SD Scale, long positive tail.
                    noise = obj.Stream.exponential(obj.Scale,size(X)) - obj.Scale;
            end
            Y = X+noise;
        end
    end
end
