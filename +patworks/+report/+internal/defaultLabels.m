function d = defaultLabels(d)
    %defaultLabels - Plain labels for data that carry no names of their own
    %   D = defaultLabels(D) returns the SpectralData with responses that
    %   still have the default names ("y", or "y1".."yq") called
    %   "Response 1".."Response q", and a default axis (AxisName "Variable",
    %   no units, values 1..p) called "Variable index". Samples whose
    %   SampleID is missing or empty are called "row k" (k the 1-based row
    %   number). Nothing is invented: no units are added, and named
    %   responses, axes and samples are left alone. D may be [] (returned
    %   unchanged).
    if isempty(d)
        return
    end
    q = d.NumResponses;
    names = d.ResponseNames;
    units = d.ResponseUnits;
    changed = false;
    if q > 0
        defaults = "y";
        if q > 1
            defaults = "y" + string(1:q);
        end
        if isequal(reshape(names, 1, []), defaults)
            names = "Response " + string(1:q);
            changed = true;
        end
    end
    axisName = d.AxisName;
    if axisName == "Variable" && strlength(d.AxisUnits) == 0 && ...
            isequal(reshape(double(d.Axis), 1, []), 1:d.NumVariables)
        axisName = "Variable index";
        changed = true;
    end
    samples = d.Samples;
    n = d.NumSamples;
    identifiers = samples.SampleID;
    try
        shown = reshape(string(identifiers), [], 1);
    catch
        shown = strings(0, 1);   % identifiers that have no text form
    end
    if numel(shown) ~= n
        shown = strings(n, 1);
    end
    shown(ismissing(shown)) = "";
    if isnumeric(identifiers) && numel(identifiers) == n
        shown(isnan(double(reshape(identifiers, [], 1)))) = "";
    end
    blank = strlength(strip(shown)) == 0;
    if any(blank)
        shown(blank) = "row " + string(find(blank));
        samples.SampleID = shown;
        changed = true;
    end
    if ~changed
        return
    end
    if q == 0
        names = [];
        units = [];
    end
    d = patworks.SpectralData(d.X, Axis=d.Axis, AxisName=axisName, AxisUnits=d.AxisUnits, ...
        Y=d.Y, ResponseNames=names, ResponseUnits=units, Samples=samples, ...
        ClassColumn=d.ClassColumn, Name=d.Name, Info=d.Info, Provenance=d.Provenance);
end
