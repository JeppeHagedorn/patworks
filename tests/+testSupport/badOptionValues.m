function cases = badOptionValues(declaredType)
    %badOptionValues - Invalid values for an option of a declared signature type
    %   CASES = testSupport.badOptionValues(TYPE) returns a struct array with
    %   fields Kind (short label) and Value (the invalid value) derived from
    %   the "type" of a functionSignatures.json input. TYPE is the decoded
    %   JSON: a cell of attributes ("numeric", "scalar", "integer",
    %   "positive", ">=k", "choices={...}", ...) or a cell of such cells,
    %   one per accepted alternative. An option without a declared type
    %   gives no cases.
    %
    %   Kinds: wrongClass (a struct, or 42 for struct/function-handle
    %   options), cell ({1} for numeric options), empty ([] when every
    %   alternative is scalar), matrix (2-by-2 when every alternative is a
    %   scalar or vector), array3d ("2d"), wrongColumns ("ncols=2"), NaN and
    %   Inf (constrained numerics), belowRange (-1 for "positive", k-1 for
    %   ">=k"), nonInteger and nonMember ("notAChoice" for "choices=").
    %
    %   See also OptionContractTest, testSupport.optionContractCases
    alternatives = normalizeType(declaredType);
    cases = struct('Kind', {}, 'Value', {});
    if isempty(alternatives)
        return
    end
    attributes = string([alternatives{:}]);
    if any(contains(attributes, ".") & ~startsWith(attributes, "choices="))
        return  % a class name: only used for required object inputs
    end
    hasChoices = any(startsWith(attributes, "choices="));
    isNumeric = any(attributes == "numeric");
    isLogical = any(attributes == "logical");
    isText = any(attributes == "string" | attributes == "char");
    isStruct = any(attributes == "struct");
    isFunction = any(attributes == "function_handle");
    if ~(isNumeric || isLogical || isText || isStruct || isFunction || ...
            any(attributes == "cell" | attributes == "table") || hasChoices)
        return
    end
    allScalar = all(cellfun(@(a) any(string(a) == "scalar"), alternatives));
    allScalarOrVector = all(cellfun(@(a) any(string(a) == "scalar" | string(a) == "vector"), alternatives));

    if isStruct || isFunction
        if ~(isNumeric || isText || isLogical)
            cases = add(cases, "wrongClass", 42);
        end
    else
        cases = add(cases, "wrongClass", struct('Bad', 1));
    end
    if isNumeric && ~isText && ~hasChoices
        cases = add(cases, "cell", {1});
    end
    if allScalar
        cases = add(cases, "empty", []);
    end
    if allScalarOrVector
        if isLogical && ~isNumeric && ~isText
            cases = add(cases, "matrix", [true false; false true]);
        elseif isText && ~isNumeric
            cases = add(cases, "matrix", ["a" "b"; "c" "d"]);
        elseif isNumeric
            cases = add(cases, "matrix", [1 2; 3 4]);
        end
    end
    if isNumeric && any(attributes == "2d")
        cases = add(cases, "array3d", ones(2, 2, 2));
    end
    if any(startsWith(attributes, "ncols="))
        cases = add(cases, "wrongColumns", ones(2, 3));
    end
    if isNumeric && ~hasChoices
        isInteger = any(attributes == "integer");
        isPositive = any(attributes == "positive");
        bounds = attributes(startsWith(attributes, ">="));
        if isInteger || isPositive || ~isempty(bounds)
            cases = add(cases, "NaN", NaN);
        end
        if isInteger
            cases = add(cases, "Inf", Inf);
        end
        if isPositive
            cases = add(cases, "belowRange", -1);
        elseif ~isempty(bounds)
            bound = str2double(extractAfter(bounds(1), ">="));
            if bound > 0
                cases = add(cases, "belowRange", bound - 1);
            else
                cases = add(cases, "belowRange", -1);
            end
        end
        if isInteger
            base = 1;
            if ~isempty(bounds)
                base = str2double(extractAfter(bounds(1), ">="));
                if base < 1 && isPositive
                    base = 1;
                end
            end
            cases = add(cases, "nonInteger", base + 0.5);
        end
    end
    if hasChoices
        cases = add(cases, "nonMember", "notAChoice");
    end
end

function alternatives = normalizeType(declaredType)
    % One cell of attribute names per accepted alternative.
    if isempty(declaredType)
        alternatives = {};
    elseif ischar(declaredType) || isstring(declaredType)
        alternatives = {cellstr(declaredType)};
    elseif iscell(declaredType) && any(cellfun(@iscell, declaredType))
        alternatives = cell(1, numel(declaredType));
        for k = 1:numel(declaredType)
            alternatives{k} = reshape(cellstr(declaredType{k}), 1, []);
        end
    else
        alternatives = {reshape(cellstr(declaredType), 1, [])};
    end
end

function cases = add(cases, kind, value)
    cases(end + 1) = struct('Kind', kind, 'Value', {value});
end
