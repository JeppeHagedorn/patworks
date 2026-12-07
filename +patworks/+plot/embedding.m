function h = embedding(model, data, options)
    %embedding - Plot a two-dimensional UMAP or t-SNE map of the samples
    %   H = patworks.plot.embedding(MODEL) draws the training coordinates of
    %   a fitted patworks.decomposition.UMAP or TSNE (or a pipeline ending
    %   in one). It answers "which samples are neighbours?": nearby points
    %   had similar (preprocessed) spectra.
    %
    %   Read the map for local neighbourhoods only. The axes have no units,
    %   and distances between clusters, cluster sizes and densities are not
    %   meaningful in UMAP or t-SNE maps; another seed or setting can move
    %   clusters around while keeping their members together.
    %
    %   H = patworks.plot.embedding(MODEL,D) maps the SpectralData (or
    %   matrix) D. When D holds the training rows (after the pipeline's
    %   fitted preprocessing, to 1e-10 relative) the stored training
    %   coordinates are drawn. Other rows are placed with UMAP's transform
    %   against the fixed training map; exact t-SNE is transductive and has
    %   no transform, so a TSNE accepts only its training rows.
    %   ShowReference=true draws the training map in light grey underneath, so
    %   new rows can be read against it.
    %
    %   H = patworks.plot.embedding(Y,D) draws a plain n-by-2 (or wider)
    %   matrix Y of map coordinates; D, when given, supplies sample IDs and
    %   ColorBy columns. AxisLabel names the axes (default "Embedding").
    %
    %   With a categorical ColorBy (classes, roles, batches) the card shows
    %   the neighbourhood purity: the fraction of each sample's Neighbors
    %   nearest map neighbours (default 5) that share its group, averaged
    %   over samples, next to the value expected by chance for the same
    %   group sizes.
    %
    %   Options:
    %       Components - two map coordinates to draw (default [1 2])
    %       ColorBy    - response name, Samples column, "role" or vector
    %       Neighbors  - neighbours for the purity (default 5)
    %       ShowReference - draw the training map underneath (default false)
    %       AxisLabel  - axis name for a plain matrix (default "Embedding")
    %       Title, Subtitle, Parent, Visible
    %
    %   H.Data has one row per drawn sample (SampleID, Coordinate1,
    %   Coordinate2, and Color and NeighborPurity when coloured); H.Info
    %   holds Method, Components, Settings (neighbours and minimum distance
    %   for UMAP, perplexity and KL divergence for t-SNE), IsTraining,
    %   NumNeighbors, Purity, ChancePurity and ReferenceCoordinates.
    %
    %   Example:
    %       d = patworks.datasets.load("tablets");
    %       cal = d.role("calibration");
    %       model = fit(patworks.Pipeline({patworks.preprocessing.SNV(), ...
    %           patworks.decomposition.UMAP(NumNeighbors=10)}), cal);
    %       patworks.plot.embedding(model, cal, ColorBy="API");
    %       patworks.plot.embedding(model, d.role("test"), ShowReference=true);
    %
    %   See also patworks.decomposition.UMAP, patworks.decomposition.TSNE,
    %       patworks.plot.scores
    arguments
        model
        data = []
        options.Components (1,2) double {mustBeInteger, mustBePositive} = [1 2]
        options.ColorBy = []
        options.Neighbors (1,1) double {mustBeInteger, mustBePositive} = 5
        options.ShowReference (1,1) logical = false
        options.AxisLabel (1,1) string = "Embedding"
        options.Title (1,1) string = missing
        options.Subtitle (1,1) string = missing
        options.Parent = []
        options.Visible {patworks.internal.mustBeOnOff} = "on"
    end
    options.Visible = patworks.internal.onOff(options.Visible);
    c = options.Components;
    estimator = [];
    isTraining = false;
    modelSettings = struct();
    settingsText = "";
    prepText = "";
    if isnumeric(model)
        coordinates = double(model);
        if ~ismatrix(coordinates) || size(coordinates, 2) < 2 || isempty(coordinates)
            error('patworks:plot:Embedding', ...
                'Supply a fitted UMAP or TSNE, a pipeline ending in one, or an n-by-2 coordinate matrix.');
        end
        n = size(coordinates, 1);
        if isempty(data)
            d = patworks.SpectralData(zeros(n, 0));
        else
            d = patworks.plot.internal.asData(data);
            if d.NumSamples ~= n
                error('patworks:plot:Data', 'D needs one row per map point (%d).', n);
            end
        end
        method = options.AxisLabel;
        if options.ShowReference
            error('patworks:plot:Reference', 'ShowReference=true needs a fitted UMAP or TSNE model.');
        end
    else
        [estimator, steps] = embeddingModel(model);
        prepText = strjoin(steps, " + ");
        if isa(estimator, 'patworks.decomposition.UMAP')
            method = "UMAP";
            modelSettings = struct('NumNeighbors', estimator.NumNeighbors, 'MinDist', estimator.MinDist);
            settingsText = sprintf("%d neighbours  ·  min dist %s", estimator.NumNeighbors, ...
                patworks.plot.internal.formatValue(estimator.MinDist));
        else
            method = "t-SNE";
            modelSettings = struct('Perplexity', estimator.Perplexity, 'KLDivergence', estimator.KLDivergence);
            settingsText = "perplexity " + patworks.plot.internal.formatValue(estimator.Perplexity);
            if isfinite(estimator.KLDivergence)
                settingsText = settingsText + "  ·  KL " + ...
                    patworks.plot.internal.formatValue(estimator.KLDivergence);
            end
        end
        if isempty(data)
            coordinates = estimator.Embedding;
            d = patworks.SpectralData(zeros(size(coordinates, 1), 0));
            isTraining = true;
        else
            d = patworks.plot.internal.asData(data);
            X = d.X;
            if isa(model, 'patworks.Pipeline') && numel(model.Steps) > 1
                X = model.transformThrough(d, numel(model.Steps) - 1);
            end
            X = double(X);
            training = estimator.TrainingData;
            if isequal(size(X), size(training)) && all(abs(X - training) <= ...
                    1e-10 * max(1, max(abs(training), [], 'all')), 'all')
                coordinates = estimator.Embedding;
                isTraining = true;
            elseif method == "t-SNE"
                error('patworks:plot:Transductive', ['Exact t-SNE has no transform for new rows: ' ...
                    'D must be the training data (or omit D). Use UMAP to place new rows.']);
            else
                coordinates = transform(estimator, X);
            end
        end
        coordinates = double(coordinates);
    end
    if any(c > size(coordinates, 2))
        error('patworks:plot:Components', 'The map has %d coordinates.', size(coordinates, 2));
    end
    n = size(coordinates, 1);
    x = coordinates(:, c(1));
    y = coordinates(:, c(2));
    xText = method + " " + string(c(1));
    yText = method + " " + string(c(2));
    spec = patworks.plot.internal.colorSpec(d, options.ColorBy);

    [fig, ax, owns] = patworks.plot.internal.canvas(options.Parent, "square", options.Visible);
    graphics = struct();
    graphics.Reference = [];
    reference = zeros(0, 2);
    if options.ShowReference && ~isTraining
        reference = estimator.Embedding(:, c);
        graphics.Reference = scatter(ax, reference(:, 1), reference(:, 2), 18, [0.72 0.72 0.72], ...
            'o', 'filled', 'MarkerFaceAlpha', 0.6, 'DisplayName', "Training map");
    end
    [graphics.Points, legendLabels, graphics.Colorbar] = patworks.plot.internal.drawPoints( ...
        ax, x, y, spec, d.SampleID, XLabel=xText, YLabel=yText);

    % Neighbourhood purity of a categorical colouring.
    k = NaN;
    purity = NaN;
    chance = NaN;
    perSample = NaN(n, 1);
    if spec.Kind == "categorical" && nnz(~ismember(spec.Groups, unique(spec.Values(spec.Missing)))) >= 2
        labelled = spec.Values;
        labelled(spec.Missing) = missing;   % samples without a group count in neither purity nor chance
        [perSample, k] = neighbourPurity([x y], labelled, options.Neighbors);
        valid = isfinite(perSample);
        purity = mean(perSample(valid));
        groups = spec.Values(valid);
        counts = zeros(numel(spec.Groups), 1);
        for g = 1:numel(spec.Groups)
            counts(g) = nnz(groups == spec.Groups(g));
        end
        m = nnz(valid);
        chance = sum(counts .* (counts - 1)) / (m * (m - 1));
    end
    graphics.Metrics = [];
    if isfinite(purity)
        groupWord = lower(spec.Label);
        if strlength(groupWord) == 0
            groupWord = "group";
        end
        graphics.Metrics = patworks.plot.internal.card(ax, sprintf("%d-NN %s purity %s  ·  chance %s", ...
            k, groupWord, patworks.plot.internal.formatValue(purity), ...
            patworks.plot.internal.formatValue(chance)));
    end

    graphics.Legend = [];
    series = reshape(graphics.Points, [], 1);
    names = reshape(legendLabels, [], 1);
    if ~isempty(graphics.Reference)
        series = [graphics.Reference; series];
        if spec.Kind == "categorical"
            names = ["Training map"; names];
        else
            names = ["Training map"; "New rows"];
        end
    end
    if numel(series) > 1 && numel(names) == numel(series)
        graphics.Legend = patworks.plotting.internal.enableInteractiveLegend(ax, ...
            series, cellstr(names), ...
            'Location', patworks.plot.internal.legendCorner(ax, graphics.Metrics));
    end

    subtitleText = options.Subtitle;
    if ismissing(subtitleText)
        pieces = method;
        if strlength(settingsText) > 0
            pieces(end+1) = settingsText;
        end
        if strlength(prepText) > 0
            pieces(end+1) = prepText;
        end
        if isempty(data)
            if ~isempty(estimator)
                pieces(end+1) = "training map, n = " + string(n);
            else
                pieces(end+1) = "n = " + string(n);
            end
        elseif isTraining || isempty(estimator)
            pieces(end+1) = patworks.plot.internal.describeData(d);
        else
            pieces(end+1) = "new rows: " + patworks.plot.internal.describeData(d);
        end
        subtitleText = strjoin(pieces, "  ·  ");
    end
    titleText = options.Title;
    if ismissing(titleText)
        titleText = method + " map";
    end
    patworks.plot.internal.finish(ax, titleText, subtitleText, xText, yText);

    data = table(d.SampleID, x, y, 'VariableNames', {'SampleID', 'Coordinate1', 'Coordinate2'});
    data = patworks.plot.internal.addColorColumns(data, spec);
    if isfinite(purity)
        data.NeighborPurity = perSample;
    end
    info = struct('Method', method, 'Components', c, 'Settings', modelSettings, ...
        'IsTraining', isTraining, 'NumNeighbors', k, 'Purity', purity, ...
        'ChancePurity', chance, 'ReferenceCoordinates', reference, ...
        'ColorKind', spec.Kind);
    h = patworks.plot.Plot(fig, ax, graphics, data, info, owns);
