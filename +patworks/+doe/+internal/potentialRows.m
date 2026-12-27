function [matrix, fixedMatrix, prior] = potentialRows(schema, candidates, fixed, sets, priorSD)
    %potentialRows - Search rows of a Bayesian D-optimal design
    %   [MATRIX, FIXEDMATRIX, PRIOR] = potentialRows(SCHEMA, CANDIDATES, FIXED,
    %   SETS, PRIORSD) returns the model rows with which exchangeDesign makes
    %   det(X'*X + K'*K) large (DuMouchel and Jones 1994). X holds the terms of
    %   the stated model and those that are only possible, and K = PRIOR is the
    %   prior information on the latter.
    %
    %   CANDIDATES is a struct with Runs (the candidates), Matrix (their rows
    %   of the stated model), Feasible (all feasible settings, which include
    %   Runs) and ModelInfo. FIXED is a table of runs that are always in the
    %   plan. SETS comes from potentialTerms. PRIORSD is the prior standard
    %   deviation of a potential term over its range, in units of the
    %   run-to-run standard deviation.
    %
    %   MATRIX has the rows of CANDIDATES.Runs and FIXEDMATRIX those of FIXED.
    %   Their first columns are the stated model. The columns of a potential
    %   term are the residuals of its regression on the stated model over the
    %   settings the plan can use (Feasible and FIXED, each counted once),
    %   divided by their range over these settings. PRIOR is
    %   [0, eye/PRIORSD]: the stated model has no prior.
    %
    %   A category enters with one column for every label, a mixture with one
    %   for every part or, in the second degree, for every pair of parts. The
    %   result does then not depend on the label or the part that modelMatrix
    %   leaves out. The columns of labels and parts sum to a term of lower
    %   order, so each is divided by sqrt(2) as well: a category with two labels
    %   then counts exactly as a factor with two levels. A linear combination
    %   among the columns is harmless, because the prior makes the information
    %   matrix regular.
    %
    %   Error: patworks:doe:PotentialTerms when a column is constant or a
    %   combination of the stated model at all settings.
    %
    %   References:
    %       DuMouchel, W. and Jones, B. (1994). A simple Bayesian modification
    %         of D-optimal designs to reduce dependence on an assumed model.
    %         Technometrics 36, 37-47.
    %       Scheffe, H. (1958). Experiments with mixtures. J. R. Stat. Soc. B
    %         20, 344-360 (products of parts for the second degree).
    %
    %   See also potentialTerms, exchangeDesign, patworks.doe.design
    settings = settingsOf(schema, candidates.Feasible);
    decided = settingsOf(schema, fixed);
    [~, rows] = unique(decided, 'rows', 'stable');
    rows = rows(~ismember(decided(rows, :), settings, 'rows'));
    settings = [settings; decided(rows, :)];
    stated = patworks.doe.modelMatrix(schema, [candidates.Feasible; fixed(rows, :)], ...
        Terms=candidates.ModelInfo.Terms);

    [~, tolerance] = patworks.doe.internal.modelRank(stated, schema);
    [basis, ~] = qr(stated, "econ");
    numSets = size(sets.Signature, 1);
    columns = cell(1, numSets);
    for s = 1:numSets
        [values, weight] = effectColumns(schema, settings, sets, s);
        for repeat = 1:2                                % the second removes rounding
            values = values - basis*(basis.'*values);
        end
        spread = max(values, [], 1) - min(values, [], 1);
        if any(vecnorm(values, 2, 1) <= tolerance | spread <= 1e-9*max(abs(values), [], 1))
            error('patworks:doe:PotentialTerms', ...
                ['No setting that the plan can use separates the potential term %s from the ' ...
                'stated model. Leave the term out, or give the factors more Levels or the ' ...
                'plan more Candidates.'], sets.Label(s));
        end
        columns{s} = weight*(values./spread);
    end
    columns = [columns{:}];

    [~, at] = ismember(settingsOf(schema, candidates.Runs), settings, 'rows');
    matrix = [candidates.Matrix, columns(at, :)];
    [~, at] = ismember(decided, settings, 'rows');
    fixedMatrix = [stated(at, :), columns(at, :)];
    numPotential = size(columns, 2);
    prior = [zeros(numPotential, size(stated, 2)), eye(numPotential)/priorSD];
end

function values = settingsOf(schema, runs)
    values = schema.encode(runs);
    values = values{:, :};
end

function [values, weight] = effectColumns(schema, settings, sets, s)
    % Products of the columns of all units that take part in effect S.
    numSettings = size(settings, 1);
    values = ones(numSettings, 1);
    weight = 1;
    for u = find(sets.Signature(s, :) > 0)
        factor = sets.UnitSource(u);
        degree = sets.Signature(s, u);
        if sets.IsMixtureUnit(u)
            block = settings(:, schema.MixtureGroups == schema.MixtureGroups(factor));
            if degree == 1
                weight = weight/sqrt(2);
            else
                pairs = nchoosek(1:size(block, 2), 2);
                block = block(:, pairs(:, 1)).*block(:, pairs(:, 2));
            end
        elseif schema.Types(factor) == "categorical"
            block = double(settings(:, factor) == 1:numel(schema.Levels{factor}));
            weight = weight/sqrt(2);
        else
            block = settings(:, factor).^degree;
        end
        values = reshape(values.*reshape(block, numSettings, 1, []), numSettings, []);
    end
end
