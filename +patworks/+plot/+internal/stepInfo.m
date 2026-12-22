function info = stepInfo(step, isLast, axisValues, units)
    %stepInfo - What a pipeline step is, how it was set and what it learned
    %   INFO = stepInfo(STEP,ISLAST,AXIS,UNITS) returns a struct for
    %   diagrams and summaries:
    %       Name     - stepName(STEP,Detail=true) on AXIS (axis entering the step)
    %       Class    - full class name
    %       Kind     - "model" (last step with predict or scores), "selector"
    %                  (has getSupport) or "transform"
    %       Settings - non-default constructor options, "Name value · ..."
    %       Extra    - the settings that the name does not already show
    %       Learned  - what fit estimated: "mean spectrum", "kept 312 of
    %                  650 (48 %)", "5 LV", "nothing (row-wise)", "not fitted"
    %       Components, Explained, Classes - model texts ("" when not a model)
    arguments
        step
        isLast (1,1) logical = true
        axisValues double = []
        units (1,1) string = ""
    end
    cls = string(class(step));
    pieces = split(cls, ".");
    short = pieces(end);
    [settingsText, values, names, optionList] = patworks.plot.internal.stepSettings(step);
    info = struct('Name', patworks.plot.internal.stepName(step, Detail=true, Axis=axisValues, Units=units), ...
        'Class', cls, 'Kind', "transform", 'Settings', settingsText, 'Extra', "", 'Learned', "", ...
        'Components', "", 'Explained', "", 'Classes', "");
    if isobject(step) && ismethod(step, 'getSupport')
        info.Kind = "selector";
    elseif isLast && isobject(step) && (ismethod(step, 'predict') || isprop(step, 'XScores'))
        info.Kind = "model";
    end

    count = componentCount(step);
    inName = namedSettings(short, ~isempty(count), names);
    extra = ~ismember(names, inName);
    if any(extra)
        info.Extra = strjoin(names(extra) + " " + values(extra), " · ");
    end

    fitted = isprop(step, 'IsFitted') && isequal(step.IsFitted, true);
    if info.Kind == "model"
        if ~isempty(count)
            info.Components = count + " " + componentUnit(cls);
        end
        [xPercent, yPercent] = patworks.plot.internal.aExplained(step);
        if ~isempty(xPercent)
            info.Explained = sprintf("X %.1f %%", sum(xPercent));
            if ~isempty(yPercent)
                info.Explained = info.Explained + sprintf(" · Y %.1f %%", sum(yPercent));
            end
        end
        if isprop(step, 'Classes') && ~isempty(step.Classes)
            labels = reshape(string(step.Classes), 1, []);
            label = numel(labels) + " classes: " + strjoin(labels, ", ");
            if strlength(label) > 34
                label = extractBefore(label, 33) + "…";
            end
            info.Classes = label;
        end
    end

    if ~fitted
        info.Learned = "not fitted";
    elseif info.Kind == "selector"
        kept = step.NumFeaturesOut;
        total = step.NumFeaturesIn;
        info.Learned = sprintf("kept %d of %d (%s %%)", kept, total, ...
            patworks.plot.internal.formatValue(100 * kept / max(total, 1)));
    elseif info.Kind == "model"
        parts = strings(1, 0);
        if strlength(info.Components) > 0
            parts(end+1) = info.Components;
        end
        if isprop(step, 'Classes') && ~isempty(step.Classes)
            parts(end+1) = numel(step.Classes) + " classes";
        end
        if isempty(parts)
            parts = learnedProperties(step, optionList);
        end
        info.Learned = joinText(parts);
    elseif isa(step, 'patworks.preprocessing.internal.ColumnAffine')
        info.Learned = "mean spectrum";
        if isprop(step, 'WithStd') && step.WithStd
            info.Learned = "mean and SD spectra";
            if ~step.WithMean
                info.Learned = "SD spectrum";
            end
        elseif isprop(step, 'WithMean') && ~step.WithMean
            info.Learned = "nothing";
        end
    elseif isa(step, 'patworks.preprocessing.PCAImputer')
        info.Learned = "PCA model, " + step.PCAModel.NumComponentsFitted + " PC";
    elseif isa(step, 'patworks.Pipeline')
        info.Learned = "";
    else
        info.Learned = joinText(learnedProperties(step, optionList));
    end
    if strlength(info.Learned) == 0 && fitted && ~isa(step, 'patworks.Pipeline')
        info.Learned = "nothing (row-wise)";
    end
