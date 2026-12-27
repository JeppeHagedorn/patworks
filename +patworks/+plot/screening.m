function h = screening(result, options)
    %screening - Plot a screen's cloud: cross-validated error against the overfit ratio
    %   H = patworks.plot.screening(RESULT) answers "which screened pipeline
    %   predicts well without overfitting?". Every passed candidate of a
    %   patworks.modelSelection.screenPLS result is a point at (RMSECV,
    %   RMSECV/RMSEC); for screenPLSDA the x axis is the cross-validated
    %   balanced error rate and the ratio is that of the class indicators. The Pareto front (low error, low overfit ratio) is
    %   drawn as a dark line, the chosen candidate (RESULT.BestModelID) is
    %   ringed, and the two sweet-spot limits of the screen (RMSECV limit
    %   and maximum ratio) are coral dashed lines. A grey dotted line marks
    %   the ideal ratio of 1. The legend sits outside the axes, and a card
    %   reports the chosen model and that the lowest score of a screen is
    %   optimistic. The card counts the models inside both drawn limits.
    %   When none is, the screen falls back to its Pareto models within the
    %   RMSECV limit; the card then reads "none within both limits".
    %
    %   Options:
    %       ColorBy  - a column of RESULT.Models: "NumComponents" (default),
    %                  a stage such as "Scatter", "NumVariables", "R2CV",
    %                  "Family", "VarSelection", ... (aliases "components",
    %                  "variables", "r2", "family", "selection"), a vector
    %                  with one value per model, or [] for no colouring
    %       Chosen   - ModelID to highlight (default RESULT.BestModelID)
    %       Units    - response units for the RMSECV axis, e.g. "mg"
    %       Title, Subtitle, Parent, Visible
    %
    %   H.Data has one row per passed model (ModelID, Score, RMSECV, RMSEC,
    %   Ratio, NumComponents, NumVariables, IsPareto, InSweetSpot, IsChosen;
    %   Score is RMSECV, or the balanced error of screenPLSDA);
    %   H.Info holds the limits, the Pareto model IDs and the chosen model.
    %   InSweetSpot and H.Info.NumSweetSpot are the values of the screen,
    %   its fallback included.
    %
    %   Example:
    %       d = patworks.datasets.load("beer"); cal = d.role("calibration");
    %       stages = {{[], patworks.preprocessing.SNV()}, ...
    %           {[], patworks.preprocessing.SavGol(Window=11, PolyOrder=2, Derivative=1)}};
    %       result = patworks.modelSelection.screenPLS(stages, 1:6, cal.X, cal.Y);
    %       patworks.plot.screening(result, ColorBy="components", Units=cal.ResponseUnits(1));
    %
    %   See also patworks.modelSelection.screenPLS,
    %       patworks.modelSelection.screenPLSDA,
    %       patworks.modelSelection.reconstructScreenedPipeline
    arguments
        result (1,1) struct
        options.ColorBy = "NumComponents"
        options.Chosen double = []
        options.Units (1,1) string = ""
        options.Title (1,1) string = "Pipeline screening"
        options.Subtitle (1,1) string = missing
        options.Parent = []
        options.Visible {patworks.internal.mustBeOnOff} = "on"
    end
    options.Visible = patworks.internal.onOff(options.Visible);
    if ~isfield(result, 'Models') || ~istable(result.Models) || ...
            ~all(ismember({'ModelID','RMSEC','RMSECV','Ratio'}, result.Models.Properties.VariableNames))
        error('patworks:plot:ScreeningResult', ...
            'Supply a result returned by patworks.modelSelection.screenPLS or screenPLSDA.');
    end
    models = result.Models;
    [scoreName, scoreText, scoreShort] = scoreOf(result);
    passed = isfinite(models.(scoreName)) & isfinite(models.Ratio);
    if ismember('Status', models.Properties.VariableNames)
        passed = passed & string(models.Status) == "passed";
    end
    if ~any(passed)
        error('patworks:plot:ScreeningResult', 'The screen has no passed candidates.');
    end
    T = models(passed, :);
    n = height(T);
    score = double(T.(scoreName));
    nComp = column(T, 'NumComponents', NaN(n, 1));
    nVars = column(T, 'NumVariables', NaN(n, 1));
    isPareto = logical(column(T, 'IsPareto', false(n, 1)));
    inSweet = logical(column(T, 'InSweetSpot', false(n, 1)));

    chosen = options.Chosen;
    if isempty(chosen) && isfield(result, 'BestModelID')
        chosen = double(result.BestModelID);
    end
    isChosen = false(n, 1);
    if ~isempty(chosen)
        isChosen = T.ModelID == chosen(1);
    end
    [maxRatio, rmsecvLimit] = thresholds(result, score);

    % Colour specification on a placeholder dataset with one row per model.
    holder = patworks.SpectralData(zeros(n, 0), SampleID=T.ModelID);
    colorValues = [];
    colorLabel = "";
    if ~isempty(options.ColorBy)
        [colorValues, colorLabel] = colorColumn(models, passed, options.ColorBy);
    end
    spec = patworks.plot.internal.colorSpec(holder, colorValues);
    spec.Label = colorLabel;

    % Wide: the legend (up to ten entries) sits outside the axes, beside the cloud.
    [fig, ax, owns] = patworks.plot.internal.canvas(options.Parent, "wide", options.Visible);
    S = patworks.plotting.Style;
    coral = patworks.plotting.internal.colorRgb(S.ThresholdColor);
    xText = scoreText;
    if strlength(options.Units) > 0 && scoreName == "RMSECV"
        xText = xText + " (" + options.Units + ")";
    end
    yText = "RMSECV / RMSEC";
    if scoreName ~= "RMSECV"
        yText = "RMSECV / RMSEC of class indicators";
    end

    graphics = struct();
    graphics.Unity = yline(ax, 1, ':', 'Color', S.ReferenceColor, 'LineWidth', 1.0, ...
        'HandleVisibility', 'off');
    [graphics.Points, legendLabels, graphics.Colorbar] = patworks.plot.internal.drawPoints( ...
        ax, score, T.Ratio, spec, string(T.ModelID), XLabel=xText, YLabel=yText);
    legendHandles = graphics.Points(:);
    if spec.Kind == "categorical" && isnumeric(colorValues)
        if colorLabel == "Latent variables"
            legendLabels = replace(legendLabels, colorLabel + " ", "") + " LV";
        end
        set(legendHandles, {'DisplayName'}, cellstr(legendLabels));
    end
    if spec.Kind ~= "categorical"
        legendHandles = gobjects(0, 1);
        legendLabels = strings(0, 1);
    end

    graphics.Limits = gobjects(0, 1);
    if isfinite(rmsecvLimit)
        graphics.Limits(end+1, 1) = xline(ax, rmsecvLimit, '--', 'Color', coral, 'LineWidth', 1.2, ...
            'DisplayName', scoreShort + " limit " + patworks.plot.internal.formatValue(rmsecvLimit));
    end
    if isfinite(maxRatio)
        graphics.Limits(end+1, 1) = yline(ax, maxRatio, '--', 'Color', coral, 'LineWidth', 1.2, ...
            'DisplayName', "Max ratio " + patworks.plot.internal.formatValue(maxRatio));
    end
    legendHandles = [legendHandles; graphics.Limits];
    legendLabels = [legendLabels; string({graphics.Limits.DisplayName}).'];

    paretoIndex = find(isPareto);
    [~, order] = sort(score(paretoIndex));
    paretoIndex = paretoIndex(order);
    graphics.Pareto = [];
    if ~isempty(paretoIndex)
        graphics.Pareto = plot(ax, score(paretoIndex), T.Ratio(paretoIndex), '-', ...
            'Color', [0.15 0.20 0.28 0.85], 'LineWidth', 1.4, ...
            'DisplayName', sprintf('Pareto front (%d)', numel(paretoIndex)));
        legendHandles(end+1, 1) = graphics.Pareto;
        legendLabels(end+1, 1) = graphics.Pareto.DisplayName;
    end
    graphics.Chosen = [];
    if any(isChosen)
        k = find(isChosen, 1);
        graphics.Chosen = scatter(ax, score(k), T.Ratio(k), 3.2 * S.MarkerSize, ...
            [0.10 0.10 0.10], 'o', 'LineWidth', 1.6, ...
            'DisplayName', sprintf('Chosen (#%d)', T.ModelID(k)));
        legendHandles(end+1, 1) = graphics.Chosen;
        legendLabels(end+1, 1) = graphics.Chosen.DisplayName;
    end

    % Keep the sweet spot readable when a few candidates overfit badly.
    sortedRatio = sort(T.Ratio);
    q98 = sortedRatio(max(1, min(n, ceil(0.98 * n))));
    top = max([1.25 * maxRatio(isfinite(maxRatio)), min(1.05 * max(T.Ratio), max(2, 1.12 * q98))]);
    % Below 1, and low enough that no marker sits on the frame.
    low = min(T.Ratio);
    bottom = min([0.9, 0.96 * low, low - 0.04 * (top - low)]);
    if top > bottom
        ylim(ax, [bottom top]);
    end
    ax.XLimitMethod = 'padded';   % no marker on the frame
    patworks.plotting.internal.includeInLimits(ax, graphics.Limits);

    graphics.Legend = [];
    if numel(legendHandles) > 1
        graphics.Legend = patworks.plotting.internal.enableInteractiveLegend(ax, ...
            legendHandles, cellstr(legendLabels), 'Location', 'eastoutside');
    end

    % Short lines: the card shares the axes with the cloud (at most four lines).
    within = (score <= rmsecvLimit | ~isfinite(rmsecvLimit)) & ...
        (T.Ratio <= maxRatio | ~isfinite(maxRatio));
    if any(within)
        sweetText = sprintf("%d in sweet spot", nnz(within));
    else
        sweetText = "none within both limits";
    end
    card = sprintf("%d models  ·  %d Pareto  ·  %s", n, numel(paretoIndex), sweetText);
    if any(isChosen)
        k = find(isChosen, 1);
        rmse = patworks.plot.internal.formatValue(score(k));
        if strlength(options.Units) > 0 && scoreName == "RMSECV"
            rmse = rmse + " " + options.Units;
        end
        card(end+1, 1) = sprintf("Chosen #%d: %s LV  ·  %s variables", T.ModelID(k), ...
            patworks.plot.internal.formatValue(nComp(k)), patworks.plot.internal.formatValue(nVars(k)));
        card(end+1, 1) = sprintf("%s %s  ·  ratio %s", scoreShort, rmse, ...
            patworks.plot.internal.formatValue(T.Ratio(k)));
    end
    if n > 1
        card(end+1, 1) = "The lowest " + scoreShort + " is optimistic";
    end
    graphics.Metrics = patworks.plot.internal.card(ax, card);

    subtitleText = options.Subtitle;
    if ismissing(subtitleText)
        screenName = "screenPLS";
        if scoreName ~= "RMSECV"
            screenName = "screenPLSDA";
        end
        subtitleText = sprintf("%s  ·  %d models", screenName, height(models));
        if isfield(result, 'NumPipelines')
            subtitleText = subtitleText + sprintf(" from %d pipelines", result.NumPipelines);
        end
        if nnz(~passed) > 0
            subtitleText = subtitleText + sprintf("  ·  %d failed", nnz(~passed));
        end
    end
    patworks.plot.internal.finish(ax, options.Title, subtitleText, xText, yText);

    data = table(T.ModelID, score, T.RMSECV, T.RMSEC, T.Ratio, nComp, nVars, isPareto, inSweet, isChosen, ...
        'VariableNames', {'ModelID','Score','RMSECV','RMSEC','Ratio','NumComponents','NumVariables', ...
        'IsPareto','InSweetSpot','IsChosen'});
    data = patworks.plot.internal.addColorColumns(data, spec);
    chosenID = [];
    if any(isChosen)
        chosenID = T.ModelID(find(isChosen, 1));
    end
    info = struct('ChosenModelID', chosenID, 'MaxRatio', maxRatio, 'RMSECVLimit', rmsecvLimit, ...
        'ScoreName', scoreName, 'ScoreLimit', rmsecvLimit, ...
        'ParetoModelIDs', T.ModelID(paretoIndex), 'NumModels', n, ...
        'NumFailed', nnz(~passed), 'NumSweetSpot', nnz(inSweet), 'ColorKind', spec.Kind);
    h = patworks.plot.Plot(fig, ax, graphics, data, info, owns);
end

function values = column(T, name, fallback)
    if ismember(name, T.Properties.VariableNames)
        values = T.(name);
    else
        values = fallback;
    end
end

function [maxRatio, scoreLimit] = thresholds(result, score)
    maxRatio = NaN;
    scoreLimit = NaN;
    if isfield(result, 'Thresholds')
        if isfield(result.Thresholds, 'MaxRatio')
            maxRatio = double(result.Thresholds.MaxRatio);
        end
        if isfield(result.Thresholds, 'ScoreLimit')
            scoreLimit = double(result.Thresholds.ScoreLimit);
        elseif isfield(result.Thresholds, 'RMSECVLimit')
            scoreLimit = double(result.Thresholds.RMSECVLimit);
        end
    end
    if ~isfinite(scoreLimit)
        scoreLimit = 1.05 * min(score);   % screenPLS default tolerance
    end
end

function [name, text, short] = scoreOf(result)
    % The score a screen ranks by: RMSECV, or the balanced error of PLS-DA.
    name = "RMSECV";
    text = "RMSECV";
    short = "RMSECV";
    if isfield(result, 'ScoreColumn') && string(result.ScoreColumn) ~= "RMSECV" && ...
            ismember(string(result.ScoreColumn), string(result.Models.Properties.VariableNames))
        name = string(result.ScoreColumn);
        text = "CV balanced error rate";
        short = "balanced error";
    end
end

function [values, label] = colorColumn(models, passed, colorBy)
    if (isstring(colorBy) || ischar(colorBy)) && isscalar(string(colorBy))
        name = string(colorBy);
        aliases = struct('components', "NumComponents", 'variables', "NumVariables", ...
            'r2', "R2CV", 'family', "Family", 'selection', "VarSelection");
        if ~ismember(name, models.Properties.VariableNames) && isfield(aliases, lower(name))
            name = aliases.(lower(name));   % a column of that name (a stage) wins
        end
        if ~ismember(name, models.Properties.VariableNames)
            error('patworks:plot:ColorBy', 'ColorBy "%s" is not a column of the screening table (%s).', ...
                name, strjoin(string(models.Properties.VariableNames), ", "));
        end
        values = models.(name)(passed);
        labels = struct('NumComponents', "Latent variables", 'NumVariables', "Variables", ...
            'R2CV', "R² (CV)", 'Family', "Preprocessing", 'VarSelection', "Variable selection");
        if isfield(labels, name)
            label = labels.(name);
        else
            label = name;
        end
    else
        if numel(colorBy) == height(models)
            values = reshape(colorBy, [], 1);
            values = values(passed);
        elseif numel(colorBy) == nnz(passed)
            values = reshape(colorBy, [], 1);
        else
            error('patworks:plot:ColorBy', 'ColorBy needs one value per screened model.');
        end
        label = "";
    end
end
