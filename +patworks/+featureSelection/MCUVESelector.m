classdef MCUVESelector < patworks.featureSelection.internal.Selector
    %MCUVESelector - Rank wavelengths by Monte Carlo UVE stability of PLS slopes
    %   OBJ = MCUVESelector(TopK=K | Threshold=T) repeatedly subsamples
    %   training rows (or Metadata.(GroupField) physical groups) without
    %   replacement, fits PLS, and ranks nonconstant wavelengths by
    %   |mean(slope)| / std(slope) across resamples. The PLS models are
    %   mean-centred only (Scale=false, the default); pass Scale=true to
    %   autoscale them (the default up to 0.18).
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
                error('patworks:selection:MonteCarloCutoff', ...
                    'Choose one TopK count or one score threshold.');
            end
            patworks.featureSelection.internal.resolveGroupUnits( ...
                0, struct(), options.GroupField, 'patworks:selection:MonteCarloGroups');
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
                error('patworks:selection:MonteCarloResponse', ...
                    'At least one calibration response must vary.');
            end

            [groups, unitCount] = patworks.featureSelection.internal.resolveGroupUnits( ...
                n, metadata, obj.GroupField, 'patworks:selection:MonteCarloGroups');
            drawCount = min(unitCount - 1, max(1, round(unitCount * obj.SampleFraction)));
            if drawCount < 1
                error('patworks:selection:MonteCarloSamples', ...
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

            for run = 1:obj.NumResamples
                rows = patworks.featureSelection.internal.sampleUnitRows( ...
                    stream, groups, unitCount, drawCount);
                block = X(rows, :);
                response = y(rows, :);
                varying = any(block ~= block(1, :), 1);
                varyingY = any(response ~= response(1, :), 1);
                if min(numel(rows) - 1, nnz(varying)) < obj.NumComponents || ~any(varyingY)
                    error('patworks:selection:MonteCarloRank', ...
                        'Draw %d cannot fit %d components to its varying training data.', ...
                        run, obj.NumComponents);
                end
                supportingFit = fit(model, block(:, varying), response(:, varyingY));
                if supportingFit.MaxStableComponents < obj.NumComponents
                    error('patworks:selection:MonteCarloRank', ...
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
                error('patworks:selection:MonteCarloEmpty', ...
                    'No wavelength exceeds the requested stability threshold.');
            end
            obj = obj.setMask(mask);
        end
    end
end
