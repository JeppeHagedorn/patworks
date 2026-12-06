classdef GaussianBroadening < patworks.augmentation.Augmenter
    %GaussianBroadening - Blur each spectrum with a Gaussian of random width
    %   OBJ = patworks.augmentation.GaussianBroadening(Sigma=S) smooths each
    %   spectrum with a Gaussian kernel whose standard deviation is drawn
    %   uniformly from [0,S) variables, a new width per spectrum and transform.
    %   Use it to make a model tolerant of changes in resolution or band width;
    %   use IndexShift or FractionalShift for band positions.
    %
    %   Options:
    %       Sigma       - largest kernel SD, in variables (default 1)
    %       Truncate    - kernel radius in SDs: radius floor(Truncate*sigma + 0.5)
    %                     variables (default 4)
    %       Mode        - how the ends are extended: "reflect" (default),
    %                     "constant", "nearest", "mirror" or "wrap"
    %       PadValue    - value used by Mode="constant" (default 0)
    %       Seed        - integer seed for a reproducible stream (default []: the
    %                     shared stream, see seedGlobalRandomState)
    %
    %   Notes:
    %       A zero width (Sigma=0, or a drawn width of exactly 0) leaves the
    %       spectrum unchanged: the limit of a Gaussian of vanishing width.
    %       Up to 0.18 it raised patworks:augmentation:ZeroGaussianWidth.
    %       RandomState= is a deprecated alias of Seed= (warns once per session).
    %
    %   Example:
    %       d = patworks.datasets.load("beer");
    %       cal = d.role("calibration");
    %       broad = fitTransform(patworks.augmentation.GaussianBroadening(Sigma=5, Seed=1), cal);
    %       patworks.plot.spectra(broad);
    %
    %   See also IndexShift, FractionalShift, AddNoise, Augmenter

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
                options.Seed {patworks.augmentation.internal.mustBeRandomState} = []
                options.RandomState {patworks.augmentation.internal.mustBeRandomState}   % deprecated alias of Seed
            end
            options = patworks.internal.deprecatedOption(options, "RandomState", "Seed", "patworks.augmentation.GaussianBroadening", []);
            obj.Sigma = double(options.Sigma);
            obj.Mode = string(options.Mode);
            obj.PadValue = double(options.PadValue);
            obj.Truncate = double(options.Truncate);
            obj.Seed = options.Seed;
        end
    end

    methods (Access = protected)
        function Y = transformCore(obj,X)
            Y = zeros(size(X));
            for row = 1:size(X,1)
                sigma = obj.Stream.uniform(0,obj.Sigma);
                if sigma == 0
                    % A Gaussian of zero width is the identity (its limit).
                    Y(row,:) = X(row,:);
                    continue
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
