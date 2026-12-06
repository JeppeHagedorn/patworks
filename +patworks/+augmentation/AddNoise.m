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
    %                      "gaussian", mean for "exponential", multiplier of the
    %                      counts for "poisson"; in spectrum units
    %       Distribution - "gaussian" (default), "poisson" (counts drawn with each
    %                      value as rate, times Scale; needs nonnegative spectra)
    %                      or "exponential"
    %       RandomState  - integer seed for a reproducible stream (default []: the
    %                      shared stream, see seedGlobalRandomState)
    %
    %   Notes:
    %       Exponential noise is positive (mean Scale), so it also raises the
    %       baseline. Each transform draws new noise, also with Scale=0 (the
    %       stream still advances). See Augmenter for use in pipelines.
    %
    %   Example:
    %       d = patworks.datasets.load("beer");
    %       cal = d.role("calibration");
    %       noisy = fitTransform(patworks.augmentation.AddNoise(Scale=0.01, RandomState=1), cal);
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
                options.RandomState {patworks.augmentation.internal.mustBeRandomState} = []
            end
            obj.Distribution = string(options.Distribution);
            obj.Scale = double(options.Scale);
            obj.RandomState = options.RandomState;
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
                    noise = obj.Stream.exponential(obj.Scale,size(X));
            end
            Y = X+noise;
        end
    end
end
