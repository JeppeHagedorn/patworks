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
    %                      the centred counts for "poisson" (SD Scale*sqrt(X));
    %                      in spectrum units
    %       Distribution - "gaussian" (default), "poisson" (zero-mean shot
    %                      noise: Scale*(N - X), N drawn with each value as
    %                      rate; needs nonnegative spectra) or "exponential"
    %                      (skewed, zero-mean: an exponential draw minus its
    %                      mean Scale)
    %       Seed         - integer seed for a reproducible stream (default []: the
    %                      shared stream, see seedGlobalRandomState)
    %
    %   Notes:
    %       Exponential noise is centred (draw - Scale), so like Gaussian noise
    %       it does not raise the baseline; up to 0.18 it was the raw positive
    %       draw (mean Scale). Poisson noise is centred too (counts minus their
    %       mean X); up to 0.20 it was Scale*N, which scaled every spectrum by
    %       1 + Scale on average (as chemotools). Each transform draws new noise, also with Scale=0 (the
    %       stream still advances). See Augmenter for use in pipelines.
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
            end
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
                    % Centred: zero mean, variance Scale^2*X.
                    noise = (obj.Stream.poisson(X) - X)*obj.Scale;
                case "exponential"
                    % Centred: zero mean, SD Scale, long positive tail.
                    noise = obj.Stream.exponential(obj.Scale,size(X)) - obj.Scale;
            end
            Y = X+noise;
        end
    end
end
