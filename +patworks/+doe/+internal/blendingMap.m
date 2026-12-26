function [map, names, isPart, reason] = blendingMap(schema, info)
    %blendingMap - Scheffe coefficients as combinations of the fitted ones
    %   [MAP, NAMES, ISPART, REASON] = blendingMap(SCHEMA, INFO) returns the
    %   matrix that turns the coefficients of a mixture model into the form of
    %   Scheffe (1958), which has one coefficient per part and one per pair of
    %   parts instead of an intercept and squares. INFO is the second output
    %   of patworks.doe.modelMatrix, which leaves the last part out. Both forms
    %   describe the same model, because 1 = sum(x) and
    %   x_i^2 = x_i - sum over j~=i of x_i*x_j.
    %
    %   MAP has one column per model term and one row per coefficient in
    %   NAMES (string column). A monomial of the other factors that multiplies
    %   the mixture is mapped in the same way: with a factor T the rows are
    %   T:a, T:b, ... and terms without the mixture stay as they are. ISPART
    %   marks the rows of a single part alone: these are predictions for the
    %   pure part, with the other factors at coded 0 and categories at their
    %   first label, so that a test against zero has no meaning.
    %
    %   The form exists for one mixture group and, for each such monomial,
    %   complete blending terms of the first or of the first and second
    %   degree. MAP otherwise has no rows and REASON says why. REASON is ""
    %   when there is nothing to blend: no mixture, or a mixture of one part.
    %
    %   References:
    %       Scheffe, H. (1958). Experiments with mixtures. J. R. Stat. Soc. B
    %         20, 344-360.
    %
    %   See also termGroups, patworks.doe.modelMatrix
    numTerms = size(info.Terms, 1);
    map = zeros(0, numTerms);
    names = strings(0, 1);
    isPart = false(0, 1);
    reason = "";
    source = info.BasisFactorIndices;
    blended = unique(schema.MixtureGroups(source(schema.Types(source) == "mixture")));
    if isempty(blended)
        return
    elseif numel(blended) > 1
        reason = "Blending is empty: it is defined for one mixture group.";
        return
    end

    parts = find(schema.MixtureGroups == blended);     % the last one is left out
    numFree = numel(parts) - 1;
    [~, columns] = ismember(parts(1:numFree), source);
    others = setdiff(1:numel(source), columns);
    blend = info.Terms(:, columns);
    degree = sum(blend, 2);
    % A column of zeros keeps the key usable when there are no other factors.
    key = [zeros(numTerms, 1), info.Terms(:, others)];
    [~, first, member] = unique(key, 'rows', 'stable');

    rows = cell(numel(first), 1);
    labels = rows;
    single = rows;
    for m = 1:numel(first)
        at = reshape(find(member == m), 1, []);
        highest = max(degree(at));
        if highest == 0                                % does not meet the mixture
            rows{m} = double((1:numTerms) == at);
            labels{m} = info.TermNames(at);
            single{m} = false;
            continue
        end
        complete = 1 + numFree + (highest == 2)*numFree*(numFree + 1)/2;
        if highest > 2 || numel(at) ~= complete
            reason = "Blending is empty: it needs all blending terms of the first degree " + ...
                "and all or none of the second (Model=""linear"" or ""quadratic""). With other " + ...
                "terms, such as products of parts without the squares, the fit itself can " + ...
                "depend on which part is left out.";
            return
        end
        constant = 0;                                  % term number of the monomial
        linear = zeros(1, numFree);                    % of its product with x_i
        second = zeros(numFree);                       % and of x_i*x_j, i <= j
        for term = at
            in = find(blend(term, :));
            switch degree(term)
                case 0, constant = term;
                case 1, linear(in) = term;
                case 2, second(in(1), in(end)) = term;
            end
        end
        used = others(info.Terms(first(m), others) > 0);
        pieces = info.BasisNames(used);
        exponent = info.Terms(first(m), used);
        pieces(exponent > 1) = pieces(exponent > 1) + "^" + exponent(exponent > 1);

        pairs = zeros(0, 2);
        if highest == 2, pairs = nchoosek(1:numFree + 1, 2); end
        values = zeros(numFree + 1 + size(pairs, 1), numTerms);
        label = strings(size(values, 1), 1);
        for i = 1:numFree + 1
            values(i, constant) = 1;
            if i <= numFree
                values(i, linear(i)) = 1;
                if highest == 2, values(i, second(i, i)) = 1; end
            end
            label(i) = product(pieces, source(used), schema, parts(i));
        end
        for k = 1:size(pairs, 1)
            i = pairs(k, 1);
            j = pairs(k, 2);
            values(numFree + 1 + k, second(i, i)) = -1;
            if j <= numFree
                values(numFree + 1 + k, second(j, j)) = -1;
                values(numFree + 1 + k, second(i, j)) = 1;
            end
            label(numFree + 1 + k) = product(pieces, source(used), schema, parts([i, j]));
        end
        rows{m} = values;
        labels{m} = label;
        single{m} = isempty(used) & (1:size(values, 1)).' <= numFree + 1;
    end
    map = vertcat(rows{:});
    names = vertcat(labels{:});
    isPart = vertcat(single{:});
end

function name = product(pieces, position, schema, parts)
    % Factors in the order of the schema, as in the names of the model terms.
    [~, order] = sort([position, parts]);
    pieces = [pieces, schema.Names(parts)];
    name = strjoin(pieces(order), ":");
end
