classdef AddNoise < patworks.augmentation.Augmenter
    %AddNoise - Add Gaussian, Poisson or exponential random noise to spectra
    %   OBJ = AddNoise() creates Gaussian noise with zero scale.
    %
    %   OBJ = AddNoise(Distribution=D,Scale=S,RandomState=R) specifies
    %   "gaussian", "poisson", or "exponential" noise and nonnegative scale.
    %   Poisson noise uses each input intensity as its rate, then multiplies
    %   the sampled counts by S. It therefore requires nonnegative inputs.
    %
    %   R is an integer seed, a native RandomState handle, or empty for the
    %   shared stream. Fitting an integer seed resets its stream; fitting a
    %   handle reuses it. Transforms advance the stream, including at S=0.
    %
    %   AddNoise functions:
    %       fit            - Initialize or reuse the configured stream
    %       transform      - Draw and add noise
    %       fitTransform   - Fit and augment calibration spectra
    %       getRandomState - Export the advancing stream's numeric state
    %
    %   AddNoise properties:
    %       Distribution  - Gaussian, Poisson, or exponential noise
    %       Scale         - Nonnegative distribution scale
    %       RandomState   - Integer seed, shared stream, or empty
    %       IsFitted      - Whether fit has completed
    %       NumFeaturesIn - Number of spectral variables during fitting
    %
    %   See also BaselineShift, SpectrumScale, seedGlobalRandomState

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
