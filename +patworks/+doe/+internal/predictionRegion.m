function region = predictionRegion(schema, modelInfo, options)
    %predictionRegion - Describe the settings a plan should predict well at
    %   REGION = predictionRegion(SCHEMA, MODELINFO) describes the region over
    %   which the prediction variance is averaged: the feasible settings of the
    %   factors in SCHEMA, each equally likely. MODELINFO is the second output
    %   of modelMatrix and states the model terms. The average variance of a
    %   plan with model matrix C is trace(inv(C'*C)*B) with B = REGION.Moments.
    %
    %   Options:
    %       ConstraintFcn  - function that maps a table of settings to one
    %                        logical value per row; cuts the region (default [])
    %       PredictionRuns - table of settings that replaces the region; a
    %                        repeated row counts as often as it is listed
    %                        (default none)
    %       MixtureDegree  - lattice degree of the candidate grid, where the
    %                        grid uses a mixture lattice (default 3)
    %       FallbackRuns   - table of settings used as the region when the
    %                        feasible region cannot be described otherwise
    %                        (default none)
    %       Sample         - describe the region by points also when its
    %                        moments are known exactly, for quantities that
    %                        need the points themselves (default false)
    %
    %   Result:
    %       Source      - where B comes from, the first of these that applies:
    %                     "prediction-runs" the listed settings
    %                     "analytic"        exact moments: no constraint and
    %                                       every mixture part free in [0, 1];
    %                                       not with Sample=true
    %                     "sampled"         uniform sample of the region
    %                     "candidate-grid"  feasible points of candidateGrid,
    %                                       with the lattice for mixtures
    %                     "candidates"      FallbackRuns
    %                     "plan-runs"       nothing found; Moments is empty and
    %                                       planDiagnostics uses the plan's runs
    %       NumPoints   - settings behind B (0 when analytic)
    %       Moments, MomentRank - B and its rank
    %       Rows        - model rows of those settings (none when analytic)
    %       Settings    - table of those physical settings, one row per row of
    %                     Rows (no rows when analytic, or when nothing is found)
    %       CheckRows   - model rows at which to look for the largest variance
    %       CheckSource - their origin: "prediction-runs", or "grid", "sample"
    %                     and "candidates" joined by "+"
    %       NumCheckPoints
    %       NumDraws, NumConstraintRows - random draws made, and how many of
    %                     them were sent through ConstraintFcn
    %
    %   Notes:
    %       The candidate Levels of a continuous factor do not restrict the
    %       region; its bounds do.
    %       The grid of the check points holds the vertices and the edge and
    %       face centroids of a mixture with bounds, or its lattice when these
    %       are too many. For a model that is linear in the parts the variance
    %       is convex and therefore largest at a vertex. An average over
    %       vertices would favor the boundary, so the source "candidate-grid"
    %       takes the lattice, which then joins the check points.
    %       The sample uses its own random stream with a fixed seed, so it is
    %       the same on every call and no other stream moves. It holds 20000
    %       points, or fewer (2000 at least) when 2e6 draws or 200000 rows
    %       through ConstraintFcn give no more. It stops after any batch of
    %       20000 draws that shows that 2000 are out of reach.
    %       ConstraintFcn is called on tables of at most 20000 rows: fewer than
    %       220000 sampled rows and at most 20000 rows of the grid, twice that
    %       for a bounded mixture that cannot be sampled. When it
    %       raises an error or returns another shape there, those points are
    %       not used; the region itself never raises because of the constraint
    %       or the grid.
    %
    %   References:
    %     Hardin, R.H. and Sloane, N.J.A. (1993). A new approach to the
    %       construction of optimal designs. J. Stat. Planning and Inference
    %       37, 339-369.
    %     Devroye, L. (1986). Non-Uniform Random Variate Generation. Springer,
    %       chapter 5 (normalised exponentials are uniform on the simplex).
    %
    %   See also planDiagnostics, candidateGrid, patworks.doe.diagnostics
    arguments
        schema (1,1) patworks.doe.FactorSchema
        modelInfo (1,1) struct
        options.ConstraintFcn = []
        options.PredictionRuns {mustBeA(options.PredictionRuns, 'table')} = table()
        options.MixtureDegree (1,1) double {mustBeInteger, mustBePositive} = 3
        options.FallbackRuns {mustBeA(options.FallbackRuns, 'table')} = table()
        options.Sample (1,1) logical = false
    end
    noRows = zeros(0, size(modelInfo.Terms, 1));
    region = struct('Source', "plan-runs", 'NumPoints', 0, 'Moments', [], ...
        'MomentRank', 0, 'Rows', noRows, 'Settings', table(), 'CheckRows', noRows, ...
        'CheckSource', "", 'NumCheckPoints', 0, 'NumDraws', 0, 'NumConstraintRows', 0);
    if ~isempty(options.PredictionRuns)
        region = averageOver(region, schema, "prediction-runs", ...
            modelRows(schema, modelInfo, options.PredictionRuns), options.PredictionRuns);
        region.CheckRows = region.Rows; region.CheckSource = "prediction-runs";
        region.NumCheckPoints = region.NumPoints;
        return
    end

    constraint = options.ConstraintFcn;
    mixture = schema.Types == "mixture";
    analytic = ~options.Sample && isempty(constraint) && ...
        all(schema.Bounds(mixture, 1) == 0) && all(schema.Bounds(mixture, 2) == 1);
    gridRows = noRows; sampleRows = noRows; fallbackRows = noRows; sample = table();
    [runs, isLattice] = feasibleGrid(schema, constraint, options.MixtureDegree, "auto");
    if ~isempty(runs), gridRows = modelRows(schema, modelInfo, runs); end
    if ~analytic || isempty(gridRows)
        [sample, region.NumDraws, region.NumConstraintRows] = sampleRuns(schema, constraint);
        if ~isempty(sample), sampleRows = modelRows(schema, modelInfo, sample); end
    end
    latticeRows = gridRows;                  % RUNS holds the settings of these rows
    if ~analytic && isempty(sampleRows) && ~isLattice
        runs = feasibleGrid(schema, constraint, options.MixtureDegree, "lattice");
        latticeRows = noRows;
        if ~isempty(runs), latticeRows = modelRows(schema, modelInfo, runs); end
        gridRows = [gridRows; latticeRows];
    end

    if analytic
        region.Source = "analytic";
        region.Moments = analyticMoments(schema, modelInfo);
        region.MomentRank = rank(region.Moments);
    elseif ~isempty(sampleRows)
        region = averageOver(region, schema, "sampled", sampleRows, sample);
    elseif ~isempty(latticeRows)
        region = averageOver(region, schema, "candidate-grid", latticeRows, runs);
    elseif ~isempty(options.FallbackRuns)
        fallbackRows = modelRows(schema, modelInfo, options.FallbackRuns);
        region = averageOver(region, schema, "candidates", fallbackRows, ...
            options.FallbackRuns);
    end
    names = ["grid", "sample", "candidates"];
    used = [~isempty(gridRows), ~isempty(sampleRows), ~isempty(fallbackRows)];
    if any(used), region.CheckSource = strjoin(names(used), "+"); end
    region.CheckRows = [gridRows; sampleRows; fallbackRows];
    region.NumCheckPoints = size(region.CheckRows, 1);
end

function region = averageOver(region, schema, source, rows, settings)
    % The rank comes from the rows: rows.'*rows squares their condition.
    region.Source = source; region.Rows = rows; region.Settings = settings;
    region.NumPoints = size(rows, 1);
    region.Moments = rows.'*rows/region.NumPoints;
    region.MomentRank = patworks.doe.internal.modelRank(rows, schema);
end

function rows = modelRows(schema, modelInfo, runs)
    rows = patworks.doe.modelMatrix(schema, runs, Terms=modelInfo.Terms);
end

function runs = physicalTable(schema, coded)
    runs = schema.decode(array2table(coded, VariableNames=cellstr(schema.Names)));
end

function groups = mixtureGroups(schema)
    groups = reshape(unique(schema.MixtureGroups(schema.Types == "mixture"), 'stable'), 1, []);
end

function [runs, isLattice] = feasibleGrid(schema, constraint, degree, points)
    % Three levels per continuous factor and at most 20000 rows, else none.
    % ISLATTICE: every mixture group, if there is one, used its lattice.
    [runs, ~, ~, used] = patworks.doe.internal.candidateGrid(schema, degree, ...
        true, 20000, points);
    isLattice = all(used == "lattice");
    if isempty(constraint) || isempty(runs), return; end
    runs = runs(feasible(constraint, runs), :);
end

function [mask, valid] = feasible(constraint, runs)
    % A callback that fails on this table marks no row feasible.
    try
        mask = constraint(runs);
        valid = islogical(mask) && isequal(size(mask), [height(runs), 1]);
    catch
        valid = false;
    end
    if ~valid, mask = false(height(runs), 1); end
end

function [runs, draws, constraintRows] = sampleRuns(schema, constraint)
    % Uniform sample of the region in physical units; no rows when fewer than
    % the minimum can be reached or the callback fails.
    target = 20000; minimum = 2000; batch = 20000;
    maxDraws = 2e6; maxConstraintRows = 200000;
    stream = RandStream('mt19937ar', 'Seed', 5489);
    blocks = {}; accepted = 0; draws = 0; constraintRows = 0;
    while accepted < target && draws < maxDraws && constraintRows < maxConstraintRows
        coded = drawInsideBounds(schema, rand(stream, batch, numel(schema.Names)));
        if ~isempty(constraint) && ~isempty(coded)
            constraintRows = constraintRows + size(coded, 1);
            [mask, valid] = feasible(constraint, physicalTable(schema, coded));
            if ~valid
                draws = draws + batch; accepted = 0;
                break
            end
            coded = coded(mask, :);
        end
        blocks{end+1} = coded; %#ok<AGROW>
        accepted = accepted + size(coded, 1); draws = draws + batch;
        % Points in reach if the share accepted so far continues.
        reach = accepted + accepted/draws*(maxDraws - draws);
        if constraintRows > 0
            reach = min(reach, accepted + ...
                accepted/constraintRows*max(maxConstraintRows - constraintRows, 0));
        end
        if reach < minimum, break; end
    end
    if accepted < minimum
        runs = table();
        return
    end
    coded = vertcat(blocks{:});
    runs = physicalTable(schema, coded(1:min(accepted, target), :));
end

function coded = drawInsideBounds(schema, uniform)
    % Coded settings from one uniform column per factor. A mixture group is
    % uniform between its lower bounds: lower + (1-sum(lower))*e/sum(e) with
    % exponential e. Rows above an upper bound are left out.
    coded = zeros(size(uniform)); inside = true(size(uniform, 1), 1);
    for k = find(schema.Types == "continuous")
        coded(:, k) = 2*uniform(:, k) - 1;
    end
    for k = find(schema.Types == "categorical")
        count = numel(schema.Levels{k});
        coded(:, k) = min(floor(count*uniform(:, k)), count - 1) + 1;
    end
    for group = mixtureGroups(schema)
        members = find(schema.MixtureGroups == group);
        lower = schema.Bounds(members, 1).'; upper = schema.Bounds(members, 2).';
        exponential = -log(uniform(:, members));
        values = lower + max(1 - sum(lower), 0)*(exponential./sum(exponential, 2));
        coded(:, members) = values;
        inside = inside & all(values <= upper + 1e-12, 2);
    end
    coded = coded(inside, :);
end

function moments = analyticMoments(schema, modelInfo)
    % Mean product of every pair of terms. The factors (and mixture groups)
    % are independent, so each contributes one factor: the moment of the
    % summed exponents.
    terms = modelInfo.Terms; source = modelInfo.BasisFactorIndices;
    q = size(terms, 1); moments = ones(q);
    summed = @(column) terms(:, column) + terms(:, column).';
    for column = find(schema.Types(source) == "continuous")
        exponent = summed(column);                  % uniform on [-1, 1]
        moments = moments.*(mod(exponent, 2) == 0)./(exponent + 1);
    end
    for k = find(schema.Types == "categorical")
        present = zeros(q);                         % indicators in the product
        for column = find(source == k)
            present = present + (summed(column) > 0);
        end
        moments = moments.*((present == 0) + (present == 1)/numel(schema.Levels{k}));
    end
    for group = mixtureGroups(schema)
        members = find(schema.MixtureGroups == group);
        parts = numel(members);                     % uniform on the simplex:
        total = zeros(q); logMoment = zeros(q);     % (m-1)!*prod(e!)/(m-1+sum(e))!
        for column = find(ismember(source, members))
            exponent = summed(column);
            total = total + exponent; logMoment = logMoment + gammaln(exponent + 1);
        end
        moments = moments.*exp(gammaln(parts) + logMoment - gammaln(parts + total));
    end
end
