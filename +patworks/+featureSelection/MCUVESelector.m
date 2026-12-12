classdef MCUVESelector < patworks.featureSelection.internal.Selector
    %MCUVESelector - Keep wavelengths whose PLS coefficients are stable over resamples (MC-UVE)
    %   OBJ = patworks.featureSelection.MCUVESelector(TopK=K) fits a PLS model on
    %   many random subsets of the training samples (Monte Carlo uninformative
    %   variable elimination) and scores each wavelength by |mean coefficient|
    %   / SD of the coefficient over the subsets; FITTED = fit(OBJ,X,Y) keeps the
    %   K best (or those above Threshold). Use it to drop wavelengths whose
    %   contribution is unstable; use CARSSelector for an aggressive reduction
    %   and FoldPLSSelector for a single-fit importance.
    %
    %   Options:
    %       TopK           - keep the K best wavelengths (default []: use Threshold)
    %       Threshold      - keep scores strictly above it (default 1 when TopK is
    %                        empty); give TopK or Threshold, not both
    %       NumComponents  - LVs of each PLS model (default 2)
    %       Scale          - autoscale each PLS model (default false, like PLS)
    %       NumResamples   - number of subsets (default 100, at least 2)
    %       SampleFraction - share of samples (or groups) per subset (default 0.75,
    %                        below 1)
    %       Seed           - seed of the private random stream (default 2300)
    %       GroupField     - Metadata field with a group per row (default "": rows);
    %                        draws whole groups, e.g. replicate scans of one specimen
    %       ReturnSamples  - keep the rows of each subset (default false)
    %
    %   Properties:
    %       FeatureScores   - 1-by-p score (maximum over responses)
    %       ResponseScores  - q-by-p score per response
    %       CoefficientMean, CoefficientSD - q-by-p coefficient mean and sample SD
    %       SampleRows      - rows of each subset (ReturnSamples=true)
    %       SupportMask     - kept wavelengths; getSupport(FITTED) returns it
    %
    %   Notes:
    %       Constant wavelengths are never kept. A nonzero coefficient that never
    %       varies scores Inf. No artificial noise variables are added. An empty
    %       selection raises patworks:featureSelection:MonteCarloEmpty.
    %       MATLAB's global random stream is not used. With one response all
    %       subsets are solved in one batched PLS1 run (docs/PERFORMANCE.md),
    %       equal to per-subset fits to round-off.
    %       Guide: docs/MODEL_SELECTION.md.
    %
    %   References:
    %       Cai, W., Li, Y. and Shao, X. (2008). A variable selection method
    %         based on uninformative variable elimination for multivariate
    %         calibration of near-infrared spectra. Chemom. Intell. Lab. Syst. 90,
    %         188-194.
    %       Centner, V., Massart, D.L., de Noord, O.E., de Jong, S.,
    %         Vandeginste, B.M. and Sterna, C. (1996). Elimination of
    %         uninformative variables for multivariate calibration. Anal. Chem.
    %         68, 3851-3858.
    %       As in Cai et al., no artificial noise variables are added (Centner
    %       et al. add them to set the cut-off).
    %
    %   Example:
    %       d = patworks.datasets.load("beer");
    %       cal = d.role("calibration");
    %       uve = fit(patworks.featureSelection.MCUVESelector(TopK=40, NumResamples=50), cal);
    %       patworks.plot.regions(uve, cal);
    %
    %   See also CARSSelector, FoldPLSSelector, SPASelector

    properties (SetAccess = private)
        TopK = []
        Threshold = 1
        NumComponents = 2
        Scale = false
        NumResamples = 100
        SampleFraction = 0.75
        Seed = 2300
        GroupField = ""
        ReturnSamples = false
        CoefficientMean = []
        CoefficientSD = []
        ResponseScores = []
        FeatureScores = []
        SampleRows = {}
    end

    methods
        function obj = MCUVESelector(options)
            arguments
                options.TopK double {mustBeFinite, mustBeInteger, mustBePositive} = []
                options.Threshold double {mustBeReal, mustBeFinite, mustBeNonnegative} = []
                options.NumComponents (1,1) double {mustBeInteger, mustBePositive, mustBeFinite} = 2
                options.Scale (1,1) {mustBeA(options.Scale, 'logical')} = false
                options.NumResamples (1,1) double {mustBeInteger, mustBeFinite, mustBeGreaterThanOrEqual(options.NumResamples, 2)} = 100
                options.SampleFraction (1,1) double {mustBeGreaterThan(options.SampleFraction, 0), mustBeLessThan(options.SampleFraction, 1)} = 0.75
                options.Seed (1,1) double {mustBeInteger, mustBeNonnegative, mustBeLessThanOrEqual(options.Seed, 4294967295)} = 2300
                options.GroupField (1,1) string = ""
                options.ReturnSamples (1,1) {mustBeA(options.ReturnSamples, 'logical')} = false
            end
            if (~isempty(options.Threshold) && ~isscalar(options.Threshold)) || ...
                    (~isempty(options.TopK) && (~isscalar(options.TopK) || ~isempty(options.Threshold)))
                error('patworks:featureSelection:MonteCarloCutoff', ...
                    'Choose one TopK count or one score threshold.');
            end
            patworks.featureSelection.internal.resolveGroupUnits( ...
                0, struct(), options.GroupField, 'patworks:featureSelection:MonteCarloGroups');
            obj.TopK = options.TopK;
            if ~isempty(options.Threshold)
                obj.Threshold = options.Threshold;
            end
            obj.NumComponents = options.NumComponents;
            obj.Scale = options.Scale;
            obj.NumResamples = options.NumResamples;
            obj.SampleFraction = options.SampleFraction;
            obj.Seed = options.Seed;
            obj.GroupField = options.GroupField;
            obj.ReturnSamples = options.ReturnSamples;
        end
    end

    methods (Access = protected)
        function obj = fitWithContextCore(obj, X, y, metadata)
            [n, p] = size(X);
            y = patworks.regression.internal.responseMatrix(y, n);
            if ~any(any(y ~= y(1, :)))
                error('patworks:featureSelection:MonteCarloResponse', ...
                    'At least one calibration response must vary.');
            end

            [groups, unitCount] = patworks.featureSelection.internal.resolveGroupUnits( ...
                n, metadata, obj.GroupField, 'patworks:featureSelection:MonteCarloGroups');
            drawCount = min(unitCount - 1, max(1, round(unitCount * obj.SampleFraction)));
            if drawCount < 1
                error('patworks:featureSelection:MonteCarloSamples', ...
                    'At least two independent sampling units are required.');
            end

            stream = RandStream('mt19937ar', 'Seed', obj.Seed);
            model = patworks.regression.PLS( ...
                NumComponents=obj.NumComponents, Scale=obj.Scale);
            coefMean = zeros(size(y, 2), p);
            squaredDeviations = zeros(size(coefMean));
            obj.SampleRows = {};
            if obj.ReturnSamples
                obj.SampleRows = cell(obj.NumResamples, 1);
            end

            batchPlan = patworks.regression.internal.fastPLS1Template(model, X, y);
            fast = size(y, 2) == 1 && batchPlan.Eligible;
            if fast
                [coefMean, squaredDeviations, rowsUsed] = batchedResamples( ...
                    obj, model, X, y, stream, groups, unitCount, drawCount);
                if obj.ReturnSamples
                    obj.SampleRows = rowsUsed;
                end
            else
                for run = 1:obj.NumResamples
                    rows = patworks.featureSelection.internal.sampleUnitRows( ...
                        stream, groups, unitCount, drawCount);
                    block = X(rows, :);
                    response = y(rows, :);
                    varying = any(block ~= block(1, :), 1);
                    varyingY = any(response ~= response(1, :), 1);
                    if min(numel(rows) - 1, nnz(varying)) < obj.NumComponents || ~any(varyingY)
                        error('patworks:featureSelection:MonteCarloRank', ...
                            'Draw %d cannot fit %d components to its varying training data.', ...
                            run, obj.NumComponents);
                    end
                    supportingFit = fit(model, block(:, varying), response(:, varyingY));
                    if supportingFit.MaxStableComponents < obj.NumComponents
                        error('patworks:featureSelection:MonteCarloRank', ...
                            'Draw %d supplied %d stable components of %d requested.', ...
                            run, supportingFit.MaxStableComponents, obj.NumComponents);
                    end
                    slopes = zeros(size(coefMean));
                    slopes(varyingY, varying) = supportingFit.Coef;
                    % Online Welford moment accumulation avoids O(B*Q*P) storage
                    delta = slopes - coefMean;
                    coefMean = coefMean + delta / run;
                    squaredDeviations = squaredDeviations + delta .* (slopes - coefMean);
                    if obj.ReturnSamples
                        obj.SampleRows{run} = rows;
                    end
                end
            end

            obj.CoefficientMean = coefMean;
            obj.CoefficientSD = sqrt(max(0, squaredDeviations) / (obj.NumResamples - 1));
            score = abs(coefMean) ./ obj.CoefficientSD;
            score(obj.CoefficientSD == 0 & coefMean == 0) = 0;
            obj.ResponseScores = score;
            obj.FeatureScores = max(score, [], 1);

            varying = any(X ~= X(1, :), 1);
            mask = patworks.featureSelection.internal.scoreSupportMask( ...
                obj.FeatureScores, obj.Threshold, obj.TopK, varying);
            if ~any(mask)
                error('patworks:featureSelection:MonteCarloEmpty', ...
                    'No wavelength exceeds the requested stability threshold.');
            end
            obj = obj.setMask(mask);
        end
    end
