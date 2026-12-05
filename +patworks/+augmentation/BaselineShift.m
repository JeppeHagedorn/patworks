classdef BaselineShift < patworks.augmentation.Augmenter
    %BaselineShift - Add one uniform baseline offset to each spectrum
    %   OBJ = BaselineShift() creates a zero-scale baseline augmenter.
    %
    %   OBJ = BaselineShift(Scale=S,RandomState=R) draws one offset from
    %   [0,S) per row. R is an integer seed, native RandomState handle, or
    %   empty for the shared stream. Each transform advances that stream.
    %
    %   BaselineShift functions:
    %       fit            - Initialize or reuse the configured stream
    %       transform      - Draw and add rowwise offsets
    %       fitTransform   - Fit and augment calibration spectra
    %       getRandomState - Export the advancing stream's numeric state
    %
    %   BaselineShift properties:
    %       Scale         - Nonnegative upper bound for the random offset
    %       RandomState   - Integer seed, shared stream, or empty
    %       IsFitted      - Whether fit has completed
    %       NumFeaturesIn - Number of spectral variables during fitting
    %
    %   See also SpectrumScale, ScatterShift, seedGlobalRandomState

    properties (SetAccess = private)
        Scale = 0 % Nonnegative upper bound for the random offset
    end

    methods
        function obj = BaselineShift(options)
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
            offsets = obj.Stream.uniform(0,obj.Scale,[size(X,1),1]);
            Y = X+offsets;
        end
    end
end
