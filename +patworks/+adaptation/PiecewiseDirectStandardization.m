classdef PiecewiseDirectStandardization < patworks.Transformer
    %PiecewiseDirectStandardization - Map secondary spectra onto the primary with local windows (PDS)
    %   OBJ = patworks.adaptation.PiecewiseDirectStandardization(WindowLength=W)
    %   creates a piecewise direct standardization (PDS) step. FITTED =
    %   fit(OBJ,STD2,Metadata=struct('XSource',STD1)) learns, for every primary
    %   variable i, a small PLS map from the secondary variables i-W..i+W of
    %   the transfer standards: STD2 holds them as measured on the secondary
    %   instrument and STD1 the same samples, row for row, on the primary.
    %   transform(FITTED,X2) maps new secondary spectra into the primary space,
    %   so the primary model predicts them unchanged. Use it as the usual first
    %   choice when the instruments differ locally along the axis (band shifts,
    %   broadening); use DirectStandardization for one global map, and
    %   SpectralSpaceTransform with very few standards.
    %
    %   Options:
    %       WindowLength         - half-width W of each window in variables
    %                              (default 25, i.e. 51 variables; truncated at the ends)
    %       NumComponents        - LVs of each local PLS map (default 2; at most the
    %                              number of standards and W+1)
    %       Scale                - autoscale each local window (default false, like
    %                              PLS; true reproduces the upstream chemotools PDS)
    %       PoolingWindow        - odd full width M of double-window PDS (default 1,
    %                              ordinary PDS): the map of variable i is fitted on
    %                              the standards pooled over the M neighbouring
    %                              variables, which stabilizes it with few standards
    %       BackgroundCorrection - true (default): each local map carries the additive
    %                              background term of Wang et al. (1991), stored in
    %                              Bias; false: maps through the origin, Bias is zero
    %       Storage              - "dense" (default): p-by-p map in T; "band": packed
    %                              coefficients in CoefBand, lighter for wide spectra
    %
    %   Properties:
    %       T              - p-by-p transfer map (dense storage), X2*T + Bias
    %       CoefBand       - p-by-(2W+1) local coefficients (band storage)
    %       Bias           - 1-by-p additive term per primary variable
    %       InteriorStart, InteriorEnd - first and one-past-last variable with a
    %                        full window (band storage)
    %       SourceProvided - false when fit had no Metadata.XSource (identity)
    %
    %   Notes:
    %       Without Metadata.XSource, fit warns (patworks:adaptation:MissingSource)
    %       and the step returns spectra unchanged; XSource must have the size of X.
    %       Paired standards passed as the third input instead of Metadata.XSource
    %       are an error (patworks:adaptation:SourceAsResponse), not an identity.
    %       Windows too flat or too few standards for NumComponents give one
    %       aggregated patworks:regression:UnstableComponents warning per fit.
    %       WindowLength is a half-width (2W+1 variables), unlike the full-width
    %       Window of the smoothing filters; PoolingWindow is a full width.
    %       PoolingWindow > 1 assumes the transfer relation changes slowly
    %       over M variables. Wang, Veltkamp and Kowalski (1991), Anal. Chem. 63,
    %       2750; double-window PDS is a PATworks formulation of the idea of Wise
    %       and co-workers. Guide: docs/CALIBRATION_TRANSFER.md.
    %
    %   Example:
    %       d = patworks.datasets.load("tablets");
    %       tr = d.role("transfer");               % 40 tablets on both instruments
    %       std1 = tr.where("Instrument", 1);
    %       std2 = tr.where("Instrument", 2);
    %       pds = patworks.adaptation.PiecewiseDirectStandardization(WindowLength=5);
    %       pds = fit(pds, std2, Metadata=struct('XSource', std1.X));
    %       model = fit(patworks.regression.PLS(NumComponents=4), d.role("calibration"));
    %       test2 = d.role("test").where("Instrument", 2);
    %       patworks.plot.predicted(model, test2, transform(pds, test2), Names=["instrument 2" "instrument 2 + PDS"]);
    %
    %   See also DirectStandardization, SpectralSpaceTransform,
    %   CanonicalCorrelationTransfer, patworks.plot.transfer

    properties (SetAccess = private)
        WindowLength = 25 % Half-width of each local spectral window
        NumComponents = 2 % Local PLS component count
        Scale = false % Whether local PLS uses sample-deviation scaling
        Storage = "dense" % Dense or packed-band coefficient storage
        PoolingWindow = 1 % Full width of the DW-PDS pooling window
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
                options.PoolingWindow (1,1) {mustBeNumeric, mustBeReal, ...
                    mustBeFinite, mustBeInteger, mustBePositive} = 1
                options.BackgroundCorrection (1,1) {mustBeA(options.BackgroundCorrection, 'logical')} = true
            end
            if mod(options.PoolingWindow, 2) == 0
                error('patworks:adaptation:EvenSecondWindow', ...
                    'PoolingWindow must be an odd full window width.');
            end
            obj.PoolingWindow = double(options.PoolingWindow);
            obj.BackgroundCorrection = options.BackgroundCorrection;
            obj.WindowLength = double(options.WindowLength);
            obj.NumComponents = double(options.NumComponents);
            obj.Scale = options.Scale;
            obj.Storage = string(options.Storage);
        end
    end

    methods (Access = protected)
        function obj = fitWithContextCore(obj, X, y, metadata)
            source = patworks.adaptation.internal.pairedSource(X, metadata, y);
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
            half = (obj.PoolingWindow - 1)/2;
            samples = size(X, 1);
            template = patworks.regression.PLS( ...
                NumComponents=obj.NumComponents, Scale=obj.Scale);
            % One PLS per variable: collect rank-deficient windows and warn
            % once per fit instead of once per window.
            unstableID = 'patworks:regression:UnstableComponents';
            previousState = warning('off', unstableID);
            restoreWarning = onCleanup(@() warning(previousState)); %#ok<NASGU>
            unstable = 0;
            fewestStable = obj.NumComponents;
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
                    if model.MaxStableComponents < obj.NumComponents
                        unstable = unstable + 1;
                        fewestStable = min(fewestStable, model.MaxStableComponents);
                    end
                    coefficients = model.Coef(:);
                    obj.Bias(variable) = model.Intercept(1);   % YMean - XMean*Coef.'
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
            clear restoreWarning
            if unstable > 0
                warning(unstableID, ...
                    ['%d of %d local PDS windows support fewer than NumComponents=%d ' ...
                    'stable components (fewest: %d); those maps use the stable ones. ' ...
                    'Lower NumComponents or widen WindowLength.'], ...
                    unstable, count, obj.NumComponents, fewestStable);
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
