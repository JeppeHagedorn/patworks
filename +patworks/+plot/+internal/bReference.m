function [reference, text] = bReference(d, calibration)
    %bReference - Data that set statistical limits: supplied, calibration rows or D
    %   [REF,TEXT] = bReference(D,CAL) returns CAL when given; otherwise the
    %   rows of D whose Samples.Role is "calibration"; otherwise D itself.
    %   TEXT says which, for H.Info.LimitReference.
    if ~isempty(calibration)
        reference = patworks.plot.internal.asData(calibration);
        text = "Calibration option (n = " + reference.NumSamples + ")";
    elseif ismember('Role', d.Samples.Properties.VariableNames) && ...
            any(lower(string(d.Samples.Role)) == "calibration")
        reference = d.role("calibration");
        text = "calibration rows of the data (n = " + reference.NumSamples + ")";
    else
        reference = d;
        text = "all plotted samples (n = " + reference.NumSamples + ")";
    end
end
