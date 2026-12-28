function region = goalRegion(models, options)
    %goalRegion - Map where the fitted responses keep their limits
    %   REGION = patworks.doe.goalRegion(MODELS, Limits=L) evaluates one or more
    %   fitted responses on a slice through the factor space and shows where
    %   every response keeps its limits, and which share of all settings does.
    %   Use it to see how much room there is around a setting. For the best
    %   setting use findBestSetting; for the probability that a run meets all
    %   limits use designSpaceMC.
    %
    %   Inputs:
    %       MODELS - ResponseSurfaceModel or GaussianProcessModel with one or
    %                more responses, or a cell array of such models with the
    %                same factors. The responses are taken in order: those of the
    %                first model, then those of the second, and so on
    %
    %   Options:
    %       Limits        - one row [low high] per response; -Inf or Inf where
    %                       there is no limit (default [], no limits)
    %       Factors       - the factors of the slice: one numeric factor, two, or
    %                       three parts of one mixture for a triangle (default
    %                       [], the first two numeric factors; for a schema with
    %                       only a mixture of three or more parts, its first
    %                       three)
    %       Fixed         - values of the other factors, as a struct or a table
    %                       with one row such as the Setting of findBestSetting;
    %                       values of factors in the slice are not used, nor is
    %                       that of the one part of a mixture that is left to
    %                       take the remainder; see Notes (default struct(): the
    %                       middle of the bounds, a blend in the middle of its
    %                       region, the first label)
    %       GridSize      - points per direction, 5 to 251 (default 61)
    %       Require       - what has to stay inside the limits: "prediction"
    %                       (default) or "interval", the whole range of one new
    %                       run
    %       Confidence    - level of the range of a new run (default 0.95)
    %       ConstraintFcn - @(runs) one logical value per row of the table RUNS:
    %                       the settings that can be run (default [], all inside
    %                       the bounds)
    %       Plan          - plan of patworks.doe.design whose stored condition
    %                       counts too (default [], none). With ConstraintFcn as
    %                       well both must hold
    %       IncludeRegionShare - also compute RegionShare (default true). It does
    %                       not depend on Factors and Fixed: leave it out while
    %                       only the slice changes
    %
    %   Result: arrays with one row and column per grid point, GridSize by
    %   GridSize, or GridSize by 1 for one factor
    %       X, Y         - coordinates to plot: the first factor along the
    %                      columns and the second along the rows; [] in Y for
    %                      one factor. For three parts the points of a triangle
    %                      with the pure parts, in the order of Factors, at
    %                      (0,0), (1,0) and (1/2,sqrt(3)/2)
    %       Predicted, Lower, Upper - prediction and range of one new run, with
    %                      one page per response. NaN where the parts of a
    %                      mixture cannot be blended, and in Lower and Upper
    %                      when the model has no runs left to estimate its
    %                      scatter, or when all results of the response in a
    %                      GaussianProcessModel are the same
    %       Met          - does each response keep its limits? One page per
    %                      response; false where Feasible is false
    %       AllMet       - do all of them?
    %       Feasible     - can the setting be run: the parts of a mixture add up
    %                      to one inside their bounds, and ConstraintFcn is true
    %       Settings     - table of the settings, one row per grid point in the
    %                      order of X(:)
    %       SliceShare   - share of the feasible area of the slice where all
    %                      limits are met
    %       RegionShare  - the same for all allowed settings of all factors
    %       NumRegionPoints - settings behind RegionShare (0 without it)
    %       Factors, Fixed, Limits, Require, Confidence - as used. Fixed holds
    %                      every value that does not change in the slice
    %       Scope        - what the result says and what it does not
    %
    %   Notes:
    %       What it does not promise. A setting where all limits are met is one
    %       where the fitted model says so. It is not a probability: with
    %       Require="prediction" a run at the edge of the region misses the limit
    %       about every second time. With "interval" the range of a new run is
    %       inside, for each response by itself and not for all together.
    %
    %       Both shares are NaN when no response has a limit, since there is
    %       nothing to meet. SliceShare is NaN also when no point of the slice is
    %       feasible.
    %
    %       SliceShare weights the grid points by the area around them; with 61
    %       points per direction it is good to about 0.01. RegionShare counts up
    %       to 20000 settings that are spread evenly over the region and the same
    %       on every call. It is good to about 0.01 with 20000 settings and to
    %       about 0.02 with 2000, the fewest it accepts; see NumRegionPoints. A
    %       share of 0 does not prove that no setting meets the limits. The
    %       labels of a category count equally. RegionShare is NaN when
    %       ConstraintFcn or the bounds of a mixture leave too little of the
    %       region to sample.
    %
    %       When one or two parts of a mixture are in the slice, the parts that
    %       are neither there nor in Fixed share the remainder in proportion to
    %       the middle of their bounds, as in designSpaceMC. If only one part is
    %       outside the slice it always takes the remainder, also when Fixed has
    %       a value for it. If several are outside and Fixed has values for all
    %       of them, as the Setting of findBestSetting does, take out the part
    %       that shall take the remainder: Fixed=removevars(best.Setting,"C").
    %
    %       With whole plots or random blocks, and with the blocks of a
    %       GaussianProcessModel, a new run lies in a new whole plot and block;
    %       with fixed blocks predictions are for an average block.
    %
    %   Errors: patworks:doe:GoalFactors when Factors do not make a slice,
    %   patworks:doe:GoalSettings when limits or fixed values do not fit, or
    %   Require="interval" with a model that has no range,
    %   patworks:doe:SchemaMismatch when Plan has other factors than the model.
    %
    %   References:
    %       Myers, R.H., Montgomery, D.C. and Anderson-Cook, C.M. (2016).
    %         Response Surface Methodology, 4th ed. Wiley (overlaid contours).
    %       Peterson, J.J. (2004). A posterior predictive approach to multiple
    %         response surface optimization. J. Qual. Technol. 36, 139-153 (why
    %         such a region is no probability).
    %
    %   Example:
    %       factors = patworks.doe.FactorSchema(["Temperature","pH"], Bounds=[20 80; 4 8]);
    %       plan = patworks.doe.design(factors, Replicates=2);
    %       runs = plan.PhysicalRuns;
    %       noise = 0.3*sin(3*(1:height(runs)).');
    %       yield = 60 + 0.3*runs.Temperature - 2*runs.pH + noise;
    %       impurity = 0.02*runs.Temperature + 0.1*runs.pH + 0.1*noise;
    %       model = patworks.doe.fitResponseSurface(factors, runs, [yield impurity]);
    %       region = patworks.doe.goalRegion(model, Limits=[60 Inf; -Inf 1.8]);
    %       shares = [region.SliceShare region.RegionShare]
    %       figure(Visible="off");
    %       contourf(region.X, region.Y, double(region.AllMet), [0.5 0.5]);
    %       xlabel(region.Factors(1)); ylabel(region.Factors(2));
    %
    %   See also findBestSetting, designSpaceMC, confirmRuns
    arguments
        models
        options.Limits = []
        options.Factors = []
        options.Fixed = struct()
        options.GridSize (1,1) double {mustBeInteger, ...
            mustBeGreaterThanOrEqual(options.GridSize, 5), ...
            mustBeLessThanOrEqual(options.GridSize, 251)} = 61
        options.Require {mustBeTextScalar, mustBeMember(options.Require, ...
            ["prediction", "interval"])} = "prediction"
        options.Confidence (1,1) {mustBeNumeric, mustBeReal, mustBeFinite, ...
            mustBeGreaterThan(options.Confidence, 0), mustBeLessThan(options.Confidence, 1)} = 0.95
        options.ConstraintFcn = []
        options.Plan = []
        options.IncludeRegionShare (1,1) logical = true
    end
    fitted = patworks.doe.internal.responseModels(models, options.Confidence);
    schema = fitted.Schema;
    limits = patworks.doe.internal.responseLimits(options.Limits, fitted.NumResponses);
    limited = any(isfinite(limits), 2).';
    interval = string(options.Require) == "interval";
    if interval && ~all(fitted.HasRange(limited))
        error('patworks:doe:GoalSettings', ...
            ['The range of a new run is not defined for response %d: the model has no runs ' ...
            'left to judge its scatter, or all results of this response are the same. Use ' ...
            'Require="prediction", or add runs.'], find(limited & ~fitted.HasRange, 1));
    end
    constraint = patworks.doe.internal.planConstraint(options.Plan, options.ConstraintFcn, schema);

    factors = sliceFactors(schema, options.Factors);
    fixed = fixedValues(schema, factors, options.Fixed);
    [settings, blendable, X, Y, weights] = slice(schema, factors, fixed, options.GridSize);
    shape = [size(X), fitted.NumResponses];
    feasible = blendable;
    feasible(blendable) = patworks.doe.internal.feasibleRuns(constraint, settings(blendable, :));

    [predicted, lower, upper] = deal(NaN(numel(X), fitted.NumResponses));
    if any(blendable)
        coded = table2array(schema.encode(settings(blendable, :)));
        [predicted(blendable, :), lower(blendable, :), upper(blendable, :)] = ...
            patworks.doe.internal.predictResponses(fitted, coded);
    end
    met = limitsKept(fitted, limits, interval, predicted, lower, upper) & feasible;
    allMet = all(met, 2);

    sliceShare = NaN;
    regionShare = NaN;
    numRegionPoints = 0;
    if any(limited)
        area = sum(weights(feasible));
        if area > 0, sliceShare = sum(weights(allMet))/area; end
        if options.IncludeRegionShare
            points = patworks.doe.internal.regionPoints(schema, constraint);
            if points.IsUniform
                numRegionPoints = size(points.Sample, 1);
                [middle, low, high] = ...
                    patworks.doe.internal.predictResponses(fitted, points.Sample);
                inside = limitsKept(fitted, limits, interval, middle, low, high);
                regionShare = nnz(all(inside, 2))/numRegionPoints;
            end
        end
    end
    region = struct('Factors', schema.Names(factors), 'Fixed', fixed, 'X', X, 'Y', Y, ...
        'Settings', settings, 'Predicted', reshape(predicted, shape), ...
        'Lower', reshape(lower, shape), 'Upper', reshape(upper, shape), ...
        'Met', reshape(met, shape), 'AllMet', reshape(allMet, size(X)), ...
        'Feasible', reshape(feasible, size(X)), 'SliceShare', sliceShare, ...
        'RegionShare', regionShare, 'NumRegionPoints', numRegionPoints, ...
        'Limits', limits, 'Require', string(options.Require), ...
        'Confidence', fitted.Confidence, 'Scope', scopeOf(interval));
end

function kept = limitsKept(fitted, limits, interval, predicted, lower, upper)
    % The prediction, or the whole range of a new run, inside the limits.
    if ~interval
        lower = predicted;
        upper = predicted;
    end
    kept = patworks.doe.internal.limitViolation( ...
        lower, upper, limits, 4*fitted.Tolerance) <= 0;
end

function factors = sliceFactors(schema, given)
    % Indices of the factors in the slice.
    numeric = find(schema.Types ~= "categorical");
    mixture = schema.Types == "mixture";
    if isempty(given)
        if isempty(numeric)
            error('patworks:doe:GoalFactors', ...
                'The slice needs a numeric factor, and all factors are categorical.');
        end
        members = find(schema.MixtureGroups == schema.MixtureGroups(numeric(1)) & mixture);
        if ~any(schema.Types == "continuous") && numel(members) > 2
            factors = members(1:3);
            return
        end
        factors = numeric(1);
        for k = numeric(2:end)
            % Two parts of a blend of two always add up to one: no slice.
            paired = mixture(k) && any(schema.MixtureGroups(factors) == schema.MixtureGroups(k)) && ...
                nnz(schema.MixtureGroups == schema.MixtureGroups(k)) == 2;
            if ~paired
                factors = [factors, k]; %#ok<AGROW> once
                return
            end
        end
        return
    end
    if ~(ischar(given) || isstring(given) || iscellstr(given)) || ~isvector(given)
        error('patworks:doe:GoalFactors', 'Factors must be names of factors.');
    end
    given = reshape(string(given), 1, []);
    [known, factors] = ismember(given, schema.Names);
    if ~all(known) || numel(unique(given)) ~= numel(given)
        error('patworks:doe:GoalFactors', 'Factors must name different factors of the model: %s.', ...
            strjoin(schema.Names, ", "));
    end
    number = numel(factors);
    isTriangle = number == 3 && all(mixture(factors)) && ...
        isscalar(unique(schema.MixtureGroups(factors)));
    if number > 3 || any(schema.Types(factors) == "categorical") || (number == 3 && ~isTriangle)
        error('patworks:doe:GoalFactors', ...
            'Factors takes one or two numeric factors, or three parts of one mixture.');
    end
end

function fixed = fixedValues(schema, factors, given)
    % Every value that does not change in the slice, as a struct.
    if istable(given) && height(given) == 1
        given = table2struct(given);
    elseif ~isstruct(given) || ~isscalar(given)
        error('patworks:doe:GoalSettings', ...
            'Fixed must be a struct with one value per factor, or a table with one row.');
    end
    names = string(fieldnames(given)).';
    unknown = names(~ismember(names, schema.Names));
    if ~isempty(unknown)
        error('patworks:doe:GoalSettings', 'Fixed names a factor that the model does not have: %s.', ...
            unknown(1));
    end
    fixed = struct();
    for k = setdiff(1:numel(schema.Names), factors)
        name = schema.Names(k);
        if ismember(name, names)
            fixed.(name) = checkedValue(schema, k, given.(name));
        elseif schema.Types(k) == "categorical"
            fixed.(name) = schema.Levels{k}(1);
        elseif schema.Types(k) == "continuous"
            fixed.(name) = mean(schema.Bounds(k, :));
        end
    end
    mixture = schema.Types == "mixture";
    for group = reshape(unique(schema.MixtureGroups(mixture), 'stable'), 1, [])
        fixed = fixedBlend(schema, find(schema.MixtureGroups == group), factors, fixed);
    end
end

function value = checkedValue(schema, k, value)
    name = schema.Names(k);
    if schema.Types(k) == "categorical"
        isText = ischar(value) && isrow(value) || ...
            isscalar(value) && (isstring(value) || iscellstr(value) || iscategorical(value));
        if ~isText || ~ismember(string(value), schema.Levels{k})
            error('patworks:doe:GoalSettings', 'Fixed needs one of the labels of %s: %s.', ...
                name, strjoin(schema.Levels{k}, ", "));
        end
        value = string(value);
        return
    end
    bounds = schema.Bounds(k, :);
    slack = 1e-9*diff(bounds);
    if ~isnumeric(value) || ~isreal(value) || ~isscalar(value) || ...
            ~(value >= bounds(1) - slack && value <= bounds(2) + slack)
        error('patworks:doe:GoalSettings', 'Fixed needs a number from %g to %g for %s.', ...
            bounds(1), bounds(2), name);
    end
    value = min(max(double(value), bounds(1)), bounds(2));
end

function fixed = fixedBlend(schema, members, factors, fixed)
    % Give the parts of one mixture that do not change in the slice a value.
    inSlice = ismember(members, factors);
    if any(inSlice) && nnz(inSlice) < 3 && nnz(~inSlice) == 1
        % The only part outside takes the remainder, whatever Fixed says.
        name = schema.Names(members(~inSlice));
        if isfield(fixed, name), fixed = rmfield(fixed, name); end
    end
    given = isfield(fixed, cellstr(schema.Names(members)));
    open = members(~inSlice & ~given);
    total = 0;
    for k = members(given), total = total + fixed.(schema.Names(k)); end
    if any(inSlice) && nnz(inSlice) < 3
        if isempty(open)
            error('patworks:doe:GoalFactors', ...
                ['The parts of a mixture add up to one. Leave at least one part out of ' ...
                'Factors and Fixed, so that it can take the remainder.']);
        end
        return                                   % closeMixtures shares it out
    end
    % A blend in the middle of the region of the parts that are not given. In a
    % triangle this includes its three corners, which keep the rest.
    shared = members(~given);
    low = schema.Bounds(shared, 1).';
    high = schema.Bounds(shared, 2).';
    rest = 1 - total;
    if rest < sum(low) - 1e-10 || rest > sum(high) + 1e-10 || (any(inSlice) && rest <= 1e-9)
        error('patworks:doe:GoalSettings', ...
            ['The values in Fixed leave %g for the other parts of the mixture, which does ' ...
            'not fit their bounds.'], rest);
    end
    if isempty(shared), return; end
    middle = low + (rest - sum(low))*(high - low)/sum(high - low);
    for k = open
        fixed.(schema.Names(k)) = middle(shared == k);
    end
end

function [settings, blendable, X, Y, weights] = slice(schema, factors, fixed, gridSize)
    % The grid of settings, where it is a possible blend, the coordinates to
    % plot and the area that belongs to every point.
    numFactors = numel(schema.Names);
    edge = ones(gridSize, 1);
    edge([1 end]) = 0.5;                         % trapezoid rule
    share = linspace(0, 1, gridSize);
    values = cell(1, numel(factors));
    if numel(factors) == 3
        others = setdiff(find(schema.MixtureGroups == schema.MixtureGroups(factors(1))), factors);
        rest = 1;
        for k = others, rest = rest - fixed.(schema.Names(k)); end
        % V is the share of the third part, U that of the second in what is
        % left. The grid is rectangular and its last row is one corner, so
        % contours reach the edges of the triangle.
        [U, V] = meshgrid(share, share);
        second = U.*(1 - V);
        values = {rest*(1 - second - V), rest*second, rest*V};
        X = second + V/2;
        Y = sqrt(3)/2*V;
        weights = (edge*edge.').*(1 - V);
    else
        for j = 1:numel(factors)
            bounds = schema.Bounds(factors(j), :);
            values{j} = linspace(bounds(1), bounds(2), gridSize);
        end
        if isscalar(factors)
            X = values{1}.';
            Y = [];
            values = {X};
            weights = edge;
        else
            [X, Y] = meshgrid(values{1}, values{2});
            values = {X, Y};
            weights = edge*edge.';
        end
    end
    number = numel(X);
    columns = cell(1, numFactors);
    for k = 1:numFactors
        place = find(factors == k);
        if ~isempty(place)
            columns{k} = values{place}(:);
        elseif isfield(fixed, schema.Names(k))
            columns{k} = repmat(fixed.(schema.Names(k)), number, 1);
        else
            columns{k} = zeros(number, 1);       % takes the remainder below
        end
    end
    [columns, blendable] = patworks.doe.internal.closeMixtures( ...
        schema, columns, factors, fixed, number);
    settings = table(columns{:}, VariableNames=cellstr(schema.Names));
    weights = weights(:);
end

function text = scopeOf(interval)
    if interval
        text = "Where the range of one new run of the fitted model is inside the limits, " + ...
            "for each response by itself; not the probability that a run meets them all " + ...
            "(see designSpaceMC).";
    else
        text = "Where the predictions of the fitted model are inside the limits; not the " + ...
            "probability that a run meets them (see designSpaceMC).";
    end
end
