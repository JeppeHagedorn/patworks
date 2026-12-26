function name = stepName(step, options)
    %stepName - Short display name of a pipeline step, e.g. "SG15 d1", "SNV", "MC"
    %   A nested Pipeline is named by its own steps joined with " + ", so a
    %   search's best estimator reads "SG15 d1 + SNV + MC", not "Pipeline".
    %
    %   NAME = stepName(STEP,Detail=true) gives the longer name used in
    %   pipeline diagrams and summaries, with the settings that define the
    %   step: "SG 15 · d1 · poly 2", "Range 1100–1700 nm", "VIP > 1",
    %   "PLS · 5 LV". Axis=A (axis values entering the step) and Units=U
    %   let selectors name their range on the real axis. Steps without a
    %   dedicated name read "Class · Setting value" for up to two
    %   non-default settings (stepSettings). An empty step is "none".
    arguments
        step
        options.Detail (1,1) logical = false
        options.Axis double = []
        options.Units (1,1) string = ""
    end
    if options.Detail
        name = detailedName(step, reshape(options.Axis, 1, []), options.Units);
        return
    end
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

function name = detailedName(step, axisValues, units)
    if isempty(step) || ((isstring(step) || ischar(step)) && strcmpi(string(step), "none"))
        name = "none";
        return
    end
    if ~isobject(step)
        name = string(class(step));
        return
    end
    cls = string(class(step));
    pieces = split(cls, ".");
    short = pieces(end);
    sep = " · ";
    switch short
        case "Pipeline"
            inner = strings(1, numel(step.Steps));
            for k = 1:numel(step.Steps)
                inner(k) = detailedName(step.Steps{k}, [], units);
            end
            name = strjoin(inner, " + ");
            if strlength(name) == 0
                name = "Pipeline";
            end
        case "SavGol"
            name = "SG " + string(step.Window);
            if step.Derivative > 0
                name = name + sep + "d" + string(step.Derivative);
            end
            name = name + sep + "poly " + string(step.PolyOrder);
        case "MeanCenter"
            name = "MC";
        case "SNV"
            name = "SNV";
        case "StandardScaler"
            if step.WithMean && step.WithStd
                name = "Autoscale";
            elseif step.WithMean
                name = "MC";
            elseif step.WithStd
                name = "Scale to unit SD";
            else
                name = "No scaling";
            end
        case {"RangeSelector", "IndexSelector"}
            name = selectorName(step, short, axisValues, units);
        case {"VIPSelector", "SRSelector"}
            name = erase(short, "Selector") + " > " + patworks.plot.internal.formatValue(step.Threshold);
        case "FoldPLSSelector"
            name = upper(string(step.Method));
            if ~isempty(step.TopK)
                name = name + " top " + string(step.TopK);
            else
                name = name + " > " + patworks.plot.internal.formatValue(step.Threshold);
            end
        case "SVMDA"
            name = "SVMDA" + sep + string(step.Kernel);
        otherwise
            count = componentCount(step);
            if ~isempty(count)
                name = short + sep + count + " " + componentUnit(cls);
            else
                [~, texts, names] = patworks.plot.internal.stepSettings(step);
                name = short;
                for k = 1:min(2, numel(texts))
                    name = name + sep + names(k) + " " + texts(k);
                end
            end
    end
end

