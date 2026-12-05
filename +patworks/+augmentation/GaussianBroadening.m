classdef GaussianBroadening < patworks.augmentation.Augmenter
    %GaussianBroadening - Smooth each spectrum using a random Gaussian width
    %   OBJ = GaussianBroadening() draws widths uniformly from [0,1) with
    %   reflect boundaries and a kernel truncated at four standard deviations.
    %
    %   OBJ = GaussianBroadening(Sigma=S,Mode=M,PadValue=V,Truncate=T)
    %   specifies the maximum width, boundary rule, constant fill value, and
    %   nonnegative truncation radius multiplier. M is "reflect", "constant",
    %   "nearest", "mirror", or "wrap". Kernel radius is floor(T*sigma+0.5).
    %
    %   OBJ = GaussianBroadening(...,RandomState=R) uses an integer seed,
    %   native RandomState handle, or shared stream when empty. Each transform
    %   advances the stream. A sampled width of zero raises an error as in the
    %   source Gaussian filter; Sigma=0 therefore does not mean an identity.
    %
    %   GaussianBroadening functions:
    %       fit            - Initialize or reuse the configured stream
    %       transform      - Draw widths and broaden each spectrum
    %       fitTransform   - Fit and augment calibration spectra
    %       getRandomState - Export the advancing stream's numeric state
    %
    %   GaussianBroadening properties:
    %       Sigma         - Maximum nonnegative Gaussian standard deviation
    %       Mode          - Boundary extension rule
    %       PadValue      - Value used by constant extension
    %       Truncate      - Kernel radius multiplier
    %       RandomState   - Integer seed, shared stream, or empty
    %       IsFitted      - Whether fit has completed
    %       NumFeaturesIn - Number of spectral variables during fitting
    %
    %   See also AddNoise, IndexShift, seedGlobalRandomState

    properties (SetAccess = private)
        Sigma = 1 % Maximum nonnegative Gaussian standard deviation
        Mode = "reflect" % Boundary extension rule
        PadValue = 0 % Value used by constant extension
        Truncate = 4 % Kernel radius multiplier
    end

    methods
        function obj = GaussianBroadening(options)
            arguments
                options.Sigma (1,1) {mustBeNumeric,mustBeReal,mustBeFinite,mustBeNonnegative} = 1
                options.Mode {mustBeTextScalar,mustBeMember(options.Mode,["reflect","constant","nearest","mirror","wrap"])} = "reflect"
                options.PadValue (1,1) {mustBeNumeric,mustBeReal,mustBeFinite} = 0
                options.Truncate (1,1) {mustBeNumeric,mustBeReal,mustBeFinite,mustBeNonnegative} = 4
                options.RandomState {patworks.augmentation.internal.mustBeRandomState} = []
            end
            obj.Sigma = double(options.Sigma);
            obj.Mode = string(options.Mode);
            obj.PadValue = double(options.PadValue);
            obj.Truncate = double(options.Truncate);
            obj.RandomState = options.RandomState;
        end
    end

    methods (Access = protected)
        function Y = transformCore(obj,X)
            Y = zeros(size(X));
            for row = 1:size(X,1)
                sigma = obj.Stream.uniform(0,obj.Sigma);
                if sigma == 0
                    error('patworks:augmentation:ZeroGaussianWidth', ...
                        'The upstream one-dimensional Gaussian filter is undefined at zero width.');
                end
                radius = floor(obj.Truncate*sigma+0.5);
                positions = -radius:radius;
                kernel = exp((-0.5/(sigma*sigma))*positions.^2);
                kernel = kernel/sum(kernel);
                padded = patworks.preprocessing.internal.padRows(X(row,:),radius,radius,obj.Mode);
                if obj.Mode == "constant" && radius > 0
                    padded(1:radius) = obj.PadValue;
                    padded(end-radius+1:end) = obj.PadValue;
                end
                Y(row,:) = conv2(padded,kernel,'valid');
            end
        end
    end
end
