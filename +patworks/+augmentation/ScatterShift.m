classdef ScatterShift < patworks.augmentation.Augmenter
    %ScatterShift - Add random multiplicative scatter and polynomial baseline
    %   OBJ = ScatterShift() creates an identity augmenter with Order=2.
    %
    %   OBJ = ScatterShift(Order=N,MultiplicativeScale=M,AdditiveScale=A)
    %   draws one multiplier from [1-M,1+M) per row and N+1 polynomial
    %   coefficients from [-A,A). Polynomial positions span [-1,1].
    %
    %   OBJ = ScatterShift(...,RandomState=R) uses an integer seed, a native
    %   RandomState handle, or the shared stream when empty. All multipliers
    %   are drawn before the row-major coefficient matrix on each transform.
    %
    %   ScatterShift functions:
    %       fit            - Build the basis and initialize the stream
    %       transform      - Draw and apply scatter and baseline terms
    %       fitTransform   - Fit and augment calibration spectra
    %       getRandomState - Export the advancing stream's numeric state
    %
    %   ScatterShift properties:
    %       Order               - Nonnegative polynomial degree
    %       MultiplicativeScale - Nonnegative multiplier half-width
    %       AdditiveScale       - Nonnegative coefficient half-width
    %       PolynomialBasis     - Fitted normalized polynomial design
    %       RandomState         - Integer seed, shared stream, or empty
    %       IsFitted            - Whether fit has completed
    %       NumFeaturesIn       - Number of spectral variables during fitting
    %
    %   See also BaselineShift, SpectrumScale,
    %   patworks.preprocessing.EMSC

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
                options.RandomState {patworks.augmentation.internal.mustBeRandomState} = []
            end
            obj.Order = double(options.Order);
            obj.MultiplicativeScale = double(options.MultiplicativeScale);
            obj.AdditiveScale = double(options.AdditiveScale);
            obj.RandomState = options.RandomState;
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