function name = selectorName(step, short, axisValues, units)
    % "Range 1100–1700 nm" for one contiguous block, else "Select N var · R regions".
    mask = [];
    if short == "RangeSelector" && ~step.IsFitted && isprop(step, 'Ranges') && ~isempty(step.Ranges)
        % "Ranges 1100–1300, 1500–1700 nm" before fit (axis values).
        parts = strings(1, size(step.Ranges, 1));
        for k = 1:size(step.Ranges, 1)
            parts(k) = axisText(min(step.Ranges(k, :))) + char(8211) + axisText(max(step.Ranges(k, :)));
        end
        name = "Ranges " + strjoin(parts, ", ") + unitText(units);
        if isscalar(parts)
            name = "Range " + parts + unitText(units);
        end
        return
    end
    if step.IsFitted
        mask = reshape(logical(step.SupportMask), 1, []);
    elseif short == "IndexSelector" && (isnumeric(step.Features) || islogical(step.Features))
        features = step.Features;
        if islogical(features)
            mask = reshape(features, 1, []);
        else
            total = max([features(:); numel(axisValues)]);
            mask = false(1, total);
            mask(features(features >= 1)) = true;
        end
    elseif short == "RangeSelector"
        positions = axisValues;
        if ~isempty(step.Axis)
            positions = step.Axis;
        end
        total = numel(positions);
        if total == 0
            name = rangeName(step, @string, ":", "");   % units unknown before fit
            return
        end
        % As resolvePositionAxis: a data axis 1:p is read as indices.
        if step.PositionUnits == "axis" || (step.PositionUnits == "auto" && ...
                (~isempty(step.Axis) || ~isequal(positions, 1:total)))
            name = rangeName(step, @axisText, char(8211), unitText(units));
            return
        end
        if any(fix([step.Start step.End]) ~= [step.Start step.End])
            name = rangeName(step, @string, ":", "");   % not indices: fit rejects them
            return
        end
        first = 1;
        if ~isempty(step.Start)
            first = max(step.Start, 1);
        end
        last = total + 1;                               % End = [] keeps the last variable
        if ~isempty(step.End)
            last = step.End;                            % the first variable not kept
            if last < 0
                last = total + last + 1;
            end
        end
        mask = false(1, total);
        mask(first:min(last - 1, total)) = true;
    end
    if isempty(mask)
        name = "Select all";
        return
    end
    if short == "RangeSelector" && ~isempty(step.Axis) && numel(axisValues) ~= numel(mask)
        axisValues = step.Axis;
    end
    kept = find(mask);
    if isempty(kept)
        name = "Select none";
        return
    end
    runs = nnz(diff([0, double(mask), 0]) == 1);
    onAxis = numel(axisValues) == numel(mask);
    if runs == 1
        if onAxis
            low = min(axisValues(kept)); high = max(axisValues(kept));
            name = "Range " + axisText(low) + char(8211) + axisText(high) + unitText(units);
        else
            name = "Range " + string(kept(1)) + char(8211) + string(kept(end));
        end
    else
        name = "Select " + string(numel(kept)) + " var " + char(183) + " " + string(runs) + " regions";
    end
end

function name = rangeName(step, toText, separator, suffix)
    % An unfitted RangeSelector, named from its settings: "Range 1100–1700 nm",
    % "Range 1100–end nm", "Range start:15", or "Range all" without settings.
    if isempty(step.Start) && isempty(step.End)
        name = "Range all";
        return
    end
    first = "start";
    last = "end";
    if ~isempty(step.Start)
        first = toText(step.Start);
    end
    if ~isempty(step.End)
        last = toText(step.End);
    end
    name = "Range " + first + separator + last + suffix;
end

function count = componentCount(step)
    % Fitted or requested number of components as text ("5", "2–3"), or [].
    count = [];
    k = [];
    candidates = ["NumComponentsFitted", "ComponentsFitted", "NumComponents"];
    for name = candidates
        if isprop(step, name)
            value = step.(name);
            if isnumeric(value) && ~isempty(value) && all(value(:) > 0)
                k = unique(double(value(:))).';
                break
            end
        end
    end
    if isempty(k)
        return
    end
    count = string(k(1));
    if numel(k) > 1
        count = string(min(k)) + char(8211) + string(max(k));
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

function label = axisText(value)
    if abs(value - round(value)) < 1e-9 * max(1, abs(value))
        label = string(sprintf('%d', round(value)));
    else
        label = string(sprintf('%.5g', value));
    end
end

function label = unitText(units)
    label = "";
    if strlength(units) > 0
        label = " " + units;
    end
end
