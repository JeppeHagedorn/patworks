classdef CovSelSelector < patworks.featureSelection.internal.Selector
    %CovSelSelector - Pick one wavelength panel for several responses by covariance (CovSel)
    %   OBJ = patworks.featureSelection.CovSelSelector(TopK=K) selects exactly K
    %   wavelengths. FITTED = fit(OBJ,X,Y) centres X and Y and, at each step,
    %   picks the wavelength with the largest sum of squared covariances with
    %   the responses, then projects that wavelength out of all predictors and
    %   responses before the next step. Use it when one panel must serve
    %   several responses; use SPASelector when responses play no role, and
    %   FoldPLSSelector or CARSSelector for one response.
    %
    %   Options:
    %       TopK            - number of wavelengths (default 1; at most min(p, n-1))
    %       ScaleResponses  - divide each centred response by its training SD, so
    %                         units do not decide the balance (default true)
    %       ResponseWeights - weight per response on its squared covariance
    %                         (default []: all 1; 0 leaves a response out)
    %
    %   Properties:
    %       SelectionOrder - the K wavelengths, in the order chosen
    %       Contributions  - K-by-q squared covariance with each response at each step
    %       ResponseScale  - SDs used for the responses (ones when not scaled)
    %       SupportMask    - kept wavelengths; getSupport(FITTED) returns it
    %
    %   Notes:
    %       A shared panel can help some responses and hurt others; check each.
    %       Roger, Palagos, Bertrand and Fernandez-Ahumada (2011), Chemom. Intell.
    %       Lab. Syst. 106, 216-223. Guide: docs/MODEL_SELECTION.md.
    %
    %   Example:
    %       corn = patworks.datasets.load("corn");
    %       m5 = corn.where("Instrument", "m5");          % 80 samples, 4 responses
    %       cs = fit(patworks.featureSelection.CovSelSelector(TopK=10), m5);
    %       cs.SelectionOrder
    %       patworks.plot.regions(cs, m5);
    %
    %   See also SPASelector, CARSSelector, FoldPLSSelector

    properties (SetAccess = private)
        TopK
        ScaleResponses
        ResponseWeights
        ResponseScale = []
        SelectionOrder = []
        Contributions = []
    end

    methods
        function obj = CovSelSelector(options)
            arguments
                options.TopK (1,1) double {mustBeReal, mustBeFinite, mustBePositive, mustBeInteger} = 1
                options.ScaleResponses (1,1) logical = true
                options.ResponseWeights double {mustBeReal, mustBeFinite, mustBeNonnegative} = []
            end
            weights = options.ResponseWeights;
            if ~isempty(weights) && (~isvector(weights) || ~any(weights(:) > 0))
                error('patworks:featureSelection:CovSelWeights', ...
                    'Supply a vector of weights including at least one positive value.');
            end
            obj.TopK = options.TopK;
            obj.ScaleResponses = options.ScaleResponses;
            obj.ResponseWeights = reshape(weights, 1, []);
        end
    end

    methods (Access = protected)
        function obj = fitWithContextCore(obj, X, y, ~)
            [n, p] = size(X);
            y = patworks.regression.internal.responseMatrix(y, n);
            if obj.TopK > min(p, n - 1)
                error('patworks:featureSelection:CovSelRank', ...
                    'TopK exceeds the maximum centered predictor rank.');
            end
            q = size(y, 2);
            weights = obj.ResponseWeights;
            if isempty(weights)
                weights = ones(1, q);
            end
            if numel(weights) ~= q
                error('patworks:featureSelection:CovSelWeights', ...
                    'Supply one response weight per target.');
            end

            X = X - mean(X, 1);
            y = y - mean(y, 1);
            obj.ResponseScale = ones(1, q);
            if obj.ScaleResponses
                obj.ResponseScale = std(y, 0, 1);
                obj.ResponseScale(obj.ResponseScale == 0) = 1;
            end
            y = (y ./ obj.ResponseScale) .* sqrt(weights);

            xNormSq = sum(X.^2, 1);
            originalXNorm = sqrt(xNormSq);
            originalYNorm = norm(y, 'fro');
            if originalYNorm == 0
                error('patworks:featureSelection:CovSelResponse', ...
                    'At least one positively weighted response must vary.');
            end

            tolerance = max([n, p, q]) * eps;
            tolNormSq = (tolerance * originalXNorm).^2;
            threshSq = ((tolerance * originalYNorm / (n - 1)) * originalXNorm).^2;

            mask = false(1, p);
            Q = zeros(n, obj.TopK, 'like', X);
            obj.SelectionOrder = zeros(1, obj.TopK);
            obj.Contributions = zeros(obj.TopK, q);
            covariance = (X.' * y) / (n - 1);

            for k = 1:obj.TopK
                magSq = sum(covariance.^2, 2).';
                if any(~isfinite(magSq))
                    error('patworks:featureSelection:CovSelNumerics', ...
                        'Scale the data or weights to yield finite covariances.');
                end
                column = selectMaxCovColumn(magSq, mask, xNormSq, tolNormSq, threshSq, k);
                basis = Q(:, 1:k - 1);
                [v, vNorm, refresh] = patworks.featureSelection.internal.orthogonalizeColumn( ...
                    X, column, basis, xNormSq(column), originalXNorm(column), tolerance);
                if refresh
                    Xres = X - basis * (basis.' * X);
                    Yres = y - basis * (basis.' * y);
                    xNormSq = sum(Xres.^2, 1);
                    covariance = (Xres.' * Yres) / (n - 1);
                    magSq = sum(covariance.^2, 2).';
                    column = selectMaxCovColumn(magSq, mask, xNormSq, tolNormSq, threshSq, k);
                    v = Xres(:, column);
                    vNorm = norm(v);
                end

                mask(column) = true;
                obj.SelectionOrder(k) = column;
                obj.Contributions(k, :) = covariance(column, :).^2;
                if any(~isfinite(obj.Contributions(k, :)))
                    error('patworks:featureSelection:CovSelNumerics', ...
                        'Rescale the inputs to yield finite squared covariances.');
                end
                direction = v / vNorm;
                Q(:, k) = direction;
                if k < obj.TopK
                    xProj = direction.' * X;
                    yProj = direction.' * y;
                    xNormSq = max(0, xNormSq - xProj.^2);
                    covariance = covariance - (xProj.' * yProj) / (n - 1);
                end
            end
            obj = obj.setMask(mask);
        end
    end
end

function column = selectMaxCovColumn(magSq, mask, xNormSq, tolNormSq, threshSq, k)
    eligible = ~mask & xNormSq > tolNormSq & magSq > threshSq;
    if ~any(eligible)
        error('patworks:featureSelection:CovSelRank', ...
            'No independent predictor with residual covariance remains at step %d.', k);
    end
    magSq(~eligible) = -Inf;
    [~, column] = max(magSq);
end
