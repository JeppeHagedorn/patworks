function text = bSubtitle(supplied, model, d, numUsed)
    %bSubtitle - Supplied subtitle, or "model  ·  data (role, n = ..)"
    %   TEXT = bSubtitle(SUPPLIED,MODEL,D,NUMUSED) adds "NUMUSED with
    %   reference" when the plot uses fewer samples than D holds, so that
    %   the subtitle n and the card n never disagree silently.
    arguments
        supplied
        model
        d
        numUsed double = []
    end
    text = supplied;
    if ismissing(text)
        modelText = patworks.plot.internal.describeModel(model);
        dataText = patworks.plot.internal.describeData(d);
        if strlength(modelText) > 0
            text = modelText + "  ·  " + dataText;
        else
            text = dataText;
        end
        if isscalar(numUsed) && numUsed < d.NumSamples
            text = text + sprintf("  ·  %d with reference", numUsed);
        end
    end
end
