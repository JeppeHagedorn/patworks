function ds = designSpaceMC(models, specs, options)
    %designSpaceMC - Map the probability that all responses meet their specifications
    %   DS = patworks.doe.designSpaceMC(MODELS, SPECS) simulates the fitted
    %   response surface(s) over a grid of one or two factors and returns, at
    %   each grid point, the probability that every response is inside its
    %   [LSL, USL] specification. Points with probability >= MinProbability
    %   form the design space (ICH Q8). Use it after fitResponseSurface; use
    %   optimizeCandidates when you only need the best settings.
    %
    %   Inputs:
    %       MODELS - ResponseSurfaceModel (one or more response columns) or a
    %                cell of models sharing the same FactorSchema; each needs
    %                DFE >= 1. Models fitted with whole plots or random
    %                blocks are refused, because their errors are not
    %                independent; fixed blocks are fine
    %       SPECS  - M-by-2 [LSL USL] per response (-Inf/Inf for one-sided)
    %
    %   Options:
    %       PlotFactors    - one or two numeric factors to vary, by name or
    %                        index (default the first two non-categorical)
    %       FixedValues    - struct of settings for the other factors (default
    %                        the middle of their bounds, or the first level)
    %       GridSize       - points per factor axis (default 41, 5 to 251)
    %       NumSimulations - Monte Carlo draws (default 5000, at least 100)
    %       Mode           - "predictive" (default; a future batch meets the
    %                        specs) or "mean" (the process mean does)
    %       MinProbability - design-space limit (default 0.90)
    %       ResponseNames  - one name per response (default "CQA 1", ...)
    %       Seed           - seed of the local random stream (default 2300)
    %
    %   Result:
    %       JointProbability    - grid of P(all responses in spec)
    %       MarginalProbability - per response
    %       InDesignSpace, DesignSpaceFraction, BestOperatingPoint (table row)
    %       Axis1, Axis2, Grid1, Grid2, GridTable, PlotFactors, PlotFactorUnits
    %       Feasible            - grid points inside the mixture region (all
    %                             true without mixture factors)
    %       MeanPredictions, PredictionSD, SummaryTable, Specs, Mode, Seed
    %
    %   Notes:
    %       Draws assume Gaussian errors with constant (co)variance, independent
    %       across runs: Bayesian draws under the noninformative prior of the
    %       coefficients and the residual (co)variance. The responses of one
    %       ResponseSurfaceModel, measured on the same runs, are drawn jointly
    %       with their residual covariance (Peterson 2004, J. Qual. Technol.
    %       36, 139-153): Sigma ~ inverse Wishart(residual SSCP, DFE), so a
    %       predicted run follows a multivariate t with DFE - q + 1 degrees
    %       of freedom. Responses in different models (cell input) are still drawn
    %       independently: give correlated CQAs measured on the same runs to
    %       one model. A singular residual covariance or DFE < q falls back
    %       to independent draws with a warning.
    %       Mixtures: in each group the factors that are neither plotted nor in
    %       FixedValues share 1 - (sum of the others) in proportion to the
    %       middle of their bounds, so every grid point sums to one. Points
    %       where that breaks a bound are outside the mixture region: Feasible
    %       is false there and their probabilities are 0.
    %       The parameter uncertainty uses the fitted model's QR factor
    %       (exact inv(X'X)); it is never approximated.
    %       Memory: a logical array of grid points by NumSimulations, plus a
    %       few 32 MB blocks for a model with one response. The q responses
    %       of one model are drawn together and need q double arrays of
    %       that size (0.8 GB for two responses, GridSize=101 and 5000
    %       simulations).
    %
    %   Example:
    %       factors = patworks.doe.FactorSchema(["Temperature","pH"], Bounds=[20 80; 4 8]);
    %       plan = patworks.doe.design(factors, Replicates=2);
    %       runs = plan.PhysicalRuns;
    %       y = 2 + 0.05*runs.Temperature - 0.3*runs.pH + 0.1*sin((1:height(runs)).');
    %       model = patworks.doe.fitResponseSurface(factors, runs, y);
    %       ds = patworks.doe.designSpaceMC(model, [1 Inf], GridSize=21, NumSimulations=500);
    %       disp(ds.DesignSpaceFraction)
    %       patworks.plotting.plotDesignSpace(ds, Visible="off");
    %
    %   See also fitResponseSurface, optimizeCandidates, patworks.plotting.plotDesignSpace

    arguments
        models
        specs (:,2) double {mustBeReal}
        options.PlotFactors = []
        options.FixedValues (1,1) struct = struct()
        options.GridSize (1,1) double {mustBeInteger,mustBeGreaterThanOrEqual(options.GridSize,5),mustBeLessThanOrEqual(options.GridSize,251)} = 41
        options.NumSimulations (1,1) double {mustBeInteger,mustBeGreaterThanOrEqual(options.NumSimulations,100)} = 5000
        options.Mode (1,1) string {mustBeMember(options.Mode,["predictive","mean"])} = "predictive"
        options.MinProbability (1,1) double {mustBeGreaterThan(options.MinProbability,0),mustBeLessThan(options.MinProbability,1)} = 0.90
        options.ResponseNames string = strings(0,1)
        options.Seed (1,1) double {mustBeInteger,mustBeNonnegative,mustBeLessThanOrEqual(options.Seed,4294967295)} = 2300
    end

    if isa(models, 'patworks.doe.ResponseSurfaceModel') && isscalar(models)
        modelList = {models};
    elseif iscell(models) && ~isempty(models) && ...
            all(cellfun(@(m) isa(m, 'patworks.doe.ResponseSurfaceModel') && isscalar(m), models))
        modelList = models(:).';
    else
        error('patworks:doe:InvalidModels', ...
            'Supply a ResponseSurfaceModel or a nonempty cell array of ResponseSurfaceModel objects.');
    end

    if any(isnan(specs), 'all') || any(specs(:,1) >= specs(:,2))
        error('patworks:doe:InvalidSpecs', ...
            'SPECS must be an M-by-2 [LSL, USL] matrix with LSL < USL (-Inf/+Inf allowed).');
    end

    schema = modelList{1}.Schema;
    factorNames = string(schema.Names(:));
    nFactors = numel(factorNames);

    % Count total CQA responses across models
    cqaCounts = cellfun(@(m) size(m.Coefficients, 2), modelList);
    totalCQAs = sum(cqaCounts);
    if size(specs, 1) ~= totalCQAs
        error('patworks:doe:SpecCountMismatch', ...
            'SPECS has %d rows, but supplied models contain %d total responses.', size(specs, 1), totalCQAs);
    end
    for mIdx = 1:numel(modelList)
        if modelList{mIdx}.ErrorStructure.Type == "mixed"
            error('patworks:doe:MixedModelNotSupported', ...
                ['designSpaceMC draws independent errors; model %d was fitted with whole plots ' ...
                 'or random blocks. Use its predict method with Interval="prediction".'], mIdx);
        end
        if modelList{mIdx}.DFE < 1
            error('patworks:doe:InsufficientDFE', ...
                'Model %d has zero residual degrees of freedom; posterior uncertainty requires DFE >= 1.', mIdx);
        end
        if ~isequal(string(modelList{mIdx}.Schema.Names(:)), factorNames)
            error('patworks:doe:SchemaMismatch', 'All ResponseSurfaceModel objects must share identical FactorSchema names.');
        end
    end

    if isempty(options.ResponseNames)
        cqaNames = "CQA " + string(1:totalCQAs);
    else
        if numel(options.ResponseNames) ~= totalCQAs
            error('patworks:doe:ResponseNames', 'ResponseNames must have one label per CQA (%d).', totalCQAs);
        end
        cqaNames = reshape(options.ResponseNames, 1, []);
    end

    % Resolve 1-D or 2-D grid factors
    if isempty(options.PlotFactors)
        contIdx = find(schema.Types ~= "categorical");
        if numel(contIdx) == 1
            plotIdx = contIdx(1);
        elseif numel(contIdx) >= 2
            plotIdx = contIdx(1:2);
        else
            plotIdx = 1:min(2, nFactors);
        end
    elseif isnumeric(options.PlotFactors)
        plotIdx = reshape(double(options.PlotFactors), 1, []);
        if any(plotIdx < 1 | plotIdx > nFactors | fix(plotIdx) ~= plotIdx) || numel(unique(plotIdx)) ~= numel(plotIdx)
            error('patworks:doe:InvalidPlotFactors', 'PlotFactors indices must be distinct integers in 1..%d.', nFactors);
        end
    else
        reqNames = reshape(string(options.PlotFactors), 1, []);
        [tf, plotIdx] = ismember(reqNames, factorNames);
        if ~all(tf) || numel(unique(plotIdx)) ~= numel(plotIdx)
            error('patworks:doe:InvalidPlotFactors', 'PlotFactors must name distinct schema factors.');
        end
    end
    if numel(plotIdx) > 2 || isempty(plotIdx) || any(schema.Types(plotIdx) == "categorical")
        error('patworks:doe:InvalidPlotFactors', 'PlotFactors must specify one or two numeric factors.');
    end

    G = options.GridSize;
    is2D = numel(plotIdx) == 2;
    f1Idx = plotIdx(1);
    axis1 = linspace(schema.Bounds(f1Idx, 1), schema.Bounds(f1Idx, 2), G);
    if is2D
        f2Idx = plotIdx(2);
        axis2 = linspace(schema.Bounds(f2Idx, 1), schema.Bounds(f2Idx, 2), G);
        [X1Grid, X2Grid] = meshgrid(axis1, axis2);
        nGrid = numel(X1Grid);
    else
        axis2 = [];
        X1Grid = axis1(:);
        X2Grid = [];
        nGrid = G;
    end

    % Build table of physical factor settings across the grid
    cols = cell(1, nFactors);
    for f = 1:nFactors
        fname = char(factorNames(f));
        if f == plotIdx(1)
            cols{f} = X1Grid(:);
        elseif is2D && f == plotIdx(2)
            cols{f} = X2Grid(:);
        elseif isfield(options.FixedValues, fname)
            val = options.FixedValues.(fname);
            cols{f} = repmat(val, nGrid, 1);
        else
            kind = schema.Types(f);
            if kind == "categorical"
                levels = schema.Levels{f};
                cols{f} = repmat(levels(1), nGrid, 1);
            else
                mid = 0.5 * (schema.Bounds(f, 1) + schema.Bounds(f, 2));
                cols{f} = repmat(mid, nGrid, 1);
            end
        end
    end
    % Mixture closure: in each mixture group the factors that are neither
    % plotted nor fixed share the remainder 1 - (sum of the others) in
    % proportion to the middle of their bounds. Grid points where that
    % breaks a bound lie outside the mixture region: they are evaluated at
    % a feasible placeholder and reported with probability 0.
    [cols, feasible] = closeMixtures(schema, cols, plotIdx, options.FixedValues, nGrid);
    if ~any(feasible)
        error('patworks:doe:InfeasibleMixture', ...
            'No grid point satisfies the mixture sum and bounds; pass FixedValues for the mixture factors.');
    end
    if ~all(feasible)
        placeholder = find(feasible, 1);
        for f = 1:nFactors
            cols{f}(~feasible) = cols{f}(placeholder);
        end
    end
    gridTable = table(cols{:}, 'VariableNames', cellstr(factorNames));

    B = options.NumSimulations;
    stream = patworks.internal.mcStreams(options.Seed, 1);
    jointMask = true(nGrid, B);
    marginalProb = zeros(nGrid, totalCQAs);
    meanPred = zeros(nGrid, totalCQAs);
    sdPred = zeros(nGrid, totalCQAs);

    cqaCursor = 0;
    includeNoise = (options.Mode == "predictive");
    % Draws are formed in blocks of simulations (columns) of about 32 MiB.
    % randn fills its columns in order, so blocks give the same draws as one
    % grid-by-NumSimulations call.
    blockColumns = max(1, floor(32 * 2^20 / (8 * nGrid)));

    for mIdx = 1:numel(modelList)
        mdl = modelList{mIdx};
        q = size(mdl.Coefficients, 2);
        Xdes = patworks.doe.modelMatrix(mdl.Schema, gridTable, Model=mdl.Model, Terms=mdl.Terms);
        % The fitted model's own QR factor: inv(X'X) = Rinv*Rinv', so the
        % leverage of grid row x is ||x*Rinv||^2.
        pTerms = size(Xdes, 2);
        Rinv = inverseRFactor(mdl);
        if size(Rinv, 1) ~= pTerms
            error('patworks:doe:DesignCovariance', ...
                'The model''s R factor does not match its %d model terms.', pTerms);
        end
        projGrid = Xdes * Rinv; % nGrid x pTerms
        yHatBase = Xdes * mdl.Coefficients; % nGrid x q
        dof = mdl.DFE;

        Ls = [];
        if q > 1
            Ls = residualFactor(mdl, dof);
            if isempty(Ls)
                warning('patworks:doe:IndependentResponses', ...
                    ['Model %d: the residual covariance of its %d responses is singular or ' ...
                     'DFE < %d; its responses are drawn independently.'], mIdx, q, q);
            end
        end

        if isempty(Ls)
            for r = 1:q
                cqaCursor = cqaCursor + 1;
                s2 = mdl.ResidualVariance(r);
                % Exact Inv-Chi2 draws for sigma^2: dof * s2 / chi2(dof)
                chi2Draws = sum(randn(stream, dof, B).^2, 1); % 1 x B
                sigmaDraws = sqrt((dof * s2) ./ max(chi2Draws, realmin)); % 1 x B
                % Parameter uncertainty draws: (projGrid * Z_beta) .* sigmaDraws
                Zbeta = randn(stream, pTerms, B);
                tally = zeros(nGrid, 3);
                for start = 1:blockColumns:B
                    block = start:min(start + blockColumns - 1, B);
                    drawsBlock = yHatBase(:, r) + (projGrid * Zbeta(:, block)) .* sigmaDraws(block);
                    if includeNoise
                        drawsBlock = drawsBlock + randn(stream, nGrid, numel(block)) .* sigmaDraws(block);
                    end
                    [tally, inSpec] = addDraws(tally, drawsBlock, yHatBase(:, r), specs(cqaCursor, :));
                    jointMask(:, block) = jointMask(:, block) & inSpec;
                end
                [marginalProb(:, cqaCursor), meanPred(:, cqaCursor), sdPred(:, cqaCursor)] = ...
                    summarizeTally(tally, yHatBase(:, r), B);
            end
        else
            % Responses of one model share its runs: draw them jointly
            % (Peterson 2004). Sigma ~ inverse Wishart(S, DFE) with S the
            % residual SSCP matrix, B ~ matrix normal(Bhat, inv(X'X), Sigma)
            % and, in predictive mode, a new run's error ~ N(0, Sigma). With
            % one response this is the scaled inverse chi-square draw above.
            factors = inverseWishartFactors(stream, Ls, dof, B); % q x q x B
            % One cell per response and block: a block is updated as a whole,
            % without copying columns out of and into a larger array.
            starts = 1:blockColumns:B;
            draws = cell(q, numel(starts));
            for k = 1:q
                Zbeta = randn(stream, pTerms, B);
                for j = 1:numel(starts)
                    block = starts(j):min(starts(j) + blockColumns - 1, B);
                    common = projGrid * Zbeta(:, block);
                    if includeNoise
                        common = common + randn(stream, nGrid, numel(block));
                    end
                    for r = 1:q
                        share = common .* reshape(factors(r, k, block), 1, []);
                        if k == 1
                            draws{r, j} = yHatBase(:, r) + share;
                        else
                            draws{r, j} = draws{r, j} + share;
                        end
                    end
                end
            end
            for r = 1:q
                cqaCursor = cqaCursor + 1;
                tally = zeros(nGrid, 3);
                for j = 1:numel(starts)
                    block = starts(j):min(starts(j) + blockColumns - 1, B);
                    [tally, inSpec] = addDraws(tally, draws{r, j}, yHatBase(:, r), specs(cqaCursor, :));
                    jointMask(:, block) = jointMask(:, block) & inSpec;
                    draws{r, j} = [];
                end
                [marginalProb(:, cqaCursor), meanPred(:, cqaCursor), sdPred(:, cqaCursor)] = ...
                    summarizeTally(tally, yHatBase(:, r), B);
            end
        end
    end

    jointMask(~feasible, :) = false;
    marginalProb(~feasible, :) = 0;
    meanPred(~feasible, :) = NaN;
    sdPred(~feasible, :) = NaN;
    jointProbVec = mean(jointMask, 2);
    inDSVec = jointProbVec >= options.MinProbability;

    if is2D
        shape = [G, G];
        jointProb = reshape(jointProbVec, shape);
        inDS = reshape(inDSVec, shape);
        margShaped = reshape(marginalProb, [G, G, totalCQAs]);
    else
        jointProb = jointProbVec;
        inDS = inDSVec;
        margShaped = marginalProb;
    end

    [~, bestFlatIdx] = max(jointProbVec);
    bestPoint = gridTable(bestFlatIdx, :);
    bestPoint.JointProbability = jointProbVec(bestFlatIdx);

    summaryTbl = table(cqaNames(:), specs(:,1), specs(:,2), ...
        mean(marginalProb, 1).', min(marginalProb, [], 1).', max(marginalProb, [], 1).', ...
        'VariableNames', {'CQA','LSL','USL','MeanGridCompliance','MinGridCompliance','MaxGridCompliance'});

    ds = struct( ...
        'JointProbability', jointProb, ...
        'MarginalProbability', margShaped, ...
        'InDesignSpace', inDS, ...
        'DesignSpaceFraction', mean(inDSVec), ...
        'MinProbability', options.MinProbability, ...
        'Mode', options.Mode, ...
        'NumSimulations', B, ...
        'PlotFactors', factorNames(plotIdx), ...
        'PlotFactorUnits', resolveFactorUnits(schema, plotIdx), ...
        'Axis1', axis1, ...
        'Axis2', axis2, ...
        'Grid1', X1Grid, ...
        'Grid2', X2Grid, ...
        'GridTable', gridTable, ...
        'Feasible', reshapeGrid(feasible, is2D, G), ...
        'MeanPredictions', meanPred, ...
        'PredictionSD', sdPred, ...
        'BestOperatingPoint', bestPoint, ...
        'ResponseNames', cqaNames, ...
        'Specs', specs, ...
        'SummaryTable', summaryTbl, ...
        'Seed', options.Seed);
end

function [tally, inSpec] = addDraws(tally, draws, center, spec)
    % Add a block of draws to the sums per grid point: draws inside the
    % specification, deviations from the fitted value and their squares.
    % Sums of the draws themselves would lose digits.
    inSpec = draws >= spec(1) & draws <= spec(2);
    deviation = draws - center;
    tally = tally + [sum(inSpec, 2), sum(deviation, 2), sum(deviation.^2, 2)];
end

function [probability, average, spread] = summarizeTally(tally, center, B)
    probability = tally(:, 1) / B;
    average = center + tally(:, 2) / B;
    spread = sqrt(max(tally(:, 3) - tally(:, 2).^2 / B, 0, 'includenan') / (B - 1));
end

function Ls = residualFactor(mdl, dof)
    % Lower Cholesky factor of the residual SSCP matrix S, scaled so that
    % diag(S) = DFE * ResidualVariance; empty when S is singular or the
    % inverse Wishart needs more degrees of freedom (DFE < q).
    q = size(mdl.Coefficients, 2);
    Ls = [];
    if dof < q || isempty(mdl.Residuals) || size(mdl.Residuals, 2) ~= q
        return
    end
    S = mdl.Residuals.' * mdl.Residuals;
    scale = sqrt(diag(S));
    if any(~isfinite(scale)) || any(scale <= 0)
        return
    end
    correlation = S ./ (scale * scale.');
    correlation = (correlation + correlation.') / 2;
    correlation(1:q+1:end) = 1;
    target = sqrt(dof * reshape(mdl.ResidualVariance, [], 1));
    S = correlation .* (target * target.');
    [Ls, flag] = chol(S, 'lower');
    if flag ~= 0 || rcond(correlation) < 1e-12
        Ls = [];
    end
end

function K = inverseWishartFactors(stream, Ls, dof, B)
    % Draws Sigma_b ~ inverse Wishart(S = Ls*Ls', dof) as K_b*K_b' with
    % K_b = Ls / A_b', where A_b is the Bartlett factor of a standard
    % Wishart(I, dof): A_ii^2 ~ chi2(dof - i + 1), A_ij ~ N(0,1) for i > j
    % (Bartlett 1933). Then inv(Sigma_b) = Ls'\(A_b*A_b')/Ls ~ Wishart(inv(S), dof).
    q = size(Ls, 1);
    A = zeros(q, q, B);
    for i = 1:q
        A(i, i, :) = reshape(sqrt(max(sum(randn(stream, dof - i + 1, B).^2, 1), realmin)), 1, 1, B);
    end
    below = find(tril(true(q), -1));
    if ~isempty(below)
        values = randn(stream, numel(below), B);
        for index = 1:numel(below)
            [i, j] = ind2sub([q q], below(index));
            A(i, j, :) = reshape(values(index, :), 1, 1, B);
        end
    end
    K = zeros(q, q, B);
    for b = 1:B
        K(:, :, b) = Ls / A(:, :, b).';
    end
end

function [cols, feasible] = closeMixtures(schema, cols, plotIdx, fixedValues, nGrid)
    % Give the free mixture factors of each group the remainder of the unit
    % sum, in proportion to the middle of their bounds; flag grid points
    % where a mixture factor leaves its bounds.
    feasible = true(nGrid, 1);
    names = string(schema.Names(:));
    mixIdx = find(schema.Types == "mixture");
    if isempty(mixIdx)
        return
    end
    groups = unique(schema.MixtureGroups(mixIdx), 'stable');
    for g = 1:numel(groups)
        members = reshape(mixIdx(schema.MixtureGroups(mixIdx) == groups(g)), 1, []);
        isFixed = false(1, numel(members));
        if isstruct(fixedValues)
            isFixed = reshape(isfield(fixedValues, cellstr(names(members))), 1, []);
        end
        isFree = ~ismember(members, plotIdx) & ~isFixed;
        free = members(isFree);
        given = members(~isFree);
        if ~isempty(free)
            total = zeros(nGrid, 1);
            for k = given
                total = total + double(cols{k});
            end
            middles = mean(schema.Bounds(free, :), 2).';
            if sum(middles) > 0
                weights = middles / sum(middles);
            else
                weights = ones(1, numel(free)) / numel(free);
            end
            remainder = 1 - total;
            for idx = 1:numel(free)
                cols{free(idx)} = remainder * weights(idx);
            end
        end
        tolerance = 1e-10;
        for k = members
            value = double(cols{k});
            feasible = feasible & value >= schema.Bounds(k, 1) - tolerance & ...
                value <= schema.Bounds(k, 2) + tolerance;
        end
        groupSum = zeros(nGrid, 1);
        for k = members
            groupSum = groupSum + double(cols{k});
        end
        feasible = feasible & abs(groupSum - 1) <= tolerance;
    end
end

function value = reshapeGrid(vector, is2D, G)
    if is2D
        value = reshape(vector, [G, G]);
    else
        value = vector;
    end
end

function units = resolveFactorUnits(schema, plotIdx)
    if ~isempty(schema.Units) && numel(schema.Units) >= max(plotIdx)
        units = reshape(string(schema.Units(plotIdx)), 1, []);
    else
        units = repmat("", 1, numel(plotIdx));
    end
end
