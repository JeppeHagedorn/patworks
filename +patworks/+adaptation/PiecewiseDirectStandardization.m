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
    %   OBJ = PiecewiseDirectStandardization(...,SecondWindowLength=M) fits
    %   double-window PDS (DW-PDS). M is the full, odd width of the second
    %   window (default 1, which is ordinary PDS). The local regression for
    %   output variable i is fitted on the transfer standards pooled over
    %   the neighbouring output variables j = i-(M-1)/2 ... i+(M-1)/2: the
    %   rows of the stacked problem are the secondary windows
    %   X(:,j+lo:j+hi) (the same relative offsets lo:hi as the first window
    %   of variable i) with responses XSource(:,j). Neighbours whose shifted
    %   window would leave the spectrum are skipped. The coefficients are
    %   then placed in the first window of i as in ordinary PDS. Pooling
    %   multiplies the number of regression rows by up to M, which
    %   stabilizes the local maps when there are few transfer standards and
    %   assumes the transfer relation varies slowly across M variables.
    %
    %   OBJ = PiecewiseDirectStandardization(...,BackgroundCorrection=B)
    %   chooses whether each local map carries the additive background term
    %   of Wang, Veltkamp and Kowalski (1991): S1 = S2*F + 1*b', fitted from
    %   transfer spectra centered on their means, with
    %   b = mean(S1) - mean(S2)*F. B = true (default) is the behaviour of
    %   earlier releases, whose local PLS centering already produced this
    %   term in Bias. B = false fits each local map through the origin
    %   (uncentered NIPALS PLS1; with Scale=true the predictors are scaled
    %   by their root mean square) and Bias is zero.
    %
    %   References:
    %       Wang, Y., Veltkamp, D. J. and Kowalski, B. R. (1991).
    %       Multivariate instrument standardization. Analytical Chemistry,
    %       63(23), 2750-2756.
    %       The double-window variant is our own formulation of the
    %       double-window idea for PDS described by Wise and co-workers
    %       (Eigenvector Research); no implementation was consulted.
    %
    %   Example:
    %       pds = patworks.adaptation.PiecewiseDirectStandardization( ...
    %           WindowLength=5, NumComponents=2, SecondWindowLength=3);
    %       pds = pds.fit(XsecondaryStd, Metadata=struct('XSource', XprimaryStd));
    %       yHat = primaryModel.predict(pds.transform(Xsecondary));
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
    %                        (default false, like PLS; true reproduces the
    %                        upstream chemotools PDS)
    %       Storage        - Dense or packed-band coefficient storage
    %       SecondWindowLength   - Full width of the DW-PDS pooling window
    %       BackgroundCorrection - Whether local maps carry a background term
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
        Scale = false % Whether local PLS uses sample-deviation scaling
        Storage = "dense" % Dense or packed-band coefficient storage
        SecondWindowLength = 1 % Full width of the DW-PDS pooling window
        BackgroundCorrection = true % Whether local maps carry a background term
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
                options.Scale (1,1) {mustBeA(options.Scale, 'logical')} = false
                options.Storage {mustBeTextScalar, ...
                    mustBeMember(options.Storage, ["dense", "band"])} = "dense"
                options.SecondWindowLength (1,1) {mustBeNumeric, mustBeReal, ...
                    mustBeFinite, mustBeInteger, mustBePositive} = 1
                options.BackgroundCorrection (1,1) {mustBeA(options.BackgroundCorrection, 'logical')} = true
            end
            if mod(options.SecondWindowLength, 2) == 0
                error('patworks:adaptation:EvenSecondWindow', ...
                    'SecondWindowLength must be an odd full window width.');
            end
            obj.SecondWindowLength = double(options.SecondWindowLength);
            obj.BackgroundCorrection = options.BackgroundCorrection;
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
            dense = obj.Storage == "dense";
            background = obj.BackgroundCorrection;
            half = (obj.SecondWindowLength - 1)/2;
            samples = size(X, 1);
            template = patworks.regression.PLS( ...
                NumComponents=obj.NumComponents, Scale=obj.Scale);
            for variable = 1:count
                first = max(1, variable - obj.WindowLength);
                last = min(count, variable + obj.WindowLength);
                if half == 0
                    predictors = X(:, first:last);
                    response = source(:, variable);
                else
                    [predictors, response] = pooledWindows(X, source, ...
                        variable, first - variable, last - variable, half, samples);
                end
                if background
                    model = template.fit(predictors, response);
                    coefficients = model.Coef(:);
                    obj.Bias(variable) = model.Intercept(1) - ...
                        mean(predictors, 1)*coefficients;
                else
                    coefficients = patworks.adaptation.internal.uncenteredPLS1( ...
                        predictors, response, obj.NumComponents, obj.Scale);
                end
                if dense
                    obj.T(first:last, variable) = coefficients;
                else
                    obj.CoefBand(variable, 1:last-first+1) = coefficients.';
                end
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

function [predictors, response] = pooledWindows(X, source, variable, lo, hi, half, samples)
    %pooledWindows - Stack shifted first windows over the DW-PDS second window
    count = size(X, 2);
    neighbours = max(1 - lo, variable - half):min(count - hi, variable + half);
    columns = (lo:hi).' + neighbours;
    width = hi - lo + 1;
    blocks = reshape(X(:, columns(:)), samples, width, numel(neighbours));
    predictors = reshape(permute(blocks, [1 3 2]), [], width);
    response = reshape(source(:, neighbours), [], 1);
end
