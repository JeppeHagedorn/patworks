function requireEMConvergence(cv)
    %requireEMConvergence - Fail a candidate whose MissingX="em" fit did not converge
    %   requireEMConvergence(CV) raises patworks:modelSelection:EMNotConverged
    %   when a fold of the cross-validation result CV (crossValidate) has a
    %   PCA, PLS or PLSDA stage with MissingX="em", or a PCAImputer, whose
    %   imputation stopped at MaxIterations. The message names every such fold and stage with
    %   its last relative update and its largest imputed and observed
    %   magnitudes. The searches call it inside their candidate error
    %   handling, so the candidate is marked failed (ErrorAction="record")
    %   or the search stops (ErrorAction="error"); AllowNonconvergedEM=true
    %   skips the call.
    %
    %   See also patworks.modelSelection.gridSearch,
    %   patworks.internal.emConvergenceReport
    if ~isfield(cv, 'EMConvergence') || isempty(cv.EMConvergence)
        return
    end
    report = cv.EMConvergence;
    failed = report(~[report.Converged]);
    if isempty(failed)
        return
    end
    folds = unique([failed.Fold]);
    details = strings(numel(failed), 1);
    for index = 1:numel(failed)
        stage = failed(index);
        where = stage.Model;
        if strlength(stage.Location) > 0
            where = where + " (" + stage.Location + ")";
        end
        details(index) = sprintf(['fold %d, %s: %d iterations, last relative update ' ...
            '%.3g (Tolerance %.3g), largest imputed |value| %.4g vs largest observed %.4g'], ...
            stage.Fold, where, round(stage.NumIterations), ...
            stage.LastRelativeChange, stage.Tolerance, stage.MaxAbsImputed, ...
            stage.MaxAbsObserved);
    end
    error('patworks:modelSelection:EMNotConverged', ...
        ['The MissingX="em" imputation did not converge in fold%s %s of %d, so the ' ...
         'candidate''s score is not trusted and it is excluded from the ranking (%s). ' ...
         'Pass AllowNonconvergedEM=true to rank it anyway.'], ...
        plural(numel(folds)), strjoin(string(folds), ", "), numel(cv.EMConverged), ...
        strjoin(details, "; "));
end

function suffix = plural(count)
    suffix = '';
    if count > 1
        suffix = 's';
    end
end
