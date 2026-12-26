function [fcn, info] = linearConstraint(schema, text)
    %linearConstraint - Turn a written limit on combined factors into a constraint
    %   FCN = patworks.doe.linearConstraint(SCHEMA, TEXT) reads a condition
    %   such as "Temperature + 10*pH <= 140" and returns the function that
    %   the ConstraintFcn option of patworks.doe.design and
    %   patworks.doe.optimizeCandidates needs. Use it when some combinations
    %   of settings are impossible or unsafe although every factor is within
    %   its own bounds. The text is easier to read, save and compare than a
    %   function handle.
    %
    %   [FCN, INFO] = patworks.doe.linearConstraint(...) also returns the
    %   coefficients and limits that were read.
    %
    %   Inputs:
    %       SCHEMA - patworks.doe.FactorSchema
    %       TEXT   - one condition, or several as a string array or cell array
    %                of text; a run must meet all of them. A condition has one
    %                "<=" or ">=", with a sum of numbers and factors on each
    %                side: "2.5*pH", "2.5 pH" and "-pH" are factor terms.
    %                Numbers have a decimal point.
    %
    %   Result:
    %       FCN  - @(runs) one logical value per row of a table of physical
    %              settings; true where every condition is met
    %       INFO - struct: Coefficients (one row per condition, one column
    %              per factor of SCHEMA) and Limit (one row per condition) of
    %              Coefficients*settings <= Limit, and Text (the conditions,
    %              one per row). A condition with ">=" is stored with its
    %              signs turned round.
    %
    %   Notes:
    %       Settings are compared in physical units. A setting exactly on a
    %       limit is kept: the limits allow for rounding, 1e-9 of the size of
    %       the terms.
    %       Mixture fractions can be used like other numeric factors, text
    %       categories cannot. Products and powers of factors are not linear;
    %       write a function for those: ConstraintFcn=@(runs) runs.A.*runs.B<=5.
    %       A condition that cannot be read raises patworks:doe:ConstraintText.
    %       The text is never evaluated as MATLAB code.
    %
    %   Example:
    %       factors = patworks.doe.FactorSchema(["Temperature","pH"], Bounds=[40 80; 5 8]);
    %       [allowed, info] = patworks.doe.linearConstraint(factors, "Temperature + 10*pH <= 140");
    %       info.Coefficients, info.Limit
    %       plan = patworks.doe.design(factors, ConstraintFcn=allowed);
    %       plan.PhysicalRuns     % the corner with 80 degrees at pH 8 is left out
    %
    %   See also design, FactorSchema, optimizeCandidates
    arguments
        schema (1,1) patworks.doe.FactorSchema
        text
    end
    if ~(isstring(text) || iscellstr(text) || ischar(text) && (isrow(text) || isempty(text)))
        error('patworks:doe:ConstraintText', ...
            'Give each condition as text, such as "Temperature + 10*pH <= 140".');
    end
    conditions = reshape(strip(string(text)), [], 1);
    if isempty(conditions) || any(ismissing(conditions) | conditions == "")
        error('patworks:doe:ConstraintText', ...
            'A condition is empty. Write one such as "Temperature + 10*pH <= 140".');
    end
    count = numel(conditions);
    coefficients = zeros(count, numel(schema.Names));
    limit = zeros(count, 1);
    for k = 1:count
        [coefficients(k, :), limit(k)] = readCondition(char(conditions(k)), schema);
    end

    used = any(coefficients ~= 0, 1);
    names = cellstr(schema.Names(used));
    weights = coefficients(:, used).';
    largest = max(abs(schema.Bounds(used, :)), [], 2);
    tolerance = 1e-9*(abs(limit) + abs(coefficients(:, used))*largest);
    % One row, one limit per condition. As a column, the limits of two
    % conditions would be compared with the wrong runs whenever the table has
    % one or two rows, and no error would tell.
    upper = (limit + tolerance).';
    fcn = @(runs) all(double(runs{:, names})*weights <= upper, 2);
    info = struct('Coefficients', coefficients, 'Limit', limit, 'Text', conditions);
