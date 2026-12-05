function info = definition(metric)
    %DEFINITION - Describe a supported scalar metric and ranking direction
    %   INFO = DEFINITION(METRIC) returns Name, Task and Direction for a
    %   built-in metric. Names are case insensitive. RMSE, MSE, MAE, SEP and
    %   Syx are minimized; R2, accuracy and balancedAccuracy are maximized;
    %   slope has direction "none" (diagnostic target is 1).
    %
    %   See also evaluate, rmse, sep, syx, slope, balancedAccuracy
    arguments
        metric {mustBeTextScalar}
    end
    requested = lower(string(metric));
    names = ["mse","rmse","mae","r2","sep","syx","slope","accuracy","balancedaccuracy"];
    index = find(requested==names,1);
    if isempty(index)
        error('patworks:metrics:UnknownMetric', ...
            'Metric must be mse, rmse, mae, r2, sep, syx, slope, accuracy or balancedAccuracy.');
    end
    canonical = ["mse","rmse","mae","r2","sep","syx","slope","accuracy","balancedAccuracy"];
    tasks = ["regression","regression","regression","regression", ...
        "regression","regression","regression", ...
        "classification","classification"];
    directions = ["minimize","minimize","minimize","maximize", ...
        "minimize","minimize","none", ...
        "maximize","maximize"];
    info = struct('Name',canonical(index),'Task',tasks(index), ...
        'Direction',directions(index));
end
