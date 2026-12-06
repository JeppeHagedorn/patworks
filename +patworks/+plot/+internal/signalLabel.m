function label = signalLabel(d, supplied)
    %signalLabel - Y-axis label for spectra: what the data say they hold
    %   LABEL = signalLabel(D,SUPPLIED) returns, in this order:
    %     1. SUPPLIED (the YLabel option) when it is not missing;
    %     2. D.Info.SignalLabel;
    %     3. D.Info.Signal or D.Info.SignalType, e.g. "absorbance" ->
    %        "Absorbance", "reflectance" -> "Reflectance";
    %     4. "Intensity" when the axis is a Raman shift (AxisName contains
    %        "Raman");
    %     5. "Signal" otherwise.
    %   "Absorbance" is used only when the data say so: plots no longer call
    %   Raman, reflectance or preprocessed data absorbance.
    arguments
        d (1,1) patworks.SpectralData
        supplied (1,1) string = missing
    end
    label = supplied;
    if ~ismissing(label)
        return
    end
    info = d.Info;
    for field = ["SignalLabel", "Signal", "SignalType"]
        if isfield(info, field)
            value = info.(field);
            if (isstring(value) || ischar(value)) && isscalar(string(value)) && ...
                    strlength(string(value)) > 0
                label = string(value);
                if field ~= "SignalLabel"
                    label = upper(extractBefore(label, 2)) + extractAfter(label, 1);
                end
                return
            end
        end
    end
    if contains(d.AxisName, "Raman", IgnoreCase=true)
        label = "Intensity";
    else
        label = "Signal";
    end
end
