function [values, label, column] = bTimeAxis(d, column, required)
    %bTimeAxis - Numeric time (or sample order) for each row of D
    %   [V,LABEL,COLUMN] = bTimeAxis(D,COLUMN,REQUIRED) reads Samples.(COLUMN).
    %   A missing COLUMN means "Time" when that column exists; otherwise an
    %   error when REQUIRED, else the row order 1..n (COLUMN = ""). Datetime
    %   columns become hours since the first sample, durations hours.
    %   Numeric columns take units from D.Info.TimeUnits when present.
    columns = string(d.Samples.Properties.VariableNames);
    if ismissing(column)
        if any(columns == "Time")
            column = "Time";
        elseif required
            error('patworks:plot:TimeColumn', ...
                'Samples has no Time column; name one with TimeColumn=<column>.');
        else
            values = (1:d.NumSamples).';
            label = "Sample order";
            column = "";
            return
        end
    elseif ~any(columns == column)
        error('patworks:plot:TimeColumn', 'Samples has no column "%s" (%s).', ...
            column, strjoin(columns, ", "));
    end
    raw = d.Samples.(column);
    if isdatetime(raw)
        values = hours(raw - min(raw));
        label = column + " (h from start)";
    elseif isduration(raw)
        values = hours(raw);
        label = column + " (h)";
    elseif isnumeric(raw) || islogical(raw)
        values = double(raw);
        label = column;
        if isfield(d.Info, 'TimeUnits') && strlength(string(d.Info.TimeUnits)) > 0
            label = column + " (" + string(d.Info.TimeUnits) + ")";
        end
    else
        error('patworks:plot:TimeColumn', ...
            'Samples column "%s" must be numeric, datetime or duration.', column);
    end
    values = reshape(values, [], 1);
end
