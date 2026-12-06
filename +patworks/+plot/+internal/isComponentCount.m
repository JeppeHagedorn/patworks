function tf = isComponentCount(names)
    %isComponentCount - True for parameter names that hold a number of LVs
    %   TF = isComponentCount(NAMES) is true for each name that a search
    %   result uses for the number of latent variables. The path and
    %   interval searches always call it NumComponents; gridSearch and
    %   randomSearch take the user's parameter names, so the common
    %   spellings of a component parameter are recognised there.
    arguments
        names string
    end
    tf = ismember(names, ["NumComponents", "Components", "NumLV", "NumLVs", "LV", "LVs", ...
        "NumLatentVariables"]);
end
