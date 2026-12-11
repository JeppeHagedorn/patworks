function c = coomansData(model, d, classes, truth, logScale)
    %coomansData - Distances of every sample to two classes, as the Coomans plot draws them
    %   C = coomansData(MODEL, D, CLASSES, TRUTH, LOGSCALE) computes what
    %   patworks.plot.classScores draws, without drawing: the distances of
    %   every sample of the SpectralData D to the two classes CLASSES of
    %   MODEL (a fitted SIMCA or PLSDA, or a pipeline ending in one; [] =
    %   the first two classes), the axis limits and scale, and the drawn
    %   coordinates. TRUTH is given to cClassifierInput ([] = D's class
    %   labels); LOGSCALE is "auto", "none" or "all". The app windows draw
    %   the same numbers in their own scatter view.
    %
    %   C has the fields Kind ("SIMCA" or "PLSDA"), Estimator, ModelText,
    %   Truth (n-by-1 string; "" when unknown), HasTruth, Classes (the two
    %   names), Distances (n-by-2), Inside (n-by-2 membership, SIMCA;
    %   [] otherwise), AxisText (1-by-2), AxisLimits (one range for both
    %   axes), Scale ("linear" or "log"), Plotted (Distances with an
    %   infinite distance moved to the upper edge) and OffScale (n-by-2).
    %
    %   See also patworks.plot.classScores
    arguments
        model
        d (1,1) patworks.SpectralData
        classes (1,:) string = strings(1, 0)
        truth = []
        logScale (1,1) string {mustBeMember(logScale, ["auto","none","all"])} = "auto"
    end
    [estimator, Xp, modelText, truth] = patworks.plot.internal.cClassifierInput(model, d, truth);
    known = reshape(string(estimator.Classes), 1, []);
    if isempty(classes)
        if numel(known) < 2
            error('patworks:plot:Classes', 'The model has fewer than two classes.');
        end
        pair = [1 2];
    else
        if numel(classes) ~= 2
            error('patworks:plot:Classes', 'Name exactly two classes.');
        end
        [found, pair] = ismember(classes, known);
        if ~all(found)
            error('patworks:plot:Classes', 'Classes must be among the model classes (%s).', ...
                strjoin(known, ", "));
        end
    end
    names = known(pair);

    hasTruth = ~isempty(truth);
    if ~hasTruth
        truth = strings(d.NumSamples, 1);
    end

    inside = [];
    if isa(estimator, 'patworks.classification.SIMCA')
        kind = "SIMCA";
        diagnostics = estimator.diagnostics(Xp);
        distances = zeros(d.NumSamples, 2);
        for k = 1:2
            rq = diagnostics.ReducedQ(:, pair(k));
            rt = diagnostics.ReducedT2(:, pair(k));
            switch string(estimator.Rule)
                case "q"
                    distances(:, k) = rq;
                case "t2"
                    distances(:, k) = rt;
                case "combined"
                    distances(:, k) = hypot(rq, rt) / sqrt(2);
                otherwise
                    distances(:, k) = max(rq, rt);
            end
        end
        inside = diagnostics.Membership(:, pair);
        axisText = "Reduced distance to " + names;
    elseif isa(estimator, 'patworks.classification.PLSDA')
        kind = "PLSDA";
        T = estimator.transform(Xp);
        centroids = estimator.Centroids(pair, :);
        distances = [sqrt(sum((T - centroids(1, :)).^2, 2)), sqrt(sum((T - centroids(2, :)).^2, 2))];
        axisText = "Score distance to " + names + " centroid";
    else
        error('patworks:plot:ClassScoresModel', ...
            'classScores supports SIMCA and PLSDA models (or pipelines ending in one).');
    end

    % Limits from the finite distances and the class limits at 1; a row whose
    % distance is infinite (overflow) is drawn on the upper edge, never left out.
    finite = isfinite(distances);
    top = 1.05 * max([distances(finite); 0]);
    if kind == "SIMCA"
        top = max(top, 1.25);
    end
    top = max(top, eps);
    offScale = isinf(distances);
    useLog = logScale == "all" || (logScale == "auto" && top > 20);
    if useLog
        positive = distances(distances > 0 & finite);
        low = 0.5;
        if ~isempty(positive)
            low = min(0.5, min(positive) / 1.5);
        end
        limits = [low, 1.5 * top];
        edge = 1.25 * top;
        scale = "log";
    else
        limits = [0, top];
        edge = top;
        if any(offScale(:))
            limits = [0, 1.1 * top];
            edge = 1.05 * top;
        end
        scale = "linear";
    end
    plotted = distances;
    plotted(offScale) = edge;
    c = struct('Kind', kind, 'Estimator', estimator, 'ModelText', modelText, 'Truth', truth, ...
        'HasTruth', hasTruth, 'Classes', names, 'Distances', distances, 'Inside', inside, ...
        'AxisText', axisText, 'AxisLimits', limits, 'Scale', scale, 'Plotted', plotted, ...
        'OffScale', offScale);
end