end

function [estimator, names] = embeddingModel(model)
    % The fitted UMAP/TSNE and short names of the preprocessing before it.
    names = strings(1, 0);
    estimator = model;
    if isa(model, 'patworks.Pipeline')
        estimator = model.Steps{end};
        for k = 1:numel(model.Steps) - 1
            names(end+1) = patworks.plot.internal.stepName(model.Steps{k}); %#ok<AGROW>
        end
    end
    if ~(isa(estimator, 'patworks.decomposition.UMAP') || isa(estimator, 'patworks.decomposition.TSNE'))
        error('patworks:plot:EmbeddingModel', ...
            'Supply a fitted UMAP or TSNE, a pipeline ending in one, or an n-by-2 coordinate matrix.');
    end
    if isempty(estimator.Embedding)
        error('patworks:plot:EmbeddingModel', 'Fit the %s model before plotting its map.', ...
            class(estimator));
    end
end

function [purity, k] = neighbourPurity(points, groups, neighbours)
    % Fraction of each sample's K nearest map neighbours (Euclidean, self
    % excluded) in the same group; samples without a group get NaN.
    n = size(points, 1);
    purity = NaN(n, 1);
    valid = find(~ismissing(groups));
    m = numel(valid);
    k = min(neighbours, m - 1);
    if k < 1
        return
    end
    P = points(valid, :);
    g = groups(valid);
    squared = sum(P.^2, 2);
    share = zeros(m, 1);
    for first = 1:512:m
        rows = (first:min(m, first + 511)).';
        D = squared(rows) + squared.' - 2 * (P(rows, :) * P.');
        D(sub2ind(size(D), (1:numel(rows)).', rows)) = Inf;     % not its own neighbour
        [~, index] = mink(D, k, 2);
        neighbourGroups = reshape(g(index), size(index));
        share(rows) = mean(neighbourGroups == g(rows), 2);
    end
    purity(valid) = share;
end
