function groups = termGroups(schema, info)
    %termGroups - Model columns that form one row of an analysis of variance
    %   GROUPS = termGroups(SCHEMA, INFO) groups the columns of a model matrix
    %   by the effect they describe. SCHEMA is a FactorSchema and INFO the
    %   second output of patworks.doe.modelMatrix. The indicators of one
    %   categorical factor belong together, and so do the parts of one mixture
    %   group, because their single columns depend on which label or part is
    %   the reference.
    %
    %   A unit is a continuous factor, a categorical factor or a mixture
    %   group. The signature of a term holds one number per unit: the exponent
    %   of a continuous factor, 1 or 0 for a categorical factor, and the total
    %   degree over the parts of a mixture group. Terms with equal signatures
    %   form one group. Groups are in the order of their first term.
    %
    %   GROUPS is a scalar struct with
    %       Label         - string column, for example "Catalyst",
    %                       "Dose:Catalyst", "X1^2", "mixture^2" or
    %                       "Intercept". Labels can repeat when a mixture group
    %                       has the name of a factor; use the row number.
    %       Signature     - groups-by-units degrees
    %       Index         - column with the group of every model term
    %       IsMixtureUnit - logical row, one entry per unit
    %       UnitSource    - row, index in SCHEMA of the first factor of a unit
    %
    %   See also termSumsOfSquares, patworks.doe.modelMatrix
    source = info.BasisFactorIndices;
    numColumns = numel(source);
    unit = strings(1, numColumns);
    isMixture = false(1, numColumns);
    for k = 1:numColumns
        isMixture(k) = schema.Types(source(k)) == "mixture";
        if isMixture(k)
            unit(k) = schema.MixtureGroups(source(k));
        else
            unit(k) = schema.Names(source(k));
        end
    end
    if numColumns == 0       % a mixture of one part has the intercept only
        groups = struct('Label', "Intercept", 'Signature', zeros(1, 0), ...
            'Index', ones(size(info.Terms, 1), 1), ...
            'IsMixtureUnit', false(1, 0), 'UnitSource', zeros(1, 0));
        return
    end

    key = "f:" + unit;       % a mixture group may carry the name of a factor
    key(isMixture) = "m:" + unit(isMixture);
    [~, first, member] = unique(key, 'stable');
    numUnits = numel(first);
    signature = zeros(size(info.Terms, 1), numUnits);
    for u = 1:numUnits
        signature(:, u) = sum(info.Terms(:, member == u), 2);
        if schema.Types(source(first(u))) == "categorical"
            signature(:, u) = min(signature(:, u), 1);
        end
    end

    [rows, ~, index] = unique(signature, 'rows', 'stable');
    label = strings(size(rows, 1), 1);
    for g = 1:size(rows, 1)
        parts = strings(1, 0);
        for u = find(rows(g, :) > 0)
            part = unit(first(u));
            if rows(g, u) > 1
                part = part + "^" + rows(g, u);
            end
            parts(end+1) = part; %#ok<AGROW>
        end
        if isempty(parts)
            label(g) = "Intercept";
        else
            label(g) = strjoin(parts, ":");
        end
    end
    groups = struct('Label', label, 'Signature', rows, ...
        'Index', reshape(index, [], 1), ...
        'IsMixtureUnit', reshape(isMixture(first), 1, []), ...
        'UnitSource', reshape(source(first), 1, []));
end
