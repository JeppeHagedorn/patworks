function name = stepName(step)
    %stepName - Short display name of a pipeline step, e.g. "SG15 d1", "SNV", "MC"
    pieces = split(string(class(step)), ".");
    name = pieces(end);
    switch name
        case "SavGol"
            name = "SG" + string(step.Window);
            if isprop(step, 'Derivative') && step.Derivative > 0
                name = name + " d" + string(step.Derivative);
            end
        case "MeanCenter"
            name = "MC";
        case "StandardScaler"
            name = "Autoscale";
        case "RangeSelector"
            name = "Range";
        case "Pipeline"
            name = "Pipeline";
    end
end