end

function [coefficients, limit] = readCondition(condition, schema)
    % One condition as coefficients*settings <= limit.
    signs = regexp(condition, '[<>=]+', 'match');
    if ~isscalar(signs) || ~ismember(signs{1}, {'<=', '>='})
        error('patworks:doe:ConstraintText', ...
            ['"%s" needs exactly one "<=" or ">=". Give several conditions as ' ...
            'separate texts.'], condition);
    end
    position = strfind(condition, signs{1});
    [left, leftNumber] = readSum(condition(1:position-1), condition, schema);
    [right, rightNumber] = readSum(condition(position+2:end), condition, schema);
    coefficients = left - right;
    limit = rightNumber - leftNumber;
    if strcmp(signs{1}, '>=')
        coefficients = right - left;
        limit = leftNumber - rightNumber;
    end
    if ~any(coefficients)
        error('patworks:doe:ConstraintText','"%s" limits no factor.', condition);
    end
    if ~all(isfinite([coefficients, limit]))
        error('patworks:doe:ConstraintText','"%s" has a number that is too large.', condition);
    end
end

function [coefficients, number] = readSum(side, condition, schema)
    % A sum of numbers and number*factor terms. Every group of the pattern
    % takes part in each match (it may be empty), so the tokens keep their
    % places: sign, number, "*", factor.
    pattern = ['^([+-]?)\s*((?:(?:\d+\.?\d*|\.\d+)(?:[eE][+-]?\d+)?)?)\s*(\*?)\s*' ...
        '((?:[A-Za-z][A-Za-z0-9_]*)?)\s*'];
    coefficients = zeros(1, numel(schema.Names));
    number = 0;
    rest = strtrim(side);
    if isempty(rest)
        error('patworks:doe:ConstraintText','"%s" has nothing on one side.', condition);
    end
    first = true;
    while ~isempty(rest)
        [token, last] = regexp(rest, pattern, 'tokens', 'end', 'once');
        if isempty(last)
            unreadable(rest, condition);
        end
        [mark, value, star, name] = token{:};
        if isempty(value) && isempty(name) || ~first && isempty(mark) || ...
                ~isempty(star) && (isempty(value) || isempty(name))
            unreadable(rest, condition);
        end
        checkExponent(value, star, name, condition, schema.Names);
        amount = 1;
        if ~isempty(value)
            amount = str2double(value);
        end
        if strcmp(mark, '-')
            amount = -amount;
        end
        if isempty(name)
            number = number + amount;
        else
            factor = schema.Names == name;
            if ~any(factor)
                error('patworks:doe:ConstraintText', ...
                    '"%s" names "%s", which is not a factor. The factors are %s.', ...
                    condition, name, strjoin(schema.Names, ", "));
            end
            if schema.Types(factor) == "categorical"
                error('patworks:doe:ConstraintText', ...
                    '"%s" uses the category %s; only numeric factors have limits.', condition, name);
            end
            coefficients(factor) = coefficients(factor) + amount;
        end
        rest = rest(last+1:end);
        first = false;
    end
end

function checkExponent(value, star, name, condition, names)
    % "2e3" is 2000, but with a factor e3 it could be meant as 2*e3, and
    % with a factor e "2e+3" as 2*e + 3.
    if ~any(value == 'e' | value == 'E')
        return
    end
    written = {value};
    if isempty(star)
        written = {value, [value name]};
    end
    tails = regexp(written, '[eE][A-Za-z0-9_]*', 'match', 'once');
    factor = names(ismember(names, tails));
    if ~isempty(factor)
        error('patworks:doe:ConstraintText', ...
            ['"%s" can be read in two ways, as a power of ten or as the factor %s. ' ...
            'Write "*" between a number and a factor, and numbers without "e".'], ...
            condition, factor(1));
    end
end

function unreadable(rest, condition)
    error('patworks:doe:ConstraintText', ...
        ['Cannot read "%s" in "%s". Write a sum of terms such as 10*pH, with ' ...
        'numbers such as 2.5.'], rest, condition);
end
