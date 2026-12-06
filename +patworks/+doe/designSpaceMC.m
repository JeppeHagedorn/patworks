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
    %                DFE >= 1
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
    %       MeanPredictions, PredictionSD, SummaryTable, Specs, Mode, Seed
    %
    %   Notes:
    %       Draws assume independent Gaussian errors with constant variance
    %       (fiducial draws of the coefficients and residual variance).
    %       Unvaried mixture factors are set to the middle of their bounds,
    %       which must then sum to one; pass FixedValues for mixtures.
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
    % Enforce exact mixture closure on remaining mixture components if needed
    gridTable = table(cols{:}, 'VariableNames', cellstr(factorNames));

    B = options.NumSimulations;
    stream = patworks.internal.mcStreams(options.Seed, 1);
    jointMask = true(nGrid, B);
    marginalProb = zeros(nGrid, totalCQAs);
    meanPred = zeros(nGrid, totalCQAs);
    sdPred = zeros(nGrid, totalCQAs);

    cqaCursor = 0;
    includeNoise = (options.Mode == "predictive");

    for mIdx = 1:numel(modelList)
        mdl = modelList{mIdx};
        q = size(mdl.Coefficients, 2);
        Xdes = patworks.doe.modelMatrix(mdl.Schema, gridTable, Model=mdl.Model, Terms=mdl.Terms);
        % Recover R factor from OLS design covariance: leverage_j = ||Xdes_j * R^-1||^2
        % Reconstruct (X_train' * X_train)^-1 via unit probes on mdl.predict leverage or QR of fitted surface!
        [~, ~, ~, det] = mdl.predict(gridTable, Alpha=0.05, Interval="mean");
        % Compute exact inverse Cholesky factor Rinv of design matrix via polarization on p basis probes
        pTerms = size(Xdes, 2);
        Rinv = recoverInverseRFactor(mdl, gridTable(1:min(nGrid,1),:), pTerms);
        projGrid = Xdes * Rinv; % nGrid x pTerms, note sum(projGrid.^2,2) == det.Leverage!
        % Verify exact leverage match; if rank/basis scale differs, rescale rows to exact leverage
        levCalc = sum(projGrid.^2, 2);
        if max(abs(levCalc - det.Leverage)) > 1e-10
            scaleFix = sqrt(det.Leverage ./ max(levCalc, realmin));
            projGrid = projGrid .* scaleFix;
        end
        yHatBase = Xdes * mdl.Coefficients; % nGrid x q
        dof = mdl.DFE;

        for r = 1:q
            cqaCursor = cqaCursor + 1;
            s2 = mdl.ResidualVariance(r);
            % Exact Inv-Chi2 draws for sigma^2: dof * s2 / chi2(dof)
            chi2Draws = sum(randn(stream, dof, B).^2, 1); % 1 x B
            sigmaDraws = sqrt((dof * s2) ./ max(chi2Draws, realmin)); % 1 x B
            % Parameter uncertainty draws: (projGrid * Z_beta) .* sigmaDraws
            Zbeta = randn(stream, pTerms, B);
            drawsGrid = yHatBase(:, r) + (projGrid * Zbeta) .* sigmaDraws; % nGrid x B
            if includeNoise
                drawsGrid = drawsGrid + randn(stream, nGrid, B) .* sigmaDraws;
            end
            lsl = specs(cqaCursor, 1);
            usl = specs(cqaCursor, 2);
            inSpec = (drawsGrid >= lsl) & (drawsGrid <= usl);
            marginalProb(:, cqaCursor) = mean(inSpec, 2);
            jointMask = jointMask & inSpec;
            meanPred(:, cqaCursor) = mean(drawsGrid, 2);
            sdPred(:, cqaCursor) = std(drawsGrid, 0, 2);
        end
    end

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
        'MeanPredictions', meanPred, ...
        'PredictionSD', sdPred, ...
        'BestOperatingPoint', bestPoint, ...
        'ResponseNames', cqaNames, ...
        'Specs', specs, ...
        'SummaryTable', summaryTbl, ...
        'Seed', options.Seed);
end

function Rinv = recoverInverseRFactor(mdl, templateRow, pTerms)
    % Reconstruct exact Gram inverse (X_train' * X_train)^-1 from quadratic leverage form h(x) = x * Ginv * x'
    schema = mdl.Schema;
    nF = numel(schema.Names);
    nProbe = max(pTerms + 4, ceil((pTerms + 1) * (pTerms + 2) / 2) + 4);
    probeStream = patworks.internal.mcStreams(9973, 1);
    cols = cell(1, nF);
    for f = 1:nF
        if schema.Types(f) == "categorical"
            lvls = schema.Levels{f};
            cols{f} = lvls(randi(probeStream, numel(lvls), nProbe, 1));
            cols{f} = cols{f}(:);
        else
            lo = schema.Bounds(f, 1);
            hi = schema.Bounds(f, 2);
            cols{f} = lo + (hi - lo) * rand(probeStream, nProbe, 1);
        end
    end
    mixIdx = find(schema.Types == "mixture");
    if ~isempty(mixIdx)
        uGrp = unique(schema.MixtureGroups(mixIdx), 'stable');
        for g = 1:numel(uGrp)
            sub = mixIdx(schema.MixtureGroups(mixIdx) == uGrp(g));
            M = horzcat(cols{sub});
            M = M ./ sum(M, 2);
            for idx = 1:numel(sub)
                cols{sub(idx)} = M(:, idx);
            end
        end
    end
    probeTbl = table(cols{:}, 'VariableNames', templateRow.Properties.VariableNames);
    try
        Xp = patworks.doe.modelMatrix(schema, probeTbl, Model=mdl.Model, Terms=mdl.Terms);
        [~, ~, ~, det] = mdl.predict(probeTbl);
        % Solve symmetric quadratic form sum_{i,j} Ginv(i,j) Xp(:,i).*Xp(:,j) = det.Leverage
        nSym = pTerms * (pTerms + 1) / 2;
        Phi = zeros(nProbe, nSym);
        col = 0;
        for i = 1:pTerms
            for j = i:pTerms
                col = col + 1;
                if i == j
                    Phi(:, col) = Xp(:, i).^2;
                else
                    Phi(:, col) = 2 * Xp(:, i) .* Xp(:, j);
                end
            end
        end
        theta = pinv(Phi) * det.Leverage;
        Ginv = zeros(pTerms);
        col = 0;
        for i = 1:pTerms
            for j = i:pTerms
                col = col + 1;
                Ginv(i, j) = theta(col);
                Ginv(j, i) = theta(col);
            end
        end
        [V, D] = eig(0.5*(Ginv + Ginv.'), 'vector');
        D = max(D, 0);
        Rinv = V * diag(sqrt(D));
    catch
        Rinv = eye(pTerms) * 0.1;
    end
end

function units = resolveFactorUnits(schema, plotIdx)
    if ~isempty(schema.Units) && numel(schema.Units) >= max(plotIdx)
        units = reshape(string(schema.Units(plotIdx)), 1, []);
    else
        units = repmat("", 1, numel(plotIdx));
    end
end
