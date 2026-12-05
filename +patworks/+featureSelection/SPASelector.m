classdef SPASelector < patworks.featureSelection.internal.Selector
    %SPASelector - Select nonredundant calibration columns via SPA
    %   FITTED = fit(SPASelector(NumVariables=K), X) builds a successive-
    %   projections chain on centered training data, starting at StartIndex
    %   (or largest column norm) and selecting maximum orthogonal residual
    %   norms at each step.
    %
    %   See also CovSelSelector, FoldPLSSelector, patworks.modelSelection.gridSearch

    properties (SetAccess = private)
        NumVariables = 2
        StartIndex = []
        ProjectionOrder = []
        ResidualNorms = []
    end

    methods
        function obj = SPASelector(options)
            arguments
                options.NumVariables (1,1) double {mustBeInteger, mustBePositive, mustBeFinite} = 2
                options.StartIndex double {mustBeInteger, mustBePositive, mustBeFinite} = []
            end
            if ~isempty(options.StartIndex) && ~isscalar(options.StartIndex)
                error('patworks:selection:ProjectionStart', 'Supply one starting column.');
            end
            obj.NumVariables = options.NumVariables;
            obj.StartIndex = options.StartIndex;
        end
    end

    methods (Access = protected)
        function obj = fitCore(obj, X)
            [n, p] = size(X);
            if obj.NumVariables > min(n - 1, p)
                error('patworks:selection:ProjectionRank', ...
                    'Requested more columns than the maximum centered rank.');
            end
            if ~isempty(obj.StartIndex) && obj.StartIndex > p
                error('patworks:selection:ProjectionStart', ...
                    'Starting column exceeds the predictor width.');
            end

            Xc = X - mean(X, 1);
            normSq = sum(Xc.^2, 1);
            initialNorms = sqrt(normSq);
            threshold = max(n, p) * eps(max(initialNorms));
            chosen = false(1, p);
            Q = zeros(n, obj.NumVariables, 'like', Xc);
            obj.ProjectionOrder = zeros(1, obj.NumVariables);
            obj.ResidualNorms = zeros(1, obj.NumVariables);

            for k = 1:obj.NumVariables
                normSq(chosen) = -Inf;
                if k == 1 && ~isempty(obj.StartIndex)
                    column = obj.StartIndex;
                else
                    [~, column] = max(normSq);
                end
                basis = Q(:, 1:k - 1);
                [v, exactNorm, refresh] = patworks.featureSelection.internal.orthogonalizeColumn( ...
                    Xc, column, basis, normSq(column), initialNorms(column), -1);
                if refresh
                    residual = Xc - basis * (basis.' * Xc);
                    normSq = sum(residual.^2, 1);
                    normSq(chosen) = -Inf;
                    [~, column] = max(normSq);
                    v = residual(:, column);
                    exactNorm = norm(v);
                end
                if exactNorm <= threshold
                    error('patworks:selection:ProjectionRank', ...
                        'The requested chain exceeds the available numerical rank or starts at a constant band.');
                end

                chosen(column) = true;
                obj.ProjectionOrder(k) = column;
                obj.ResidualNorms(k) = exactNorm;
                direction = v / exactNorm;
                Q(:, k) = direction;
                if k < obj.NumVariables
                    proj = direction.' * Xc;
                    normSq = max(0, normSq - proj.^2);
                end
            end
            obj = obj.setMask(chosen);
        end
    end
end
