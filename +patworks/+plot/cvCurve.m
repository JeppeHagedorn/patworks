function h = cvCurve(search, data, options)
    %cvCurve - Plot RMSECV (and RMSEC) against the number of components
    %   H = patworks.plot.cvCurve(SEARCH) answers "how many latent
    %   variables?". SEARCH is a completed
    %   patworks.modelSelection.plsPathSearch (or plsdaPathSearch) result.
    %   The plot shows the cross-validated score of the chosen
    %   preprocessing candidate against the number of components and marks
    %   the selected count (SEARCH.BestNumComponents).
    %
    %   H = patworks.plot.cvCurve(SEARCH,D) also draws RMSEC, the
    %   calibration error of the refitted model on D, for every component
    %   count. D must be the calibration data the search ran on; the fitted
    %   preprocessing of SEARCH.BestEstimator is reused and only the final
    %   PLS is refitted with the largest component count (all smaller
    %   counts are nested in it). Units come from D's response.
    %
    %   Options:
    %       Candidate - preprocessing candidate to draw (default: the
    %                   chosen one, Results.PreprocessingCandidate(BestIndex))
    %       Title, Subtitle, Parent, Visible
    %
    %   H.Data has one row per drawn point (Curve, NumComponents, Value);
    %   H.Info holds Components, RMSECV, RMSEC, Chosen and ChosenScore.
    %
    %   Example:
    %       d = patworks.datasets.load("tablets");
    %       cal = d.role("calibration");
    %       s = patworks.modelSelection.makeSplits(cal.NumSamples, NumFolds=10);
    %       search = patworks.modelSelection.plsPathSearch( ...
    %           @(~) patworks.preprocessing.SNV(), struct('Name', "SNV"), 1:12, ...
    %           cal.X, cal.Y, Splits=s);
    %       patworks.plot.cvCurve(search, cal);
    %
    %   See also patworks.modelSelection.plsPathSearch, patworks.plot.scree
    arguments
        search (1,1) struct
        data = []
        options.Candidate double {mustBeScalarOrEmpty, mustBeInteger, mustBePositive} = []
        options.Title (1,1) string = "Prediction error vs components"
        options.Subtitle (1,1) string = missing
        options.Parent = []
        options.Visible {patworks.internal.mustBeOnOff} = "on"
    end
    options.Visible = patworks.internal.onOff(options.Visible);
    columns = {'PreprocessingCandidate', 'NumComponents', 'MeanScore', 'Status'};
    if ~all(isfield(search, {'Results', 'BestIndex', 'Scoring'})) || ~istable(search.Results) || ...
            ~all(ismember(columns, search.Results.Properties.VariableNames))
        error('patworks:plot:Search', 'Supply a completed plsPathSearch or plsdaPathSearch result.');
    end
    t = search.Results;
    scores = t.MeanScore;
    if ismember('SelectionScore', t.Properties.VariableNames)
        scores = t.SelectionScore;
    end
    scores(t.Status ~= "passed") = NaN;
    best = search.BestIndex;
    candidate = options.Candidate;
    if isempty(candidate)
        candidate = t.PreprocessingCandidate(best);
    end
    rows = find(t.PreprocessingCandidate == candidate);
    if isempty(rows)
        error('patworks:plot:Candidate', 'The search has no preprocessing candidate %d.', candidate);
    end
    [components, order] = sort(t.NumComponents(rows));
    rows = rows(order);
    rmsecv = scores(rows);
    if candidate == t.PreprocessingCandidate(best)
        chosen = t.NumComponents(best);
    else
        % Another candidate than the selected one: mark its best count in
        % the direction of the score (balanced accuracy is maximised).
        signed = rmsecv;
        if isfield(search, 'Direction') && string(search.Direction) == "maximize"
            signed = -signed;
        end
        [~, at] = min(signed);
        chosen = components(at);
    end
    metric = search.Scoring;
    if isa(metric, 'function_handle')
        metric = func2str(metric);
    end
    metric = string(metric);
    isRMSE = lower(metric) == "rmse";

    d = [];
    if ~isempty(data)
        d = patworks.plot.internal.asData(data);
    end
    rmsec = NaN(size(components));
    if isRMSE && ~isempty(d) && candidate == t.PreprocessingCandidate(best) && ...
            isfield(search, 'BestEstimator') && ~isempty(search.BestEstimator)
        rmsec = calibrationError(search.BestEstimator, d, components);
    end

    [fig, ax, owns] = patworks.plot.internal.canvas(options.Parent, "wide", options.Visible);
    S = patworks.plotting.Style;
    tab = patworks.plotting.internal.colorMap('tab10');
    graphics = struct();
    cvName = "RMSECV";
    if ~isRMSE
        cvName = "CV " + metric;
    end
    graphics.ChosenLine = xline(ax, chosen, ':', 'Color', S.ZeroLineColor, 'LineWidth', 1.2, ...
        'HandleVisibility', 'off');
    graphics.Calibration = [];
    series = gobjects(0, 1);
    names = strings(0, 1);
    if any(isfinite(rmsec))
        graphics.Calibration = plot(ax, components, rmsec, '-s', 'Color', tab(1, :), ...
            'MarkerFaceColor', tab(1, :), 'MarkerEdgeColor', [1 1 1], 'MarkerSize', 6.5, ...
            'LineWidth', S.LineWidth, 'DisplayName', "RMSEC");
        series(end+1, 1) = graphics.Calibration;
        names(end+1, 1) = "RMSEC";
    end
    graphics.CrossValidation = plot(ax, components, rmsecv, '-o', 'Color', tab(2, :), ...
        'MarkerFaceColor', tab(2, :), 'MarkerEdgeColor', [1 1 1], 'MarkerSize', 6.5, ...
        'LineWidth', S.LineWidth, 'DisplayName', cvName);
    patworks.plotting.internal.attachDataTips(graphics.CrossValidation, {}, ...
        XLabel="Components", YLabel=cvName);
    series(end+1, 1) = graphics.CrossValidation;
    names(end+1, 1) = cvName;
    chosenScore = rmsecv(components == chosen);
    if isempty(chosenScore)
        chosenScore = NaN;
    end
    graphics.Chosen = plot(ax, chosen, chosenScore(1), 'o', 'MarkerSize', 12, ...
        'MarkerEdgeColor', [0.15 0.15 0.15], 'LineWidth', 1.6, 'HandleVisibility', 'off');
    if numel(components) <= 25
        xticks(ax, unique(components));
    end
    xlim(ax, [min(components) - 0.5, max(components) + 0.5]);
    ax.YLimitMethod = 'padded';   % no marker on the frame

    graphics.Legend = [];
    if numel(series) > 1
        graphics.Legend = patworks.plotting.internal.enableInteractiveLegend(ax, ...
            series, cellstr(names), 'Location', patworks.plotting.internal.chooseCorner(ax));
    end
    units = "";
    if ~isempty(d) && d.NumResponses >= 1
        units = d.ResponseUnits(1);
    end
    card = sprintf("%d LV  ·  %s %s", chosen, cvName, ...
        patworks.plot.internal.formatValue(chosenScore(1)));
    if isRMSE && strlength(units) > 0
        card = card + " " + units;
    end
    rmsecChosen = rmsec(components == chosen);
    if ~isempty(rmsecChosen) && isfinite(rmsecChosen(1))
        card = card + "  ·  RMSEC " + patworks.plot.internal.formatValue(rmsecChosen(1));
        if strlength(units) > 0
            card = card + " " + units;
        end
    end
    graphics.Metrics = patworks.plot.internal.card(ax, card);

    if ~isRMSE
        yText = cvName;
    elseif strlength(units) > 0
        yText = "RMSE (" + units + ")";
    elseif ~isempty(d) && d.NumResponses >= 1
        yText = "RMSE (" + d.ResponseNames(1) + " units)";
    else
        yText = "RMSE (response units)";
    end
    subtitleText = options.Subtitle;
    if ismissing(subtitleText)
        subtitleText = sprintf("Preprocessing candidate %d", candidate);
        if isfield(search, 'BestEstimator') && ~isempty(search.BestEstimator) && ...
                candidate == t.PreprocessingCandidate(best)
            modelText = patworks.plot.internal.describeModel(search.BestEstimator);
            subtitleText = modelText;
        end
        if isfield(search, 'Aggregation')
            subtitleText = subtitleText + "  ·  " + string(search.Aggregation) + " CV";
        end
        if ~isempty(d)
            subtitleText = subtitleText + "  ·  " + patworks.plot.internal.describeData(d);
        end
    end
    patworks.plot.internal.finish(ax, options.Title, subtitleText, ...
        "Number of latent variables (LV)", yText);

    k = numel(components);
    data = table(repmat(cvName, k, 1), components, rmsecv, ...
        'VariableNames', {'Curve', 'NumComponents', 'Value'});
    if any(isfinite(rmsec))
        data = [table(repmat("RMSEC", k, 1), components, rmsec, ...
            'VariableNames', {'Curve', 'NumComponents', 'Value'}); data];
    end
    info = struct('Candidate', candidate, 'Components', components.', 'RMSECV', rmsecv.', ...
        'RMSEC', rmsec.', 'Chosen', chosen, 'ChosenScore', chosenScore(1), ...
        'Scoring', metric);
    h = patworks.plot.Plot(fig, ax, graphics, data, info, owns);
