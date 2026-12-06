function spec = subsetSpec(spec, rows)
    %subsetSpec - The colorSpec of a subset of the samples
    %   SPEC = subsetSpec(SPEC,ROWS) keeps Values and Missing of the rows
    %   ROWS (logical mask or indices), so that a ColorBy vector given for
    %   all samples of D stays aligned after rows are left out. Groups that
    %   no longer occur are kept: their colours do not shift.
    if spec.Kind == "none"
        return
    end
    spec.Values = spec.Values(rows);
    if isfield(spec, 'Missing')
        spec.Missing = spec.Missing(rows);
    end
end
