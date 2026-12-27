function [terms, sets] = potentialTerms(schema, stated, requested)
    %potentialTerms - Terms that may exist besides those of the stated model
    %   [TERMS, SETS] = potentialTerms(SCHEMA, STATED, REQUESTED) checks the
    %   option PotentialTerms of patworks.doe.design. STATED is the second
    %   output of modelMatrix for the stated model. REQUESTED is "interactions",
    %   "quadratic" or "purequadratic", which give every term of that model
    %   that STATED leaves out, except the intercept, or an exponent matrix
    %   with one row per term and one column per STATED.BasisNames.
    %
    %   TERMS is a struct with Terms (exponent rows) and TermNames (row).
    %   SETS describes the effects that the rows belong to, in the fields of
    %   termGroups: the labels of a category and the parts of a mixture are one
    %   effect, because a single column of theirs depends on which label or
    %   part is the reference. potentialRows gives all columns of an effect the
    %   same prior, so an effect has to be complete.
    %
    %   Error: patworks:doe:PotentialTerms when REQUESTED is not such a matrix,
    %   holds the intercept or a term of the model, adds nothing to it, holds
    %   only part of an effect, holds an effect of a category or a mixture
    %   without the terms of lower order, or has a degree above 2 in the parts
    %   of a mixture.
    %
    %   See also potentialRows, termGroups, patworks.doe.modelMatrix
    none = schema.decode(array2table(zeros(0, numel(schema.Names)), ...
        VariableNames=cellstr(schema.Names)));
    if isnumeric(requested)
        exponents = double(requested);
        if ~ismatrix(exponents) || size(exponents, 2) ~= numel(stated.BasisNames) || ...
                any(~isfinite(exponents) | exponents < 0 | exponents ~= fix(exponents), 'all') || ...
                size(unique(exponents, 'rows'), 1) ~= size(exponents, 1)
            error('patworks:doe:PotentialTerms', ...
                ['PotentialTerms must be a model name or unique nonnegative integer exponent ' ...
                'rows with one column for each of %s.'], strjoin(stated.BasisNames, ", "));
        end
        if any(all(exponents == 0, 2))
            error('patworks:doe:PotentialTerms', ...
                'The intercept (a row of zeros) cannot be a potential term.');
        end
    else
        [~, wider] = patworks.doe.modelMatrix(schema, none, Model=requested);
        keep = any(wider.Terms, 2) & ~ismember(wider.Terms, stated.Terms, 'rows');
        exponents = wider.Terms(keep, :);
        if isempty(exponents)
            error('patworks:doe:PotentialTerms', ...
                'The stated model already holds every term of PotentialTerms="%s".', requested);
        end
    end
    [~, info] = patworks.doe.modelMatrix(schema, none, Terms=exponents);
    terms = struct('Terms', info.Terms, 'TermNames', info.TermNames);
    repeated = ismember(info.Terms, stated.Terms, 'rows');
    if any(repeated)
        error('patworks:doe:PotentialTerms', ...
            'The stated model already holds %s; leave it out of PotentialTerms.', ...
            strjoin(info.TermNames(repeated), ", "));
    end

    % Effects of the stated and the potential terms together.
    combined = info;
    combined.Terms = [stated.Terms; info.Terms];
    groups = patworks.doe.internal.termGroups(schema, combined);
    numGroups = size(groups.Signature, 1);
    isPotential = (1:size(combined.Terms, 1)).' > size(stated.Terms, 1);
    counts = accumarray(groups.Index, 1, [numGroups 1]);
    potentialCounts = accumarray(groups.Index(isPotential), 1, [numGroups 1]);
    required = ones(numGroups, 1);
    ordered = false(1, numel(groups.UnitSource));   % units whose lower order is needed
    for u = 1:numel(groups.UnitSource)
        factor = groups.UnitSource(u);
        degree = groups.Signature(:, u);
        if groups.IsMixtureUnit(u)
            free = nnz(schema.MixtureGroups == schema.MixtureGroups(factor)) - 1;
            sizes = [1; free; free*(free + 1)/2];
            tooHigh = degree > 2 & potentialCounts > 0;
            if any(tooHigh)
                error('patworks:doe:PotentialTerms', ...
                    ['The potential term %s has a degree above 2 in the parts of a mixture, ' ...
                    'which is not supported.'], groups.Label(find(tooHigh, 1)));
            end
            degree = min(degree, 2);
        elseif schema.Types(factor) == "categorical"
            sizes = [1; numel(schema.Levels{factor}) - 1];
            product = sum(info.Terms(:, info.BasisFactorIndices == factor), 2) > 1;
            if any(product)
                error('patworks:doe:PotentialTerms', ...
                    ['The potential term %s is a power or a product of labels of one ' ...
                    'category; use exponent 1 and one label per row.'], ...
                    info.TermNames(find(product, 1)));
            end
        else
            continue
        end
        ordered(u) = true;
        required = required.*sizes(degree + 1);
    end
    partial = potentialCounts > 0 & potentialCounts ~= required;
    if any(partial)
        g = find(partial, 1);
        numStated = counts(g) - potentialCounts(g);
        if numStated > 0
            error('patworks:doe:PotentialTerms', ...
                ['The stated model holds %d and PotentialTerms %d of the %d terms that make up ' ...
                '%s. Put all of them into the stated model or all of them into PotentialTerms.'], ...
                numStated, potentialCounts(g), required(g), groups.Label(g));
        end
        error('patworks:doe:PotentialTerms', ...
            ['PotentialTerms holds %d of the %d terms that make up %s. All labels of a ' ...
            'category belong together, and so do all parts of a mixture and all their ' ...
            'products and squares (PotentialTerms="quadratic").'], ...
            potentialCounts(g), required(g), groups.Label(g));
    end
    complete = groups.Signature(counts == required, :);
    for g = reshape(find(potentialCounts > 0), 1, [])
        for u = find(ordered & groups.Signature(g, :) > 0)
            lower = groups.Signature(g, :);
            lower(u) = lower(u) - 1;
            if ~ismember(lower, complete, 'rows')
                factor = groups.UnitSource(u);
                name = schema.Names(factor);
                if groups.IsMixtureUnit(u), name = "a part of " + schema.MixtureGroups(factor); end
                error('patworks:doe:PotentialTerms', ...
                    ['The potential term %s needs the same term without %s, in the stated ' ...
                    'model or among PotentialTerms.'], groups.Label(g), name);
            end
        end
    end
    chosen = potentialCounts > 0;
    sets = struct('Label', groups.Label(chosen), 'Signature', groups.Signature(chosen, :), ...
        'IsMixtureUnit', groups.IsMixtureUnit, 'UnitSource', groups.UnitSource);
end
