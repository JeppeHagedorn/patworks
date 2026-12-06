function addSettings(report, model)
    %addSettings - Add the table of constructor options of every step of a model
    %   addSettings(R,MODEL) adds the table of modelSettings to the report
    %   R: one row per constructor option of each step, with the value it
    %   has in MODEL. A model whose steps take no name-value options gets
    %   one sentence instead of an empty table.
    stepOptions = patworks.report.internal.modelSettings(model);
    if height(stepOptions) == 0
        report.addText("The steps of this model take no name-value options, so there are no " + ...
            "settings to list.");
        return
    end
    report.addTable(stepOptions, Caption="Settings of every step: the options of its constructor " + ...
        "and their values in this model (set by the user or left at the default; nothing " + ...
        "that a fit produces is listed)", MaxRows=120);
end