end

function shown = namedSettings(short, hasCount, names)
    % Settings that stepName(...,Detail=true) already writes into the name.
    switch short
        case "SavGol"
            shown = ["Window", "PolyOrder", "Derivative"];
        case "StandardScaler"
            shown = ["WithMean", "WithStd"];
        case "RangeSelector"
            shown = ["Start", "End", "Ranges", "Axis"];
        case "IndexSelector"
            shown = ["Features", "Axis"];
        case {"VIPSelector", "SRSelector"}
            shown = "Threshold";
        case "FoldPLSSelector"
            shown = ["Method", "Threshold", "TopK"];
        case "SVMDA"
            shown = "Kernel";
        otherwise
            if hasCount
                shown = "NumComponents";
            else
                shown = names(1:min(2, numel(names)));
            end
    end
end

function parts = learnedProperties(step, optionList)
    % Fitted arrays that differ from an unfitted instance, in plain words.
    parts = strings(1, 0);
    friendly = struct('Mean', "mean spectrum", 'CenterValues', "mean spectrum", ...
        'ReferenceSpectrum', "reference spectrum", 'Reference', "reference spectrum", ...
        'Scale', "scale", 'Std', "SD spectrum", 'Components', "components", ...
        'XLoadings', "loadings", 'Coef', "coefficients", 'Weights', "weights", ...
        'FittedWeights', "weights", 'SupportMask', "variable mask");
    defaultStep = [];
    try
        defaultStep = feval(class(step));
    catch
    end
    info = metaclass(step);
    list = info.PropertyList;
    for k = 1:numel(list)
        p = list(k);
        if ~isequal(p.GetAccess, 'public') || p.Hidden || p.Constant || p.Dependent || ...
                ismember(string(p.Name), [optionList, "IsFitted", "NumFeaturesIn", "NumFeaturesOut"])
            continue
        end
        try
            value = step.(p.Name);
        catch
            continue
        end
        isArray = (isnumeric(value) || islogical(value)) && numel(value) > 1;
        if ~isArray
            continue
        end
        if ~isempty(defaultStep)
            try
                if isequaln(value, defaultStep.(p.Name))
                    continue
                end
            catch
            end
        end
        if isfield(friendly, p.Name)
            word = friendly.(p.Name);
        else
            word = string(p.Name);
        end
        if ~ismember(word, parts)
            parts(end+1) = word; %#ok<AGROW>
        end
        if numel(parts) == 2
            break
        end
    end
end

function count = componentCount(step)
    count = strings(0, 0);
    for name = ["NumComponentsFitted", "ComponentsFitted", "NumComponents"]
        if isprop(step, name)
            value = step.(name);
            if isnumeric(value) && ~isempty(value) && all(value(:) > 0)
                k = unique(double(value(:))).';
                count = string(k(1));
                if numel(k) > 1
                    count = string(min(k)) + char(8211) + string(max(k));
                end
                return
            end
        end
    end
end

function unit = componentUnit(cls)
    if contains(cls, ["PCA", "SIMCA", "PCR"])
        unit = "PC";
    elseif startsWith(cls, ["patworks.regression.", "patworks.classification."])
        unit = "LV";
    else
        unit = "comp";
    end
end

function joined = joinText(parts)
    % "a · b", or "" for no parts.
    joined = "";
    if ~isempty(parts)
        joined = strjoin(parts, " · ");
    end
end
