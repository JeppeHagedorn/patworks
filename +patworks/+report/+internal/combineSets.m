function d = combineSets(cal, test)
    %combineSets - One SpectralData of the calibration and (optional) test set
    %   D = combineSets(CAL,TEST) stacks the spectra and responses of CAL and
    %   TEST with Samples.Role "calibration" and "test" (TEST may be []), so
    %   that one plot can show both sets. SampleID becomes text; other
    %   Samples columns are kept when both sets have them and they stack
    %   (e.g. Class or Batch). Axis, names and units come from CAL.
    X = cal.X;
    Y = cal.Y;
    ids = string(cal.SampleID);
    roles = repmat("calibration", cal.NumSamples, 1);
    if ~isempty(test)
        X = [X; test.X];
        if test.NumResponses == cal.NumResponses
            Y = [Y; test.Y];
        else
            Y = [Y; NaN(test.NumSamples, cal.NumResponses)];
        end
        ids = [ids; string(test.SampleID)];
        roles = [roles; repmat("test", test.NumSamples, 1)];
    end
    samples = table(ids, roles, 'VariableNames', {'SampleID', 'Role'});
    columns = setdiff(cal.Samples.Properties.VariableNames, {'SampleID', 'Role'}, 'stable');
    for k = 1:numel(columns)
        name = columns{k};
        values = cal.Samples.(name);
        if ~isempty(test)
            if ~ismember(name, test.Samples.Properties.VariableNames)
                continue
            end
            try
                values = [values; test.Samples.(name)]; %#ok<AGROW>
            catch
                continue   % the two sets store this column differently
            end
        end
        if size(values, 1) == height(samples)
            samples.(name) = values;
        end
    end
    responseNames = cal.ResponseNames;
    responseUnits = cal.ResponseUnits;
    if isempty(Y)
        responseNames = [];
        responseUnits = [];
    end
    d = patworks.SpectralData(X, Axis=cal.Axis, AxisName=cal.AxisName, AxisUnits=cal.AxisUnits, ...
        Y=Y, ResponseNames=responseNames, ResponseUnits=responseUnits, Samples=samples, ...
        Name=cal.Name, Info=cal.Info, Provenance=cal.Provenance);
end
