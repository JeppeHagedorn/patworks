function h = regions(selector, data, options)
    %regions - Plot the selected wavelength regions over the mean spectrum
    %   H = patworks.plot.regions(SELECTOR,D) answers "which parts of the
    %   spectrum does the model use?": the mean spectrum of the SpectralData
    %   (or matrix) D is drawn along its axis and every contiguous run of
    %   selected variables is shaded as a light blue band. Selection is not
    %   a limit, so the bands are blue rather than coral.
    %
    %   SELECTOR may be:
    %       - a fitted selector (VIPSelector, CARSSelector, RangeSelector,
    %         IndexSelector, ...; anything with getSupport)
    %       - a fitted Pipeline; the masks of its selector steps are
    %         combined back onto the original axis
    %       - a result of patworks.modelSelection.intervalPLSSearch or
    %         multiIntervalPLSSearch (uses SupportMask, the chosen
    %         interval(s), BestNumComponents and BestScore)
    %       - a logical mask with one element per variable of D
    %
    %   Options:
    %       Axis     - axis for a plain matrix D (default 1:p)
    %       YLabel   - signal label (default D.Info.SignalLabel or Signal,
    %                  "Intensity" on a Raman axis, else "Signal")
    %       Title, Subtitle, Parent, Visible
    %
    %   H.Data has one row per selected region (Region, Low, High,
    %   FirstIndex, LastIndex, NumVariables); H.Info holds the SupportMask,
    %   NumSelected and, for interval searches, the chosen intervals.
    %
    %   Example:
    %       d = patworks.datasets.load("beer");
    %       cal = d.role("calibration");
    %       result = patworks.modelSelection.intervalPLSSearch(cal.X, cal.Y, ...
    %           Width=20, Components=1:5, FoldIDs=mod((0:39).', 5) + 1, ...
    %           Metadata=cal.metadata());
    %       patworks.plot.regions(result, cal);
    %
    %   See also patworks.modelSelection.intervalPLSSearch,
    %       patworks.featureSelection.VIPSelector, patworks.plot.spectra
    arguments
        selector
        data
        options.Axis = []
        options.YLabel (1,1) string = missing
        options.Title (1,1) string = "Selected regions"
        options.Subtitle (1,1) string = missing
        options.Parent = []
        options.Visible {patworks.internal.mustBeOnOff} = "on"
    end
    options.Visible = patworks.internal.onOff(options.Visible);
    d = patworks.plot.internal.asData(data, options.Axis);
    p = d.NumVariables;
    [mask, source] = supportOf(selector, p);

    x = d.Axis;
    changes = diff([0, double(mask), 0]);
    first = find(changes == 1);
    last = find(changes == -1) - 1;
    count = numel(first);
    low = zeros(count, 1); high = zeros(count, 1);
    bandLow = zeros(count, 1); bandHigh = zeros(count, 1);
    for k = 1:count
        low(k) = min(x(first(k)), x(last(k)));
        high(k) = max(x(first(k)), x(last(k)));
        edges = [lowerEdge(x, first(k)), upperEdge(x, last(k))];
        bandLow(k) = max(min(edges), min(x));
        bandHigh(k) = min(max(edges), max(x));
    end
    data = table((1:count).', low, high, first(:), last(:), last(:) - first(:) + 1, ...
        'VariableNames', {'Region', 'Low', 'High', 'FirstIndex', 'LastIndex', 'NumVariables'});

    [fig, ax, owns] = patworks.plot.internal.canvas(options.Parent, "spectral", options.Visible);
    tab10 = patworks.plotting.internal.colorMap('tab10');
    blue = tab10(1, :);
    graphics = struct();
    graphics.Regions = gobjects(0, 1);
    for k = 1:count
        graphics.Regions(k, 1) = xregion(ax, bandLow(k), bandHigh(k), ...
            'FaceColor', blue, 'FaceAlpha', 0.18, 'EdgeColor', 'none', ...
            'HandleVisibility', 'off');
    end
    nSelected = nnz(mask);
    selectedLabel = sprintf('Selected (%d of %d variables)', nSelected, p);
    if count > 0
        graphics.Regions(1).HandleVisibility = 'on';
        graphics.Regions(1).DisplayName = selectedLabel;
    end
    meanSpectrum = mean(d.X, 1);
    graphics.Mean = plot(ax, x, meanSpectrum, '-', 'Color', [0.20 0.20 0.20], ...
        'LineWidth', 1.5, 'DisplayName', sprintf('Mean spectrum (n = %d)', d.NumSamples));
    patworks.plotting.internal.attachDataTips(graphics.Mean, ...
        {'Selected', double(mask(:))}, XLabel=d.axisLabel(), YLabel="Mean");
    ax.XLimitMethod = 'tight';

    graphics.Legend = [];
    if count > 0
        graphics.Legend = patworks.plotting.internal.enableInteractiveLegend(ax, ...
            [graphics.Mean; graphics.Regions(1)], ...
            {graphics.Mean.DisplayName, selectedLabel}, ...
            'Location', patworks.plotting.internal.chooseCorner(ax));
    end

    card = sprintf("Selected %d of %d variables (%s %%) in %d region%s", nSelected, p, ...
        patworks.plot.internal.formatValue(100 * nSelected / max(p, 1)), count, plural(count));
    if ~isempty(source.Score)
        scoreText = source.ScoreName + " " + patworks.plot.internal.formatValue(source.Score);
        if source.ScoreName == "RMSECV" && d.NumResponses >= 1 && strlength(d.ResponseUnits(1)) > 0
            scoreText = scoreText + " " + d.ResponseUnits(1);
        end
        if ~isempty(source.NumComponents)
            scoreText = scoreText + sprintf("  ·  %d LV", source.NumComponents);
        end
        card(end+1, 1) = scoreText;
    end
    graphics.Metrics = patworks.plot.internal.card(ax, card);

    yText = patworks.plot.internal.signalLabel(d, options.YLabel);
    subtitleText = options.Subtitle;
    if ismissing(subtitleText)
        subtitleText = source.Text + "  ·  " + patworks.plot.internal.describeData(d);
    end
    patworks.plot.internal.finish(ax, options.Title, subtitleText, d.axisLabel(), yText);

    info = struct('SupportMask', mask, 'NumSelected', nSelected, 'NumVariables', p, ...
        'NumRegions', count, 'Source', source.Kind, 'Intervals', source.Intervals, ...
        'NumComponents', source.NumComponents, 'Score', source.Score, ...
        'MeanSpectrum', meanSpectrum);
    h = patworks.plot.Plot(fig, ax, graphics, data, info, owns);
end

function [mask, source] = supportOf(selector, p)
    source = struct('Kind', "", 'Text', "", 'Intervals', [], 'NumComponents', [], ...
        'Score', [], 'ScoreName', "");
    if islogical(selector) && isvector(selector)
        mask = reshape(selector, 1, []);
        source.Kind = "mask";
        source.Text = "Variable mask";
    elseif isstruct(selector) && isscalar(selector) && isfield(selector, 'SupportMask')
        mask = reshape(logical(selector.SupportMask), 1, []);
        source.Kind = "interval search";
        if isfield(selector, 'SelectedIntervalIndices')
            source.Intervals = reshape(selector.SelectedIntervalIndices, 1, []);
            strategy = "";
            if isfield(selector, 'Strategy')
                strategy = " (" + string(selector.Strategy) + ")";
            end
            source.Text = "Interval search" + strategy + "  ·  intervals " + ...
                strjoin(string(source.Intervals), ", ");
        elseif isfield(selector, 'BestIntervalIndex')
            source.Intervals = selector.BestIntervalIndex;
            source.Text = "iPLS  ·  interval " + string(selector.BestIntervalIndex);
        else
            source.Text = "Selection";
        end
        if isfield(selector, 'BestNumComponents') && ~isempty(selector.BestNumComponents)
            source.NumComponents = double(selector.BestNumComponents);
            source.Text = source.Text + sprintf("  ·  %d LV", source.NumComponents);
        end
        if isfield(selector, 'BestScore') && ~isempty(selector.BestScore)
            source.Score = double(selector.BestScore);
            source.ScoreName = "CV score";
            if isfield(selector, 'Scoring') && (isstring(selector.Scoring) || ischar(selector.Scoring)) ...
                    && lower(string(selector.Scoring)) == "rmse"
                source.ScoreName = "RMSECV";
            end
        end
    elseif isa(selector, 'patworks.Pipeline')
        mask = true(1, p);
        found = false;
        steps = patworks.diagnostics.internal.modelSteps(selector);   % nested Pipelines too
        for k = 1:numel(steps)
            step = steps{k};
            if ismethod(step, 'getSupport')
                local = reshape(logical(step.getSupport()), 1, []);
                kept = find(mask);
                if numel(local) ~= numel(kept)
                    error('patworks:plot:SupportSize', ...
                        'Pipeline step %d selects from %d variables, but %d reach it.', ...
                        k, numel(local), numel(kept));
                end
                mask(kept(~local)) = false;
                found = true;
            elseif isprop(step, 'NumFeaturesIn') && isprop(step, 'NumFeaturesOut') && ...
                    step.NumFeaturesOut ~= step.NumFeaturesIn
                break   % a projection: later steps no longer map to the axis
            end
        end
        if ~found
            error('patworks:plot:NoSelection', 'The pipeline contains no fitted selector step.');
        end
        source.Kind = "pipeline";
        source.Text = patworks.plot.internal.describeModel(selector);
    elseif isobject(selector) && ismethod(selector, 'getSupport')
        mask = reshape(logical(selector.getSupport()), 1, []);
        source.Kind = "selector";
        pieces = split(string(class(selector)), ".");
        source.Text = pieces(end);
    else
        error('patworks:plot:NoSelection', ['Supply a fitted selector, a pipeline with a ' ...
            'selector, an interval search result or a logical mask.']);
    end
    if numel(mask) ~= p
        error('patworks:plot:SupportSize', ...
            'The selection covers %d variables but the data have %d.', numel(mask), p);
    end
end

function value = lowerEdge(x, i)
    if numel(x) == 1
        value = x(1) - 0.5;
    elseif i > 1
        value = (x(i - 1) + x(i)) / 2;
    else
        value = x(1) - (x(2) - x(1)) / 2;
    end
end

function value = upperEdge(x, j)
    p = numel(x);
    if p == 1
        value = x(1) + 0.5;
    elseif j < p
        value = (x(j) + x(j + 1)) / 2;
    else
        value = x(p) + (x(p) - x(p - 1)) / 2;
    end
end

function s = plural(count)
    s = "s";
    if count == 1
        s = "";
    end
end