end

function rmsec = calibrationError(fitted, d, components)
    % Calibration RMSE per component count of the chosen model on D.
    rmsec = NaN(size(components));
    [fitted, estimator] = patworks.internal.unnestModel(fitted);
    if isa(fitted, 'patworks.Pipeline')
        X = fitted.transformThrough(d, numel(fitted.Steps) - 1);
    else
        X = d.X;
    end
    if ~isa(estimator, 'patworks.regression.PLS') || isa(estimator, 'patworks.classification.PLSDA')
        return
    end
    Y = d.Y;
    if isempty(Y) || size(Y, 2) ~= estimator.NumResponses || any(~isfinite(Y), 'all')
        error('patworks:plot:NoReference', ...
            'D must hold the calibration responses the search was run on.');
    end
    maxComponents = min(max(components), min(size(X)));
    refit = patworks.regression.PLS(NumComponents=maxComponents, Scale=estimator.Scale, ...
        Algorithm=estimator.Algorithm, DType=estimator.DType).fit(X, Y);
    paths = double(refit.predictAllComponents(X));   % A x n x q
    n = size(X, 1);
    for k = 1:numel(components)
        a = components(k);
        if a <= maxComponents
            prediction = reshape(paths(a, :, :), n, []);
            rmsec(k) = patworks.metrics.rmse(Y, prediction);
        end
    end
end
