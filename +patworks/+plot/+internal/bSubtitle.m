function text = bSubtitle(supplied, model, d)
    %bSubtitle - Supplied subtitle, or "model  ·  data (role, n = ..)"
    text = supplied;
    if ismissing(text)
        modelText = patworks.plot.internal.describeModel(model);
        dataText = patworks.plot.internal.describeData(d);
        if strlength(modelText) > 0
            text = modelText + "  ·  " + dataText;
        else
            text = dataText;
        end
    end
end
