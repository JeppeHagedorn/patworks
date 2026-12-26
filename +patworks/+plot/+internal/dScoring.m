function s = dScoring(search, units)
    %dScoring - Scores, direction and axis label of a model-selection search
    %   S = dScoring(SEARCH,UNITS) reads a gridSearch, randomSearch,
    %   plsPathSearch or plsdaPathSearch result and returns a struct:
    %       Scores    - one score per Results row (SelectionScore when
    %                   present, else MeanScore); failed rows are NaN
    %       Metric    - scoring name ("rmse", "accuracy", ...)
    %       Name      - display name ("RMSECV", "CV balanced accuracy",
    %                   "RPDCV (SD/RMSE)")
    %       Label     - axis/colorbar label with UNITS where they apply
    %       UnitText  - what follows a value of the score in a text: " mg",
    %                   " (mg)²" for the MSE, "" for metrics without units
    %       Direction - "minimize" or "maximize"
    %       Better    - "lower is better" or "higher is better"
    %       NumFolds  - folds behind the chosen score (NaN when unknown)
    arguments
        search (1,1) struct
        units (1,1) string = ""
    end
    if ~all(isfield(search, {'Results', 'BestIndex', 'Scoring'})) || ~istable(search.Results) || ...
            ~all(ismember({'MeanScore', 'Status', 'Parameters'}, search.Results.Properties.VariableNames))
        error('patworks:plot:Search', ['Supply a completed gridSearch, randomSearch, ' ...
            'plsPathSearch or plsdaPathSearch result.']);
    end
    t = search.Results;
    scores = double(t.MeanScore);
    if ismember('SelectionScore', t.Properties.VariableNames)
        scores = double(t.SelectionScore);
    end
    scores(string(t.Status) ~= "passed") = NaN;

    metric = search.Scoring;
    if isa(metric, 'function_handle')
        metric = func2str(metric);
    end
    metric = string(metric);
    direction = "";
    if isfield(search, 'Direction')
        direction = string(search.Direction);
    end
    if ~any(direction == ["minimize", "maximize"])
        try
            definition = patworks.metrics.definition(metric);
            direction = string(definition.Direction);
        catch
            direction = "minimize";
        end
        if ~any(direction == ["minimize", "maximize"])
            direction = "minimize";
        end
    end

    known = ["rmse", "mse", "mae", "r2", "sep", "syx", "accuracy", "balancedaccuracy", "mcc"];
    pretty = ["RMSE", "MSE", "MAE", "R²", "SEP", "Syx", "accuracy", "balanced accuracy", "MCC"];
    hit = find(erase(lower(metric), "-") == known, 1);
    key = erase(lower(metric), "-");
    if any(key == ["rpd", "rpdc", "rpdcv", "rpdp"])
        % RPD is unitless; the label names its denominator.
        name = "RPDCV (SD/RMSE)";
    elseif key == "rpdsep"
        name = "RPDCV (SD/SEP)";
    elseif isempty(hit)
        name = "CV " + metric;
    elseif lower(metric) == "rmse"
        name = "RMSECV";
    else
        name = "CV " + pretty(hit);
    end
    label = name;
    unitText = "";
    if strlength(units) > 0 && ~isempty(hit)
        if any(lower(metric) == ["rmse", "mae", "sep", "syx"])
            label = name + " (" + units + ")";
            unitText = " " + units;
        elseif lower(metric) == "mse"
            label = name + " ((" + units + ")²)";
            unitText = " (" + units + ")²";
        end
    end
    better = "lower is better";
    if direction == "maximize"
        better = "higher is better";
    end
    folds = NaN;
    if isfield(search, 'BestCV') && isstruct(search.BestCV) && isfield(search.BestCV, 'FoldScores')
        folds = numel(search.BestCV.FoldScores);
    end
    s = struct('Scores', scores, 'Metric', metric, 'Name', name, 'Label', label, ...
        'UnitText', unitText, 'Direction', direction, 'Better', better, 'NumFolds', folds);
end
