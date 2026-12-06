function settings = modelSettings(model)
    %modelSettings - Short settings of every step of a fitted model, as a table
    %   T = modelSettings(MODEL) lists, for each step of a Pipeline (or for
    %   the single estimator), the public properties that hold a short
    %   value: numbers and logicals with at most four elements and text up
    %   to 80 characters (NumComponents, Window, Scale, ...). A NaN setting
    %   is written as "not set". Fitted arrays
    %   such as coefficients are left out. Columns: Step, Class, Setting,
    %   Value (text).
    steps = {model};
    if isa(model, 'patworks.Pipeline')
        steps = model.Steps;
    end
    stepNumber = zeros(0, 1);
    className = strings(0, 1);
    setting = strings(0, 1);
    value = strings(0, 1);
    for k = 1:numel(steps)
        step = steps{k};
        names = properties(step);
        for p = 1:numel(names)
            try
                current = step.(names{p});
            catch
                continue
            end
            if (isnumeric(current) || islogical(current)) && ~isempty(current) && numel(current) <= 4 ...
                    && isreal(current)
                numbers = reshape(double(current), 1, []);
                parts = strings(1, numel(numbers));
                for e = 1:numel(numbers)
                    parts(e) = string(sprintf('%.6g', numbers(e)));
                end
                parts(isnan(numbers)) = "not set";   % a NaN setting means "none" or "automatic"
                parts(numbers == Inf) = "∞";
                parts(numbers == -Inf) = "−∞";
                shown = strjoin(parts, " ");
            elseif (isstring(current) && isscalar(current)) || (ischar(current) && isrow(current))
                shown = string(current);
                if ismissing(shown) || strlength(shown) > 80
                    continue
                end
            else
                continue
            end
            stepNumber(end+1, 1) = k; %#ok<AGROW>
            className(end+1, 1) = string(class(step)); %#ok<AGROW>
            setting(end+1, 1) = string(names{p}); %#ok<AGROW>
            value(end+1, 1) = shown; %#ok<AGROW>
        end
    end
    settings = table(stepNumber, className, setting, value, ...
        'VariableNames', {'Step', 'Class', 'Setting', 'Value'});
end