end

function [coefMean, squaredDeviations, rowsUsed] = batchedResamples( ...
        obj, model, X, y, stream, groups, unitCount, drawCount)
    % All draws first (the same stream calls in the same order as the
    % per-draw loop), then one batched PLS1 solve (resamplePLS1); draws
    % that are rank-deficient or near a stability limit are refitted with
    % PLS exactly as before, and errors are raised for the first failing
    % draw in draw order.
    [n, p] = size(X);
    R = obj.NumResamples;
    A = obj.NumComponents;
    rowsUsed = cell(R, 1);
    varyingAll = true(p, R);
    rejected = false(1, R);
    Wt = zeros(n, R);
    for run = 1:R
        rows = patworks.featureSelection.internal.sampleUnitRows( ...
            stream, groups, unitCount, drawCount);
        rowsUsed{run} = rows;
        block = X(rows, :);
        varying = any(block ~= block(1, :), 1);
        response = y(rows);
        varyingAll(:, run) = varying.';
        rejected(run) = min(numel(rows) - 1, nnz(varying)) < A || ...
            ~any(response ~= response(1));
        Wt(rows, run) = 1;
    end
    solved = find(~rejected);
    spec = struct('Scale', obj.Scale, 'Components', A);
    if ~all(varyingAll(:, solved), 'all')
        spec.Mask = varyingAll(:, solved);
    end
    out = patworks.regression.internal.resamplePLS1(X, y, A, Wt(:, solved), spec);
    usable = false(1, R);
    usable(solved) = ~out.Doubtful & out.Stable >= A;
    position = zeros(1, R);
    position(solved) = 1:numel(solved);

    coefMean = zeros(1, p);
    squaredDeviations = zeros(1, p);
    for run = 1:R
        if rejected(run)
            error('patworks:featureSelection:MonteCarloRank', ...
                'Draw %d cannot fit %d components to its varying training data.', ...
                run, A);
        end
        if usable(run)
            slopes = out.Coef(:, position(run), 1).';
        else
            rows = rowsUsed{run};
            varying = varyingAll(:, run).';
            supportingFit = fit(model, X(rows, varying), y(rows));
            if supportingFit.MaxStableComponents < A
                error('patworks:featureSelection:MonteCarloRank', ...
                    'Draw %d supplied %d stable components of %d requested.', ...
                    run, supportingFit.MaxStableComponents, A);
            end
            slopes = zeros(1, p);
            slopes(varying) = supportingFit.Coef;
        end
        delta = slopes - coefMean;
        coefMean = coefMean + delta / run;
        squaredDeviations = squaredDeviations + delta .* (slopes - coefMean);
    end
end
