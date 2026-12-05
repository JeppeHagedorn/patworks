classdef SpectrumScale < patworks.augmentation.Augmenter
    %SpectrumScale - Multiply each spectrum by a random uniform scale
    %   OBJ = SpectrumScale() creates a zero-width scaling distribution.
    %
    %   OBJ = SpectrumScale(Scale=S,RandomState=R) draws one multiplier from
    %   [1-S,1+S) per row. R is an integer seed, native RandomState handle,
    %   or empty for the shared stream. Each transform advances the stream.
    %
    %   SpectrumScale functions:
    %       fit            - Initialize or reuse the configured stream
    %       transform      - Draw and apply rowwise multipliers
    %       fitTransform   - Fit and augment calibration spectra
    %       getRandomState - Export the advancing stream's numeric state
    %
    %   SpectrumScale properties:
    %       Scale         - Nonnegative half-width around a multiplier of one
    %       RandomState   - Integer seed, shared stream, or empty
    %       IsFitted      - Whether fit has completed
    %       NumFeaturesIn - Number of spectral variables during fitting
    %
    %   See also BaselineShift, ScatterShift, seedGlobalRandomState

    properties (SetAccess = private)
        Scale = 0 % Nonnegative half-width around a multiplier of one
    end

    methods
        function obj = SpectrumScale(options)
            arguments
                options.Scale (1,1) {mustBeNumeric,mustBeReal,mustBeFinite,mustBeNonnegative} = 0
                options.RandomState {patworks.augmentation.internal.mustBeRandomState} = []
            end
            obj.Scale = double(options.Scale);
            obj.RandomState = options.RandomState;
        end
    end

    methods (Access = protected)
        function Y = transformCore(obj,X)
            multipliers = obj.Stream.uniform(1-obj.Scale,1+obj.Scale,[size(X,1),1]);
            Y = X.*multipliers;
        end
    end
end
