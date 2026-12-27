function h = candidates(search, data, options)
    %candidates - Plot the CV curve of every preprocessing candidate
    %   H = patworks.plot.candidates(SEARCH) answers "which preprocessing,
    %   and how many components?" in one figure: one cross-validation curve
    %   per preprocessing candidate against the number of components, the
    %   chosen candidate drawn thicker and its chosen count ringed. SEARCH
    %   is a completed patworks.modelSelection.plsPathSearch or
    %   plsdaPathSearch, or a gridSearch/randomSearch whose candidates have
    %   a component parameter (NumComponents, Components, NumLV, LV); the
    %   other varying parameters then define the candidates. Scores are the
    %   search's SelectionScore (MeanScore when absent); failed fits leave
    %   gaps. patworks.plot.cvCurve shows one candidate with RMSEC.
    %
    %   Only the TopK candidates with the best score at any component
    %   count are drawn (the chosen one always); the subtitle says how many
    %   were left out. When the search used ScoreTolerance, the numerical
    %   optimum is marked with a diamond and a coral dashed line marks the
    %   tolerance limit within which the fewest components were chosen.
    %
    %   H = patworks.plot.candidates(SEARCH,D) takes the response units
    %   from the SpectralData D the search ran on.
    %
    %   Options:
    %       TopK               - most candidates to draw (default 8); above
    %                            nine the curve colours repeat
    %       Labels             - one legend label per candidate, in search
    %                            order (default: the varying settings)
    %       ComponentParameter - component field of a gridSearch (default
    %                            found by name)
    %       Compare            - a second search over the same candidates
    %                            (e.g. independent fits vs a component
    %                            path); its scores are drawn as crosses and
    %                            matched by the values of the varying
    %                            settings, else by a candidate label that
    %                            stands for one setting in each search
    %       CompareName        - legend text of Compare (default "Second search")
    %       Units              - response units for the score label
    %       Title, Subtitle, Parent, Visible
    %
    %   H.Data has one row per drawn point (Series, Candidate, Label,
    %   NumComponents, Score, Rank). H.Info holds Labels and BestScores of
    %   all candidates, Ranking, Shown, NumCandidates, NumShown, Chosen,
    %   ChosenComponents, ChosenScore, OptimalComponents, OptimalScore,
    %   ScoreTolerance, Scoring, Direction and MaxAbsDifference (Compare).
    %
    %   Example:
    %       d = patworks.datasets.load("beer"); cal = d.role("calibration");
    %       windows = struct('Window', {7, 11, 15, 21});
    %       factory = @(c) patworks.Pipeline({patworks.preprocessing.SavGol( ...
    %           Window=c.Window, PolyOrder=2, Derivative=1)});
    %       s = patworks.modelSelection.makeSplits(cal.NumSamples, NumFolds=5);
    %       search = patworks.modelSelection.plsPathSearch(factory, windows, 1:8, ...
    %           cal.X, cal.Y, Splits=s);
    %       patworks.plot.candidates(search, cal);
    %
    %   See also patworks.plot.cvCurve, patworks.plot.tuning,
    %       patworks.modelSelection.plsPathSearch
    arguments
        search (1,1) struct
        data = []
        options.TopK (1,1) double {mustBeInteger, mustBePositive} = 8
        options.Labels string = strings(0, 1)
        options.ComponentParameter (1,1) string = missing
        options.Compare = []
        options.CompareName (1,1) string = "Second search"
        options.Units (1,1) string = missing
        options.Title (1,1) string = "Preprocessing candidates"
        options.Subtitle (1,1) string = missing
        options.Parent = []
        options.Visible {patworks.internal.mustBeOnOff} = "on"
    end
    options.Visible = patworks.internal.onOff(options.Visible);
    d = [];
    if ~isempty(data)
        d = patworks.plot.internal.asData(data);
    end
    units = "";
    if ~ismissing(options.Units)
        units = options.Units;
    elseif ~isempty(d) && d.NumResponses >= 1
        units = d.ResponseUnits(1);
    end
    main = readSearch(search, options.ComponentParameter, units);
    count = numel(main.Labels);
    labels = main.Labels;
    if ~isempty(options.Labels)
        if numel(options.Labels) ~= count
            error('patworks:plot:Labels', 'Labels needs one entry per candidate (%d).', count);
        end
        labels = reshape(options.Labels, [], 1);
    else
        setting = main.Settings([main.Settings.Varying]);
        if isscalar(setting) && setting.IsNumeric
            labels = setting.Name + " " + labels;   % a bare number says nothing
        end
    end

    % ---- rank candidates by their best score at any component count
    bestScores = NaN(count, 1);
    for c = 1:count
        values = main.Scores(main.Candidate == c);
        if any(isfinite(values))
            if main.Direction == "maximize"
                bestScores(c) = max(values);
            else
                bestScores(c) = min(values);
            end
        end
    end
    signed = bestScores;
    if main.Direction == "maximize"
        signed = -signed;
    end
    signed(isnan(signed)) = Inf;
    [~, ranking] = sortrows([signed, (1:count).'], [1 2]);
    rankOf = zeros(count, 1);
    rankOf(ranking) = (1:count).';
    shown = ranking(1:min(options.TopK, count));
    if ~ismember(main.Chosen, shown)
        shown = [shown(1:end-1); main.Chosen];
    end
    shown = ranking(ismember(ranking, shown));   % keep rank order

    compare = [];
    maxDifference = NaN;
    if ~isempty(options.Compare)
        if ~isstruct(options.Compare) || ~isscalar(options.Compare)
            error('patworks:plot:Compare', 'Compare must be a completed search result.');
        end
        compare = readSearch(options.Compare, options.ComponentParameter, units);
        partnerOf = matchCandidates(main, compare);
        maxDifference = compareDifference(main, compare, partnerOf);
    end

    [fig, ax, owns] = patworks.plot.internal.canvas(options.Parent, "wide", options.Visible);
    S = patworks.plotting.Style;
    graphics = struct('Curves', gobjects(0, 1), 'Compare', gobjects(0, 1), 'Chosen', [], ...
        'Optimum', [], 'Tolerance', [], 'Legend', [], 'Metrics', []);
    legendHandles = gobjects(0, 1);
    legendLabels = strings(0, 1);
    rows = cell(numel(shown), 1);
    compareRows = cell(numel(shown), 1);
    for k = 1:numel(shown)
        c = shown(k);
        color = patworks.plot.internal.roleStyle("candidate " + c, k);
        members = find(main.Candidate == c);
        [components, order] = sort(main.Components(members));
        members = members(order);
        score = main.Scores(members);
        width = 1.3; marker = 5;
        if c == main.Chosen
            width = 2.6; marker = 7;
        end
        curve = plot(ax, components, score, '-o', 'Color', color, 'MarkerFaceColor', color, ...
            'MarkerEdgeColor', [1 1 1], 'MarkerSize', marker, 'LineWidth', width, ...
            'DisplayName', labels(c));
        patworks.plotting.internal.attachDataTips(curve, {"Candidate", repmat(labels(c), numel(score), 1)}, ...
            XLabel="Components", YLabel=main.Name);
        graphics.Curves(end+1, 1) = curve;
        legendHandles(end+1, 1) = curve; %#ok<AGROW>
        legendLabels(end+1, 1) = labels(c); %#ok<AGROW>
        rows{k} = table(repmat("search", numel(score), 1), repmat(c, numel(score), 1), ...
            repmat(labels(c), numel(score), 1), components, score, repmat(rankOf(c), numel(score), 1), ...
            'VariableNames', {'Series', 'Candidate', 'Label', 'NumComponents', 'Score', 'Rank'});
        if ~isempty(compare)
            other = partnerOf(c);
            if other > 0
                partners = find(compare.Candidate == other);
                [otherComponents, order] = sort(compare.Components(partners));
                otherScore = compare.Scores(partners(order));
                graphics.Compare(end+1, 1) = plot(ax, otherComponents, otherScore, 'x', ...
                    'Color', color, 'MarkerSize', 10, 'LineWidth', 1.4, 'HandleVisibility', 'off');
                compareRows{k} = table(repmat(options.CompareName, numel(otherScore), 1), ...
                    repmat(c, numel(otherScore), 1), repmat(labels(c), numel(otherScore), 1), ...
                    otherComponents, otherScore, repmat(rankOf(c), numel(otherScore), 1), ...
                    'VariableNames', {'Series', 'Candidate', 'Label', 'NumComponents', 'Score', 'Rank'});
            end
        end
    end
    if ~isempty(compare)
        key = plot(ax, NaN, NaN, 'x', 'Color', [0.35 0.35 0.35], 'MarkerSize', 10, ...
            'LineWidth', 1.4, 'DisplayName', options.CompareName);
        legendHandles(end+1, 1) = key;
        legendLabels(end+1, 1) = options.CompareName;
    end

    graphics.Chosen = plot(ax, main.ChosenComponents, main.ChosenScore, 'o', 'MarkerSize', 14, ...
        'MarkerEdgeColor', [0.12 0.12 0.12], 'LineWidth', 1.6, 'HandleVisibility', 'off');
    showOptimum = main.OptimalIndex ~= main.BestIndex;
    if showOptimum
        graphics.Optimum = plot(ax, main.OptimalComponents, main.OptimalScore, 'd', 'MarkerSize', 12, ...
            'MarkerEdgeColor', [0.12 0.12 0.12], 'LineWidth', 1.3, 'DisplayName', "Numerical optimum");
        legendHandles(end+1, 1) = graphics.Optimum;
        legendLabels(end+1, 1) = "Numerical optimum";
    end
    if main.Tolerance > 0
        limit = main.OptimalScore + main.Tolerance;
        if main.Direction == "maximize"
            limit = main.OptimalScore - main.Tolerance;
        end
        coral = patworks.plotting.internal.colorRgb(S.ThresholdColor);
        graphics.Tolerance = yline(ax, limit, '--', 'Color', coral, 'LineWidth', 1.2, ...
            'DisplayName', "Tolerance limit");
        legendHandles(end+1, 1) = graphics.Tolerance;
        legendLabels(end+1, 1) = "Tolerance limit";
    end
    ax.YLimitMethod = 'padded';   % no marker on the frame
    patworks.plotting.internal.includeInLimits(ax, graphics.Tolerance);
    allComponents = unique(main.Components);
    if numel(allComponents) <= 25
        xticks(ax, allComponents);
    end
    xlim(ax, [min(allComponents) - 0.5, max(allComponents) + 0.5]);
    location = patworks.plotting.internal.chooseCorner(ax);
    if numel(legendLabels) > 4
        location = "eastoutside";
    end
    graphics.Legend = patworks.plotting.internal.enableInteractiveLegend(ax, ...
        legendHandles, cellstr(legendLabels), 'Location', location);
    if isgraphics(graphics.Legend)
        graphics.Legend.Interpreter = 'none';
    end

    unitText = main.UnitText;
    card = [ ...
        "Chosen: " + labels(main.Chosen) + "  ·  " + main.CountPrefix + main.ChosenComponents + ...
            main.CountSuffix; ...
        main.Name + " " + patworks.plot.internal.formatValue(main.ChosenScore) + unitText];
    if showOptimum
        card(end+1, 1) = "Optimum " + main.CountPrefix + main.OptimalComponents + main.CountSuffix + ": " + ...
            patworks.plot.internal.formatValue(main.OptimalScore) + unitText + ...
            " (tolerance " + patworks.plot.internal.formatValue(main.Tolerance) + ")";
    end
    if ~isempty(compare)
        card(end+1, 1) = "Largest difference to " + options.CompareName + " " + ...
            patworks.plot.internal.formatValue(maxDifference) + unitText;
    end
    graphics.Metrics = patworks.plot.internal.card(ax, card);

    subtitleText = options.Subtitle;
    if ismissing(subtitleText)
        pieces = sprintf("%d candidates", count);
        if numel(shown) < count
            pieces = sprintf("best %d of %d candidates shown", numel(shown), count);
        end
        if isfinite(main.NumFolds)
            pieces(end+1) = sprintf("%d CV folds", main.NumFolds);
        end
        if isfield(search, 'Aggregation')
            pieces(end+1) = string(search.Aggregation) + " score";
        end
        if ~isempty(d)
            pieces(end+1) = patworks.plot.internal.describeData(d);
        end
        if numel(shown) > 9   % the palette of roleStyle: tab10 without coral
            pieces(end+1) = "curve colours repeat";
        end
        subtitleText = strjoin(pieces, "  ·  ");
    end
    patworks.plot.internal.finish(ax, options.Title, subtitleText, main.XLabel, ...
        main.Label + ", " + main.Better);

    data = vertcat(rows{:}, compareRows{~cellfun(@isempty, compareRows)});
    info = struct('Labels', labels, 'BestScores', bestScores, 'Ranking', ranking, ...
        'Shown', shown, 'NumCandidates', count, 'NumShown', numel(shown), ...
        'Chosen', main.Chosen, 'ChosenComponents', main.ChosenComponents, ...
        'ChosenScore', main.ChosenScore, 'OptimalComponents', main.OptimalComponents, ...
        'OptimalScore', main.OptimalScore, 'ScoreTolerance', main.Tolerance, ...
        'Scoring', main.Metric, 'Direction', main.Direction, 'MaxAbsDifference', maxDifference);
    h = patworks.plot.Plot(fig, ax, graphics, data, info, owns);
end

function s = readSearch(search, componentParameter, units)
    % Candidate index, component count and score of every Results row.
    sc = patworks.plot.internal.dScoring(search, units);
    t = search.Results;
    names = string(t.Properties.VariableNames);
    s = sc;
    s.CountPrefix = "";
    s.CountSuffix = " LV";
    s.XLabel = "Number of latent variables (LV)";
    if all(ismember(["PreprocessingCandidate", "NumComponents"], names))
        candidate = double(t.PreprocessingCandidate);
        components = double(t.NumComponents);
        [ids, first] = unique(candidate, 'stable');
        recipes = cell(numel(ids), 1);
        for k = 1:numel(ids)
            parameters = t.Parameters{first(k)};
            recipes{k} = struct();
            if isstruct(parameters) && isfield(parameters, 'Preprocessing')
                recipes{k} = parameters.Preprocessing;
            end
            if ~isstruct(recipes{k}) || ~isscalar(recipes{k})
                recipes{k} = struct('Preprocessing', recipes{k});
            end
        end
        [~, candidate] = ismember(candidate, ids);
        others = patworks.plot.internal.dParameters(recipes);
        s.Settings = others;
        first = (1:numel(ids)).';
    else
        columns = patworks.plot.internal.dParameters(t.Parameters);
        allNames = [columns.Name];
        if ismissing(componentParameter)
            hit = find(patworks.plot.internal.isComponentCount(allNames) & [columns.IsNumeric], 1);
        else
            hit = find(allNames == componentParameter, 1);
            if ~isempty(hit) && ~columns(hit).IsNumeric
                error('patworks:plot:ComponentParameter', 'Parameter "%s" is not numeric.', componentParameter);
            end
        end
        if isempty(hit)
            error('patworks:plot:ComponentParameter', ['The search has no component parameter; ' ...
                'name it with ComponentParameter=<field> (%s).'], strjoin(allNames, ", "));
        end
        components = columns(hit).Values;
        if ~patworks.plot.internal.isComponentCount(allNames(hit))
            s.XLabel = allNames(hit);
            s.CountPrefix = allNames(hit) + " ";
            s.CountSuffix = "";
        end
        s.Settings = columns((1:numel(columns)) ~= hit);
        others = s.Settings([s.Settings.Varying]);
        key = repmat("", height(t), 1);
        for j = 1:numel(others)
            key = key + others(j).Key + char(31);
        end
        [~, first, candidate] = unique(key, 'stable');
    end
    best = search.BestIndex;
    optimal = best;
    if isfield(search, 'OptimalIndex') && ~isempty(search.OptimalIndex)
        optimal = search.OptimalIndex;
    end
    tolerance = 0;
    if isfield(search, 'ScoreTolerance') && ~isempty(search.ScoreTolerance)
        tolerance = double(search.ScoreTolerance);
    end
    s.Candidate = candidate(:);
    s.Components = components(:);
    s.First = first(:);
    s.Labels = varyingLabels(others, first);
    s.Ambiguous = ambiguousText(others, first);
    s.BestIndex = best;
    s.Chosen = candidate(best);
    s.ChosenComponents = components(best);
    s.ChosenScore = sc.Scores(best);
    s.OptimalIndex = optimal;
    s.OptimalComponents = components(optimal);
    s.OptimalScore = sc.Scores(optimal);
    s.Tolerance = tolerance;
end

function labels = varyingLabels(columns, rows)
    % "value" for one varying setting, "name=value, ..." for several.
    varying = columns([columns.Varying]);
    labels = "Candidate " + string((1:numel(rows)).');
    if isempty(varying)
        if numel(rows) == 1
            labels = "All candidates";
        end
        return
    end
    labels = strings(numel(rows), 1);
    for k = 1:numel(rows)
        if isscalar(varying)
            labels(k) = varying.Text(rows(k));
        else
            pieces = strings(1, numel(varying));
            for j = 1:numel(varying)
                pieces(j) = varying(j).Name + "=" + varying(j).Text(rows(k));
            end
            labels(k) = strjoin(pieces, ", ");
        end
    end
end

function partnerOf = matchCandidates(main, compare)
    % Candidate of COMPARE for each candidate of MAIN, 0 for none. Equal
    % values of the settings that vary in either search decide. The label
    % decides for what is left, such as a setting the other search does not
    % hold, unless its text stands for several values: the numbers of
    % "EMSC", "EMSC (2)" follow the order within one search.
    count = numel(main.Labels);
    partnerOf = zeros(count, 1);
    names = unique([varyingNames(main.Settings); varyingNames(compare.Settings)]);
    if ~isempty(names) && all(ismember(names, settingNames(main.Settings))) && ...
            all(ismember(names, settingNames(compare.Settings)))
        mainValues = settingValues(main, names);
        otherValues = settingValues(compare, names);
        for c = 1:count
            for k = 1:numel(compare.Labels)
                if isequaln(mainValues(c, :), otherValues(k, :))
                    partnerOf(c) = k;
                    break
                end
            end
        end
    end
    free = ~compare.Ambiguous;
    free(partnerOf(partnerOf > 0)) = false;
    for c = reshape(find(partnerOf == 0 & ~main.Ambiguous), 1, [])
        same = find(free & compare.Labels == main.Labels(c), 1);
        if ~isempty(same)
            partnerOf(c) = same;
        end
    end
end

function names = settingNames(columns)
    % Field names of the settings as a string column, also for no settings.
    names = strings(numel(columns), 1);
    for j = 1:numel(columns)
        names(j) = columns(j).Name;
    end
end

function names = varyingNames(columns)
    names = settingNames(columns([columns.Varying]));
end

function values = settingValues(s, names)
    % Values of the settings NAMES, one row per candidate.
    [~, where] = ismember(names, settingNames(s.Settings));
    values = cell(numel(s.First), numel(names));
    for j = 1:numel(names)
        values(:, j) = s.Settings(where(j)).Raw(s.First);
    end
end

function ambiguous = ambiguousText(columns, rows)
    % True for candidates with a varying setting whose text is not unique.
    ambiguous = false(numel(rows), 1);
    for column = reshape(columns([columns.Varying]), 1, [])
        ambiguous = ambiguous | column.Shared(rows);
    end
end

function difference = compareDifference(main, compare, partnerOf)
    % Largest absolute score difference over matching (candidate, components) pairs.
    mainKey = string(partnerOf(main.Candidate)) + char(31) + string(main.Components);
    otherKey = string(compare.Candidate) + char(31) + string(compare.Components);
    [found, where] = ismember(mainKey, otherKey);
    if ~any(found)
        error('patworks:plot:Compare', ['Compare shares no candidate and component count ' ...
            'with the search; both must list the same candidates.']);
    end
    gaps = abs(main.Scores(found) - compare.Scores(where(found)));
    difference = max(gaps(isfinite(gaps)), [], 'omitnan');
    if isempty(difference)
        difference = NaN;
    end
end
