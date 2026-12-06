function checkDirection(requested, resolved, metric)
    %checkDirection - Error when an explicit Direction contradicts the auto metric
    %   checkDirection(REQUESTED,RESOLVED,METRIC) is called after Scoring="auto"
    %   has been resolved to METRIC, whose natural direction is RESOLVED. An
    %   explicit REQUESTED direction ("minimize"/"maximize") that differs
    %   raises patworks:modelSelection:DirectionConflict, because the default
    %   metric changed in 0.18 (R² -> pooled RMSE for regressors) and an old
    %   Direction would silently rank or test the opposite way.
    requested = string(requested);
    resolved = string(resolved);
    if requested == "auto" || requested == resolved
        return
    end
    error('patworks:modelSelection:DirectionConflict', ...
        ['Scoring="auto" chose "%s", which should be %sd, but Direction="%s" ' ...
         'was given. Remove Direction, or set Scoring explicitly (e.g. ' ...
         'Scoring="r2" with Direction="maximize").'], ...
        string(metric), resolved, requested);
end
