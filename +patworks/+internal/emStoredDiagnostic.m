function value = emStoredDiagnostic(reason, recorded, stored)
    %emStoredDiagnostic - A stored MissingX="em" diagnostic of PCA or PLS
    %   VALUE = emStoredDiagnostic(REASON, RECORDED, STORED) is 0 when
    %   nothing was imputed (TerminationReason "unfitted" or
    %   "complete-data"), NaN for a model that imputed but was saved by
    %   PATworks 1.1.0 or earlier (RECORDED false: the value was never
    %   stored), else STORED.
    %
    %   See also patworks.regression.PLS, patworks.decomposition.PCA
    if any(string(reason) == ["unfitted", "complete-data"])
        value = 0;
    elseif ~recorded
        value = NaN;
    else
        value = stored;
    end
end
