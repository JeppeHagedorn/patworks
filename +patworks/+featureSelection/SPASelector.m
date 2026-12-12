classdef SPASelector < patworks.featureSelection.internal.Selector
    %SPASelector - Pick a few variables with as little collinearity as possible (SPA)
    %   OBJ = patworks.featureSelection.SPASelector(NumVariables=K) selects K
    %   variables by the successive projections algorithm (SPA). FITTED =
    %   fit(OBJ,X) centres X, starts at the variable with the largest norm (or
    %   StartIndex) and then repeatedly adds the variable with the largest part
    %   not explained by those already chosen. Responses are not used. Use it
    %   for a small, non-redundant wavelength set (for MLR or a filter
    %   instrument); use CovSelSelector to choose by covariance with the
    %   responses, and FoldPLSSelector for importance in a PLS model.
    %
    %   Options:
    %       NumVariables - number of variables K (default 2; at most min(n-1, p))
    %       StartIndex   - first variable (default []: largest centred norm)
    %
    %   Properties:
    %       ProjectionOrder - the K chosen variables, in the order chosen
    %       ResidualNorms   - norm of each one after projecting out earlier choices
    %       SupportMask     - kept variables; getSupport(FITTED) returns it
    %
    %   Notes:
    %       transform keeps the selected columns in their original order.
    %       A chain that runs out of numerical rank raises
    %       patworks:featureSelection:ProjectionRank. Tune K with gridSearch.
    %
    %   References:
    %       Araujo, M.C.U., Saldanha, T.C.B., Galvao, R.K.H., Yoneyama, T.,
    %         Chame, H.C. and Visani, V. (2001). The successive projections
    %         algorithm for variable selection in spectroscopic multicomponent
    %         analysis. Chemom. Intell. Lab. Syst. 57, 65-73.
    %       The paper runs a chain from every start variable and picks the chain
    %       and K by validation; here one chain from StartIndex is run, so tune
    %       K and StartIndex with gridSearch.
    %
    %   Example:
    %       d = patworks.datasets.load("beer");
    %       cal = d.role("calibration");
    %       spa = fit(patworks.featureSelection.SPASelector(NumVariables=8), cal);
    %       patworks.plot.regions(spa, cal);
    %
    %   See also CovSelSelector, CARSSelector, FoldPLSSelector,
    %   patworks.modelSelection.gridSearch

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
                error('patworks:featureSelection:ProjectionStart', 'Supply one starting column.');
            end
            obj.NumVariables = options.NumVariables;
            obj.StartIndex = options.StartIndex;
        end
    end

    methods (Access = protected)
        function obj = fitCore(obj, X)
            [n, p] = size(X);
            if obj.NumVariables > min(n - 1, p)
                error('patworks:featureSelection:ProjectionRank', ...
                    'Requested more columns than the maximum centered rank.');
            end
            if ~isempty(obj.StartIndex) && obj.StartIndex > p
                error('patworks:featureSelection:ProjectionStart', ...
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
                    error('patworks:featureSelection:ProjectionRank', ...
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
