function info = definition(metric)
    %definition - Look up a metric's task and whether lower or higher is better
    %   INFO = patworks.metrics.definition(NAME) returns a struct with Name (the
    %   canonical spelling), Task ("regression" or "classification") and
    %   Direction ("minimize", "maximize" or "none") for a built-in metric. Use
    %   it to check a Scoring name or to sort scores the right way; evaluate
    %   computes the metric itself.
    %
    %   Inputs:
    %       NAME - "rmse", "mse", "mae", "r2", "rpd", "rpdsep", "sep", "syx", "slope", "accuracy",
    %              "balancedAccuracy" or "mcc" (any case; "balanced-accuracy",
    %              "matthewsCorrelation" too); other names are an error
    %
    %   Notes:
    %       RPDC, RPDCV and RPDP are set-specific labels for RPD. Supply the
    %       matching calibration, pooled CV or prediction rows to evaluate.
    %       RMSE, MSE, MAE, SEP and Syx are minimized; R2, RPD, RPDSEP, accuracy, balanced
    %       accuracy and MCC (Matthews correlation) are maximized; slope has Direction "none" (its target is 1),
    %       so searches cannot use it with Direction="auto".
    %
    %   Example:
    %       info = patworks.metrics.definition("RMSE");
    %       fprintf("%s: %s task, %s\n", info.Name, info.Task, info.Direction);
    %
    %   See also evaluate, rmse, rpd, sep, slope, matthewsCorrelation
    arguments
        metric {mustBeTextScalar}
    end
    requested = erase(lower(string(metric)), ["-", "_", " "]);
    names = ["mse","rmse","mae","r2","rpd","rpdsep","sep","syx","slope","accuracy","balancedaccuracy","mcc"];
    if any(requested == ["matthewscorrelation","matthewscorrcoef","matthews"])
        requested = "mcc";
    end
    if any(requested==["rpdc","rpdcv","rpdp"])
        requested = "rpd";
    end
    index = find(requested==names,1);
    if isempty(index)
        error('patworks:metrics:UnknownMetric', ...
            'Metric must be mse, rmse, mae, r2, rpd, rpdsep, sep, syx, slope, accuracy, balancedAccuracy or mcc.');
    end
    canonical = ["mse","rmse","mae","r2","rpd","rpdsep","sep","syx","slope","accuracy","balancedAccuracy","mcc"];
    tasks = ["regression","regression","regression","regression", ...
        "regression","regression","regression","regression","regression", ...
        "classification","classification","classification"];
    directions = ["minimize","minimize","minimize","maximize", ...
        "maximize","maximize","minimize","minimize","none", ...
        "maximize","maximize","maximize"];
    info = struct('Name',canonical(index),'Task',tasks(index), ...
        'Direction',directions(index));
end
