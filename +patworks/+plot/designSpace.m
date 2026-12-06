function h = designSpace(design, surface, options)
    %designSpace - Plot DoE design points, optionally over a response surface
    %   H = patworks.plot.designSpace(PLAN) answers "where in the factor
    %   space were experiments run?". PLAN is a struct from
    %   patworks.doe.design; its physical runs are drawn on the first two
    %   numeric factors (axis labels with the factor units). Marker shapes
    %   distinguish run types (design, center, forced); replicated runs
    %   share a point and are counted in H.Data.Replicates.
    %
    %   H = patworks.plot.designSpace(PLAN,SURFACE) also draws the fitted
    %   patworks.doe.ResponseSurfaceModel as filled viridis contours over the
    %   two factors, holding any other factors at Fixed values (default the
    %   middle of their bounds, or their first level).
    %
    %   PLAN may also be a table of physical runs when SURFACE is given (the
    %   schema is taken from SURFACE).
    %
    %   Options:
    %       Factors       - the two factors to plot (default the first two
    %                       numeric factors)
    %       Fixed         - struct of settings for the other factors
    %       Response      - response column of SURFACE (default 1)
    %       ResponseName  - colorbar label (default "Response")
    %       ResponseUnits - units of the response, e.g. "%"
    %       GridSize      - contour grid points per factor (default 60)
    %       Title, Subtitle, Parent, Visible
    %
    %   H.Data has one row per run (RunID, the two factor settings, RunType,
    %   Replicates and, with SURFACE, Predicted); H.Info holds the factors,
    %   the fixed settings and the predicted response range on the grid.
    %
    %   Example:
    %       schema = patworks.doe.FactorSchema(["Temperature","pH"], ...
    %           Bounds=[20 80; 4 8], Units=["degC",""]);
    %       plan = patworks.doe.design(schema, Family="full-factorial", CenterPoints=3);
    %       y = 50 + 5*plan.CodedRuns.Temperature - 3*plan.CodedRuns.pH;
    %       surface = patworks.doe.fitResponseSurface(schema, plan.PhysicalRuns, y);
    %       patworks.plot.designSpace(plan, surface, ResponseName="Yield", ResponseUnits="%");
    %
    %   See also patworks.doe.design, patworks.doe.fitResponseSurface,
    %       patworks.plotting.plotDesignSpace
    arguments
        design
        surface = []
        options.Factors (1,:) string = strings(1, 0)
        options.Fixed (1,1) struct = struct()
        options.Response (1,1) double {mustBeInteger, mustBePositive} = 1
        options.ResponseName (1,1) string = "Response"
        options.ResponseUnits (1,1) string = ""
        options.GridSize (1,1) double {mustBeInteger, mustBeGreaterThanOrEqual(options.GridSize, 5)} = 60
        options.Title (1,1) string = "Design space"
        options.Subtitle (1,1) string = missing
        options.Parent = []
        options.Visible {patworks.internal.mustBeOnOff} = "on"
    end
    options.Visible = patworks.internal.onOff(options.Visible);
    hasSurface = ~isempty(surface);
    if hasSurface && ~isa(surface, 'patworks.doe.ResponseSurfaceModel')
        error('patworks:plot:DesignSurface', 'SURFACE must be a patworks.doe.ResponseSurfaceModel.');
    end
    if isstruct(design) && isscalar(design) && all(isfield(design, {'PhysicalRuns','Schema'}))
        runs = design.PhysicalRuns;
        schema = design.Schema;
        n = height(runs);
        runTypes = repmat("design", n, 1);
        if isfield(design, 'RunTypes') && numel(design.RunTypes) == n
            runTypes = reshape(string(design.RunTypes), [], 1);
        end
        runIDs = "Run " + string((1:n).');
        if isfield(design, 'RunIDs') && numel(design.RunIDs) == n
            runIDs = reshape(string(design.RunIDs), [], 1);
        end
    elseif istable(design) && hasSurface
        runs = design;
        schema = surface.Schema;
        n = height(runs);
        runTypes = repmat("design", n, 1);
        runIDs = "Run " + string((1:n).');
    else
        error('patworks:plot:DesignInput', ...
            'Supply a plan from patworks.doe.design (or a runs table with a ResponseSurfaceModel).');
    end

    numeric = schema.Types ~= "categorical";
    factors = options.Factors;
    if isempty(factors)
        candidates = schema.Names(numeric);
        if numel(candidates) < 2
            error('patworks:plot:DesignFactors', 'The design needs at least two numeric factors.');
        end
        factors = candidates(1:2);
    end
    [found, index] = ismember(factors, schema.Names);
    if numel(factors) ~= 2 || ~all(found) || any(~numeric(index))
        error('patworks:plot:DesignFactors', 'Factors must name two numeric factors of the design (%s).', ...
            strjoin(schema.Names(numeric), ", "));
    end
    if hasSurface && any(schema.Types == "mixture")
        error('patworks:plot:DesignMixture', ...
            'Response-surface contours of mixture designs are not supported; plot the points only.');
    end
    labels = strings(1, 2);
    for k = 1:2
        labels(k) = factors(k);
        if strlength(schema.Units(index(k))) > 0
            labels(k) = labels(k) + " (" + schema.Units(index(k)) + ")";
        end
    end
    x1 = double(runs.(factors(1)));
    x2 = double(runs.(factors(2)));

    [fig, ax, owns] = patworks.plot.internal.canvas(options.Parent, "square", options.Visible);
    S = patworks.plotting.Style;
    graphics = struct('Surface', [], 'Colorbar', []);
    responseText = options.ResponseName;
    if strlength(options.ResponseUnits) > 0
        responseText = responseText + " (" + options.ResponseUnits + ")";
    end
    fixed = struct();
    info = struct('Factors', factors, 'NumRuns', n, 'Model', "", 'ResponseRange', [NaN NaN], ...
        'GridSize', options.GridSize);
    if hasSurface
        g1 = linspace(schema.Bounds(index(1), 1), schema.Bounds(index(1), 2), options.GridSize);
        g2 = linspace(schema.Bounds(index(2), 1), schema.Bounds(index(2), 2), options.GridSize);
        [G1, G2] = meshgrid(g1, g2);
        grid = table();
        for k = 1:numel(schema.Names)
            name = schema.Names(k);
            if name == factors(1)
                grid.(name) = G1(:);
            elseif name == factors(2)
                grid.(name) = G2(:);
            else
                value = fixedValue(schema, k, options.Fixed);
                fixed.(name) = value;
                grid.(name) = repmat(value, numel(G1), 1);
            end
        end
        prediction = surface.predict(grid);
        if options.Response > size(prediction, 2)
            error('patworks:plot:Response', 'The surface has %d responses.', size(prediction, 2));
        end
        Z = reshape(prediction(:, options.Response), size(G1));
        [~, graphics.Surface] = contourf(ax, G1, G2, Z, 14, 'LineStyle', 'none', ...
            'HandleVisibility', 'off');
        colormap(ax, patworks.plotting.internal.colorMap('viridis'));
        graphics.Colorbar = colorbar(ax);
        graphics.Colorbar.Label.String = responseText;
        graphics.Colorbar.Label.Interpreter = 'none';
        graphics.Colorbar.FontSize = S.ColorbarFontSize;
        info.ResponseRange = [min(Z, [], 'all'), max(Z, [], 'all')];
        info.Model = string(surface.Model);
        info.Grid = struct('X', g1, 'Y', g2, 'Z', Z);
    end
    info.Fixed = fixed;

    % One marker per distinct setting and run type; replicates are counted.
    [~, first, group] = unique([x1, x2, double(categorical(runTypes))], 'rows', 'stable');
    replicates = accumarray(group, 1);
    replicates = replicates(group);
    types = unique(runTypes, 'stable');
    shapes = struct('design', 'o', 'center', 's', 'forced', '^');
    graphics.Points = gobjects(0, 1);
    for k = 1:numel(types)
        rows = first(runTypes(first) == types(k));
        marker = 'd';
        if isfield(shapes, types(k))
            marker = shapes.(types(k));
        end
        sizes = S.MarkerSize * (1 + 0.5 * (replicates(rows) - 1));
        handle = scatter(ax, x1(rows), x2(rows), sizes, [1 1 1], marker, 'filled', ...
            'MarkerEdgeColor', [0.12 0.12 0.12], 'LineWidth', 1.2, ...
            'DisplayName', sprintf('%s (%d)', types(k), nnz(runTypes == types(k))));
        patworks.plotting.internal.attachDataTips(handle, ...
            {'Run', runIDs(rows); 'Replicates', replicates(rows)}, XLabel=labels(1), YLabel=labels(2));
        graphics.Points(end+1, 1) = handle;
    end
    pad1 = 0.05 * diff(schema.Bounds(index(1), :));
    pad2 = 0.05 * diff(schema.Bounds(index(2), :));
    if hasSurface
        pad1 = 0; pad2 = 0;
    end
    xlim(ax, schema.Bounds(index(1), :) + [-pad1 pad1]);
    ylim(ax, schema.Bounds(index(2), :) + [-pad2 pad2]);
    ax.Layer = 'top';

    graphics.Legend = [];
    if numel(graphics.Points) > 1
        graphics.Legend = patworks.plotting.internal.enableInteractiveLegend(ax, graphics.Points, ...
            get(graphics.Points, 'DisplayName'), 'Location', 'northeast');
    end
    graphics.Metrics = [];
    if hasSurface && ~isempty(fieldnames(fixed))
        held = strings(0, 1);
        for name = string(fieldnames(fixed)).'
            held(end+1, 1) = name + " = " + valueText(fixed.(name)); %#ok<AGROW>
        end
        graphics.Metrics = patworks.plot.internal.card(ax, ...
            "Held at " + strjoin(held(1:min(end, 3)), ", "));
    end

    subtitleText = options.Subtitle;
    if ismissing(subtitleText)
        subtitleText = sprintf("%d runs", n);
        if isstruct(design) && isfield(design, 'Provenance') && isfield(design.Provenance, 'Family')
            subtitleText = string(design.Provenance.Family) + "  ·  " + subtitleText;
        end
        if hasSurface
            subtitleText = subtitleText + "  ·  " + info.Model + " surface of " + options.ResponseName;
        end
    end
    patworks.plot.internal.finish(ax, options.Title, subtitleText, labels(1), labels(2));

    data = table(runIDs, x1, x2, runTypes, replicates, ...
        'VariableNames', {'RunID', char(factors(1)), char(factors(2)), 'RunType', 'Replicates'});
    if hasSurface
        predicted = surface.predict(runs);
        data.Predicted = predicted(:, options.Response);
    end
    info.NumPoints = numel(first);
    h = patworks.plot.Plot(fig, ax, graphics, data, info, owns);
end

function value = fixedValue(schema, k, fixed)
    name = schema.Names(k);
    if isfield(fixed, name)
        value = fixed.(name);
        if schema.Types(k) == "categorical"
            value = string(value);
        end
    elseif schema.Types(k) == "categorical"
        value = schema.Levels{k}(1);
    else
        value = mean(schema.Bounds(k, :));
    end
end

function text = valueText(value)
    if isnumeric(value)
        text = patworks.plot.internal.formatValue(value);
    else
        text = string(value);
    end
end
