function name = stepName(step)
    %stepName - Short display name of a pipeline step, e.g. "SG15 d1", "SNV", "MC"
    %   A nested Pipeline is named by its own steps joined with " + ", so a
    %   search's best estimator reads "SG15 d1 + SNV + MC", not "Pipeline".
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
            if isprop(step, 'WithStd') && ~step.WithStd
                name = "MC";   % centring only
            end
        case "RangeSelector"
            name = "Range";
        case "Pipeline"
            inner = strings(1, numel(step.Steps));
            for k = 1:numel(step.Steps)
                inner(k) = patworks.plot.internal.stepName(step.Steps{k});
            end
            name = strjoin(inner, " + ");
            if strlength(name) == 0
                name = "Pipeline";
            end
    end
end
