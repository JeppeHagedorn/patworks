function text = describeData(d)
    %describeData - Subtitle text such as "tablets (calibration, n = 195)"
    pieces = strings(0,1);
    if ismember('Role', d.Samples.Properties.VariableNames)
        roles = unique(string(d.Samples.Role), 'stable');
        if isscalar(roles)
            pieces(end+1) = roles;
        end
    end
    pieces(end+1) = "n = " + string(d.NumSamples);
    text = strjoin(pieces, ", ");
    if strlength(d.Name) > 0
        text = d.Name + " (" + text + ")";
    end
end
