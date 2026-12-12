classdef ScatterShift < patworks.augmentation.Augmenter
    %ScatterShift - Add random multiplicative scatter and a polynomial baseline
    %   OBJ = patworks.augmentation.ScatterShift(MultiplicativeScale=M,AdditiveScale=A)
    %   transforms each spectrum x into b*x + c0 + c1*t + ... + cN*t^N, where b
    %   is drawn from [1-M,1+M), each coefficient c from [-A,A), and t runs from
    %   -1 to 1 across the variables. New values are drawn at every transform.
    %   Use it to simulate the scatter and baseline effects that MSC and EMSC
    %   correct; use BaselineShift or SpectrumScale for one effect alone.
    %
    %   Options:
    %       MultiplicativeScale - half-width of the multiplier range (default 0)
    %       AdditiveScale       - half-width of each baseline coefficient, in
    %                             spectrum units (default 0)
    %       Order               - polynomial degree N of the baseline (default 2)
    %       Seed                - integer seed for a reproducible stream (default
    %                             []: the shared stream, see seedGlobalRandomState)
    %
    %   Properties:
    %       PolynomialBasis - p-by-(N+1) baseline terms t.^(0:N) built at fit
    %
    %   Notes:
    %       With the default scales the step returns spectra unchanged.
    %
    %   References:
    %       Bjerrum, E.J., Glahder, M. and Skov, T. (2017). Data augmentation of
    %         spectral data for convolutional neural network (CNN) based deep
    %         chemometrics. arXiv preprint (offset, slope and multiplication).
    %       The polynomial baseline of order above 1 extends the paper's offset
    %       and slope.
    %
    %   Example:
    %       d = patworks.datasets.load("beer");
    %       cal = d.role("calibration");
    %       step = patworks.augmentation.ScatterShift(MultiplicativeScale=0.1, AdditiveScale=0.05, Seed=1);
    %       patworks.plot.spectra(fitTransform(step, cal));
    %
    %   See also BaselineShift, SpectrumScale, patworks.preprocessing.EMSC, Augmenter

    properties (SetAccess = private)
        Order = 2 % Nonnegative polynomial degree
        MultiplicativeScale = 0 % Nonnegative multiplier half-width
        AdditiveScale = 0 % Nonnegative coefficient half-width
        PolynomialBasis = [] % Fitted normalized polynomial design
    end

    methods
        function obj = ScatterShift(options)
            arguments
                options.Order (1,1) {mustBeNumeric,mustBeReal,mustBeFinite,mustBeInteger,mustBeNonnegative} = 2
                options.MultiplicativeScale (1,1) {mustBeNumeric,mustBeReal,mustBeFinite,mustBeNonnegative} = 0
                options.AdditiveScale (1,1) {mustBeNumeric,mustBeReal,mustBeFinite,mustBeNonnegative} = 0
                options.Seed {patworks.augmentation.internal.mustBeRandomState} = []
            end
            obj.Order = double(options.Order);
            obj.MultiplicativeScale = double(options.MultiplicativeScale);
            obj.AdditiveScale = double(options.AdditiveScale);
            obj.Seed = options.Seed;
        end
    end

    methods (Access = protected)
        function obj = fitCore(obj,X)
            obj = fitCore@patworks.augmentation.Augmenter(obj,X);
            positions = linspace(-1,1,size(X,2)).';
            if size(X,2) == 1
                positions = -1;
            end
            obj.PolynomialBasis = positions.^(0:obj.Order);
        end

        function Y = transformCore(obj,X)
            multipliers = obj.Stream.uniform(1-obj.MultiplicativeScale, ...
                1+obj.MultiplicativeScale,[size(X,1),1]);
            coefficients = obj.Stream.uniform(-obj.AdditiveScale, ...
                obj.AdditiveScale,[size(X,1),obj.Order+1]);
            Y = multipliers.*X+coefficients*obj.PolynomialBasis.';
        end
    end
end
