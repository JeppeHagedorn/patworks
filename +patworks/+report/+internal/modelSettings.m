function stepOptions = modelSettings(model)
    %modelSettings - The constructor options of every step of a model, as a table
    %   T = modelSettings(MODEL) lists, for each step of a Pipeline (or for
    %   the single estimator), nested Pipelines expanded as in
    %   summary(MODEL), the options its constructor takes and the
    %   value each has in MODEL: what the user set or left at its default.
    %   Columns: Step, Class, Setting, Value (text).
    %
    %   Nothing a fit produces is listed (coefficients, loadings, means,
    %   iteration counts, IsFitted, ...). The options are found by
    %   patworks.plot.internal.stepSettings, which reads the option names
    %   of the arguments blocks in the class file: the class metadata
    %   alone cannot tell an option from a fitted value, because both are
    %   read-only public properties. A step whose class file cannot be
    %   read, or whose constructor has no name-value options, has no rows.
    %
    %   Values are short text: numbers with up to four elements, text up to
    %   80 characters, true/false, the class of an object, "[n values]"
    %   for a longer array, and "not set" for an empty or NaN option
    %   (which means "none" or "automatic").
    steps = patworks.diagnostics.internal.modelSteps(model);
    stepNumber = zeros(0, 1);
    className = strings(0, 1);
    setting = strings(0, 1);
    shownValue = strings(0, 1);
    for k = 1:numel(steps)
        step = steps{k};
        [~, ~, ~, optionNames] = patworks.plot.internal.stepSettings(step);
        for p = 1:numel(optionNames)
            try
                current = step.(optionNames(p));
            catch
                continue
            end
            stepNumber(end+1, 1) = k; %#ok<AGROW>
            className(end+1, 1) = string(class(step)); %#ok<AGROW>
            setting(end+1, 1) = optionNames(p); %#ok<AGROW>
            shownValue(end+1, 1) = shortText(current); %#ok<AGROW>
        end
    end
    stepOptions = table(stepNumber, className, setting, shownValue, ...
        'VariableNames', {'Step', 'Class', 'Setting', 'Value'});
end

function shown = shortText(current)
    % One short text for the value of an option; never missing or empty.
    maxLength = 80;
    if isempty(current)
        shown = "not set";
    elseif islogical(current) && numel(current) <= 4
        words = ["false", "true"];
        shown = strjoin(words(double(reshape(current, 1, [])) + 1), " ");
    elseif isnumeric(current) && isreal(current) && numel(current) <= 4
        numbers = reshape(double(current), 1, []);
        parts = strings(1, numel(numbers));
        for e = 1:numel(numbers)
            parts(e) = string(sprintf('%.6g', numbers(e)));
        end
        parts(isnan(numbers)) = "not set";   % a NaN option means "none" or "automatic"
        parts(numbers == Inf) = "∞";
        parts(numbers == -Inf) = "−∞";
        shown = strjoin(parts, " ");
    elseif isnumeric(current) || islogical(current)
        shown = "[" + numel(current) + " values]";
    elseif ischar(current) && isrow(current)
        shown = string(current);
    elseif isstring(current) || iscategorical(current)
        texts = reshape(string(current), 1, []);
        texts(ismissing(texts)) = "not set";
        shown = strjoin(texts, ", ");
    elseif isa(current, 'function_handle')
        shown = string(func2str(current));
    elseif iscell(current)
        shown = "{" + numel(current) + " items}";
    elseif isobject(current) && isscalar(current)
        shown = string(class(current));
    else
        shown = "[" + numel(current) + " " + string(class(current)) + "]";
    end
    if strlength(shown) == 0
        shown = "not set";
    elseif strlength(shown) > maxLength
        shown = extractBefore(shown, maxLength) + "…";
    end
end
