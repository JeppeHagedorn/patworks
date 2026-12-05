classdef PiecewiseDirectStandardization < patworks.Transformer
    %PiecewiseDirectStandardization - Transfer spectra with local PLS maps
    %   OBJ = PiecewiseDirectStandardization() uses a half-window length of
    %   25, two IKPLS components, and scaled local predictor/response data.
    %   The full interior window therefore contains 51 spectral variables.
    %
    %   OBJ = PiecewiseDirectStandardization(WindowLength=W,NumComponents=K,Scale=S)
    %   specifies the half-window, local component count, and scaling flag.
    %
    %   OBJ = PiecewiseDirectStandardization(...,Storage=STORAGE) uses
    %   "dense" (default) or "band" storage. Band coefficients are packed
    %   as in Chemotools and applied with a cached sparse transfer matrix.
    %   Fit with Metadata.XSource containing paired source standards.
    %   Missing source standards give a warned identity transformation.
    %
    %   PiecewiseDirectStandardization functions:
    %       fit          - Fit one source-variable PLS map per local window
    %       transform    - Apply the local maps and centering biases
    %       fitTransform - Fit and transfer calibration spectra
    %
    %   PiecewiseDirectStandardization properties:
    %       WindowLength   - Half-width of each local spectral window
    %       NumComponents  - Local PLS component count
    %       Scale          - Whether local PLS uses sample-deviation scaling
    %       Storage        - Dense or packed-band coefficient storage
    %       T              - Dense transfer map, empty for band or identity
    %       CoefBand       - Packed coefficients, empty for dense or identity
    %       Bias           - Per-variable bias including local centering
    %       InteriorStart  - First interior variable, one-based
    %       InteriorEnd    - Exclusive interior end boundary, one-based
    %       SourceProvided - Whether paired source standards were fitted
    %       IsFitted       - Whether calibration has completed
    %       NumFeaturesIn  - Number of input spectral variables
    %       NumFeaturesOut - Number of output spectral variables
    %
    %   See also DirectStandardization, SpectralSpaceTransform

    properties (SetAccess = private)
        WindowLength = 25 % Half-width of each local spectral window
        NumComponents = 2 % Local PLS component count
        Scale = true % Whether local PLS uses sample-deviation scaling
        Storage = "dense" % Dense or packed-band coefficient storage
        T = [] % Dense transfer map, empty for band or identity
        CoefBand = [] % Packed coefficients, empty for dense or identity
        Bias = [] % Per-variable bias including local centering
        InteriorStart = [] % First interior variable, one-based
        InteriorEnd = [] % Exclusive interior end boundary, one-based
        SourceProvided = false % Whether paired source standards were fitted
    end

    properties (Access = private)
        SparseMap = []
    end

    methods
        function obj = PiecewiseDirectStandardization(options)
            arguments
                options.WindowLength (1,1) {mustBeNumeric, mustBeReal, ...
                    mustBeFinite, mustBeInteger, mustBePositive} = 25
                options.NumComponents (1,1) {mustBeNumeric, mustBeReal, ...
                    mustBeFinite, mustBeInteger, mustBePositive} = 2
                options.Scale (1,1) {mustBeA(options.Scale, 'logical')} = true
                options.Storage {mustBeTextScalar, ...
                    mustBeMember(options.Storage, ["dense", "band"])} = "dense"
            end
            obj.WindowLength = double(options.WindowLength);
            obj.NumComponents = double(options.NumComponents);
            obj.Scale = options.Scale;
            obj.Storage = string(options.Storage);
        end
    end

    methods (Access = protected)
        function obj = fitWithContextCore(obj, X, ~, metadata)
            source = patworks.adaptation.internal.pairedSource(X, metadata);
            obj.SourceProvided = ~isempty(source);
            obj.T = [];
            obj.CoefBand = [];
            obj.Bias = [];
            obj.SparseMap = [];
            obj.InteriorStart = [];
            obj.InteriorEnd = [];
            if ~obj.SourceProvided
                return
            end
            if obj.NumComponents > size(X, 1)
                error('patworks:adaptation:TooManyComponents', ...
                    'NumComponents cannot exceed the number of transfer samples.');
            end
            if obj.NumComponents > obj.WindowLength + 1
                error('patworks:adaptation:TooManyComponents', ...
                    'NumComponents cannot exceed WindowLength+1 at boundaries.');
            end
            count = size(X, 2);
            if obj.Storage == "dense"
                obj.T = zeros(count, count);
            else
                obj.CoefBand = zeros(count, 2*obj.WindowLength + 1);
            end
            obj.Bias = zeros(1, count);
            for variable = 1:count
                first = max(1, variable - obj.WindowLength);
                last = min(count, variable + obj.WindowLength);
                model = patworks.regression.PLS( ...
                    NumComponents=obj.NumComponents, Scale=obj.Scale);
                model = model.fit(X(:, first:last), source(:, variable));
                coefficients = model.Coef(:);
                if obj.Storage == "dense"
                    obj.T(first:last, variable) = coefficients;
                else
                    obj.CoefBand(variable, 1:last-first+1) = coefficients.';
                end
                obj.Bias(variable) = model.Intercept(1) - ...
                    mean(X(:, first:last), 1)*coefficients;
            end
            if obj.Storage == "band"
                obj.InteriorStart = min(obj.WindowLength, count) + 1;
                obj.InteriorEnd = max(count - obj.WindowLength, ...
                    obj.InteriorStart - 1) + 1;
                [outputVariable, offset, values] = find(obj.CoefBand);
                inputVariable = max(1, outputVariable - obj.WindowLength) + offset - 1;
                obj.SparseMap = sparse(inputVariable, outputVariable, values, count, count);
            end
        end

        function Y = transformCore(obj, X)
            if ~obj.SourceProvided
                Y = X;
            elseif obj.Storage == "dense"
                Y = X*obj.T + obj.Bias;
            else
                Y = X*obj.SparseMap + obj.Bias;
            end
        end
    end
end
