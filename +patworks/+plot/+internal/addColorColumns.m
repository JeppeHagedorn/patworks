function data = addColorColumns(data, spec)
    %addColorColumns - Add the ColorBy value and its missing flag to a plot's Data
    %   DATA = addColorColumns(DATA,SPEC) adds Color (the group, "(missing)"
    %   for samples without a value, or the continuous value, NaN when
    %   missing) and ColorMissing (true where the ColorBy value is missing;
    %   those samples are drawn in grey) when SPEC colours the samples.
    if spec.Kind == "none"
        return
    end
    data.Color = spec.Values;
    if isfield(spec, 'Missing')
        data.ColorMissing = spec.Missing;
    else
        data.ColorMissing = false(height(data), 1);
    end
end
