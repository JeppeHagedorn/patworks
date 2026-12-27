function result = analysisTables(model, alpha, type, responseNames)
    %analysisTables - Coefficient table, analysis of variance and fit statistics
    %   RESULT = analysisTables(MODEL, ALPHA, TYPE, RESPONSENAMES) does the
    %   work of ResponseSurfaceModel.analyze, whose help describes RESULT and
    %   gives the references. MODEL holds its runs, ALPHA is 1 - Confidence,
    %   TYPE is "partial" or "sequential", and RESPONSENAMES is a string row
    %   with one name per response.
    %
    %   Everything is recomputed from the runs and from fitted + residual, the
    %   response. Sums of squares are lengths of projections or of deviations
    %   from means, never differences of sums, and a sum of squares at or below
    %   1e-24*sum(y.^2) is rounding and set to zero (see termSumsOfSquares).
    %
    %   Pure error with fixed blocks is the residual of the model "one mean per
    %   setting plus block effects", as Gilmour and Trinca (2000) recommend. It
    %   rests on nothing that the fit does not assume already, and it uses
    %   settings repeated in different blocks, often the only repeats there
    %   are. Repeats inside one block alone would need no such assumption but
    %   leave few or no degrees of freedom, and lack of fit would then mix
    %   terms missing from the model with interactions of blocks and factors.
    %
    %   Models with whole plots or random blocks have no residual mean square
    %   that fits every term. Their term tests are those of contrastTest for
    %   the contrasts U'*X, with U the basis of the term from termSumsOfSquares
    %   and X the fitted model matrix. In independent runs U'*X*b = 0 is the
    %   hypothesis of the partial F test, so the row means the same in both
    %   tables.
    %
    %   References:
    %       Gilmour, S.G. and Trinca, L.A. (2000). Some practical advice on
    %         polynomial regression analysis from blocked response surface
    %         designs. Commun. Stat. Theory Methods 29, 2157-2180.
    %       Goos, P. and Gilmour, S.G. (2017). Testing for lack of fit in
    %         blocked, split-plot, and other multi-stratum designs. J. Qual.
    %         Technol. 49, 320-336.
    %
    %   See also patworks.doe.ResponseSurfaceModel, termGroups, blendingMap
    structure = model.ErrorStructure;
    mixed = structure.Type == "mixed";
    if mixed && type == "sequential"
        error('patworks:doe:MixedModelNotSupported', ...
            ['Sequential sums of squares are not available for a model with whole plots ' ...
            'or random blocks. Use SumOfSquares="partial".']);
    end
    [X, info] = patworks.doe.modelMatrix(model.Schema, model.Runs, ...
        Model=model.Model, Terms=model.Terms);
    [numRuns, numTerms] = size(X);
    y = model.FittedResponse + model.Residuals;
    rounding = 1e-24*sum(y.^2, 1);
    sse = sum(model.Residuals.^2, 1);
    sse(sse <= rounding | model.DFE == 0) = 0;
    known = sse > 0;                       % responses with an estimate of the error

    groups = patworks.doe.internal.termGroups(model.Schema, info);
    [effects, coding] = patworks.doe.internal.effectCoding( ...
        model.Schema, model.Runs, model.Model, model.Terms, X);
    parts = patworks.doe.internal.errorStructure(numRuns, ...
        Blocks=structure.Blocks, BlockEffects=structure.BlockEffects);
    blocks = parts.BlockColumns;
    isIntercept = all(info.Terms == 0, 2);
    isTerm = any(groups.Signature ~= 0, 2);
    [map, blendNames, isPart, reason] = patworks.doe.internal.blendingMap(model.Schema, info);

    vif = NaN(numTerms, 1);
    if ~mixed && any(isIntercept)
        vif = sum(inverseRFactor(model).^2, 2).*sum((X - mean(X, 1)).^2, 1).';
        vif(isIntercept) = NaN;
    end
    if mixed
        [anova, statistics] = mixedTables(model, X, effects, groups, blocks);
    else
        [anova, statistics] = leastSquaresTables(model, X, effects, groups, blocks, type, ...
            y, sse, rounding);
    end

    numResponses = numel(responseNames);
    [coefficientParts, blendingParts, anovaParts] = deal(cell(numResponses, 1));
    for k = 1:numResponses
        rows = estimateTable(model, eye(numTerms), k, alpha, known(k));
        coefficientParts{k} = [labelled(responseNames(k), info.TermNames), rows, ...
            table(vif, VariableNames="VIF")];
        rows = estimateTable(model, map, k, alpha, known(k));
        rows.tStatistic(isPart) = NaN;
        rows.pValue(isPart) = NaN;
        blendingParts{k} = [labelled(responseNames(k), blendNames), rows];
        name = repmat(responseNames(k), numel(anova.RowType), 1);
        anovaParts{k} = table(name, anova.RowType, anova.Source, anova.DF, ...
            anova.DenominatorDF(:, k), anova.SumSq(:, k), anova.MeanSq(:, k), ...
            anova.F(:, k), anova.p(:, k), VariableNames=["Response", "RowType", "Source", ...
            "DF", "DenominatorDF", "SumSq", "MeanSq", "F", "pValue"]);
    end

    each = @(value) repmat(value, numResponses, 1);
    residualSD = NaN(1, numResponses);
    residualSD(known) = sqrt(model.ResidualVariance(known));
    result = struct();
    result.Coefficients = vertcat(coefficientParts{:});
    result.Blending = vertcat(blendingParts{:});
    result.Anova = vertcat(anovaParts{:});
    result.Statistics = table(responseNames.', each(numRuns), each(model.DFE), residualSD.', ...
        statistics.R2.', statistics.AdjustedR2.', statistics.PredictedR2.', ...
        statistics.PRESS.', statistics.LackOfFitP.', each(any(isIntercept)), ...
        VariableNames=["Response", "NumRuns", "DFE", "ResidualSD", "R2", "AdjustedR2", ...
        "PredictedR2", "PRESS", "LackOfFitP", "TotalCorrected"]);
    result.SumOfSquares = type;
    result.Confidence = 1 - alpha;
    result.Notes = [errorNotes(model, anova, statistics, known, responseNames); ...
        termNotes(model.Schema, info, groups, isTerm, coding, reason)];
end

function rows = labelled(response, terms)
    terms = reshape(terms, [], 1);
    rows = table(repmat(response, numel(terms), 1), terms, VariableNames=["Response", "Term"]);
end

function rows = estimateTable(model, C, k, alpha, known)
    % The rows of C times the coefficients of response K.
    [estimate, standardError, df] = contrast(model, C, k);
    if ~known, standardError(:) = NaN; end
    t = estimate./standardError;
    p = patworks.doe.internal.fUpperTail(t.^2, 1, df);
    half = patworks.doe.internal.tCritical(alpha, df).*standardError;
    rows = table(estimate, standardError, df, t, p, estimate - half, estimate + half, ...
        VariableNames=["Estimate", "StandardError", "DFE", "tStatistic", "pValue", ...
        "Lower", "Upper"]);
end

function [anova, statistics] = leastSquaresTables(model, X, effects, groups, blocks, ...
        type, y, sse, rounding)
    % Independent runs, also with fixed blocks. Rows by responses.
    [numRuns, numTerms] = size(X);
    isIntercept = all(model.Terms == 0, 2);
    isTerm = any(groups.Signature ~= 0, 2);
    hasMean = any(isIntercept);
    dfe = model.DFE;
    known = sse > 0;
    sums = patworks.doe.internal.termSumsOfSquares(effects, groups, y, type, blocks);
    dfModel = numTerms - hasMean;
    modelSum = jointSum(effects, isIntercept, y, blocks);
    total = sum((y - hasMean*mean(y, 1)).^2, 1);
    total(total <= rounding) = 0;

    % Pure error is what a model with one mean per setting leaves over. With
    % fixed blocks that model has the block effects as well: as in the fit
    % they add to the means, so repeats in different blocks count too.
    settings = model.Schema.encode(model.Runs);
    [~, ~, setting] = uniquetol(settings{:, :}, 1e-9, 'ByRows', true, 'DataScale', 1);
    member = double(setting == (1:max(setting)));
    settingMean = @(values) member*((member.'*values)./sum(member, 1).');
    anyResponse = settingMean(y);          % fitted values without a polynomial
    dfPure = numRuns - size(member, 2);
    if ~isempty(blocks)
        inside = blocks - settingMean(blocks);
        [basis, values, ~] = svd(inside, 'econ');
        basis = basis(:, diag(values) > 1e-8*norm(blocks));
        anyResponse = anyResponse + basis*(basis.'*(y - anyResponse));
        dfPure = dfPure - size(basis, 2);
    end
    pure = sum((y - anyResponse).^2, 1);
    pure(pure <= rounding | dfPure == 0) = 0;
    dfLack = max(dfe - dfPure, 0);
    lack = sum((anyResponse - model.FittedResponse).^2, 1);
    lack(lack <= rounding | dfLack == 0) = 0;

    numRows = nnz(isTerm);
    anova = struct();
    anova.RowType = ["model"; repmat("term", numRows, 1); "residual"; "lack-of-fit"; ...
        "pure-error"; "total"];
    anova.Source = ["Model"; groups.Label(isTerm); "Residual"; "Lack of fit"; ...
        "Pure error"; "Total"];
    anova.DF = [dfModel; sums.DF(isTerm); dfe; dfLack; dfPure; numRuns - hasMean];
    anova.SumSq = [modelSum; sums.SumSq(isTerm, :); sse; lack; pure; total];
    denominator = [repmat(dfe, numRows + 1, 1); NaN; dfPure; NaN; NaN];
    if ~isempty(blocks)
        anova.RowType = ["blocks"; anova.RowType];
        anova.Source = ["Blocks"; anova.Source];
        anova.DF = [size(blocks, 2); anova.DF];
        blockSum = jointSum([X(:, isIntercept), blocks], ...
            [true(nnz(isIntercept), 1); false(size(blocks, 2), 1)], y, zeros(numRuns, 0));
        anova.SumSq = [blockSum; anova.SumSq];
        denominator = [NaN; denominator];
    end
    anova.DenominatorDF = repmat(denominator, 1, numel(sse));
    anova.MeanSq = anova.SumSq./anova.DF;
    anova.MeanSq(anova.DF == 0, :) = NaN;
    errorMean = NaN(size(anova.SumSq));
    tested = ismember(anova.RowType, ["model", "term"]);
    errorMean(tested, known) = repmat(sse(known)/dfe, nnz(tested), 1);
    isLack = anova.RowType == "lack-of-fit";
    tested = pure > 0 & dfLack > 0;
    errorMean(isLack, tested) = pure(tested)/dfPure;
    anova.F = anova.MeanSq./errorMean;
    anova.p = patworks.doe.internal.fUpperTail(anova.F, anova.DF, anova.DenominatorDF);

    % With fixed blocks these refer to the variation within blocks.
    explainable = modelSum + sse;
    [basis, ~] = qr([blocks, X], "econ");
    slack = 1 - sum(basis.^2, 2);
    press = sum((model.Residuals./slack).^2, 1);
    press(~known | any(slack <= 1e-10)) = NaN;
    adjusted = 1 - (sse/dfe)./(explainable/(dfModel + dfe));
    adjusted(~known) = NaN;
    statistics = struct('R2', 1 - sse./explainable, 'AdjustedR2', adjusted, ...
        'PredictedR2', 1 - press./explainable, 'PRESS', press, ...
        'LackOfFitP', anova.p(isLack, :), 'NumSettings', size(member, 2));
end

function [anova, statistics] = mixedTables(model, X, effects, groups, blocks)
    % Whole plots or random blocks: one row per term, tested by contrasts.
    isTerm = any(groups.Signature ~= 0, 2);
    bases = patworks.doe.internal.termSumsOfSquares(effects, groups, ...
        zeros(size(X, 1), 0), "partial", blocks);
    basis = bases.U(isTerm);
    undefined = NaN(numel(basis), size(model.Coefficients, 2));
    anova = struct('RowType', repmat("term", numel(basis), 1), ...
        'Source', reshape(groups.Label(isTerm), [], 1), ...
        'DF', reshape(bases.DF(isTerm), [], 1), 'DenominatorDF', undefined, ...
        'SumSq', undefined, 'MeanSq', undefined, 'F', undefined, 'p', undefined);
    for g = 1:numel(basis)
        L = basis{g}.'*X;
        for k = 1:size(undefined, 2)
            [anova.F(g, k), ~, anova.DenominatorDF(g, k), anova.p(g, k)] = ...
                contrastTest(model, L, k);
        end
    end
    undefined = NaN(1, size(undefined, 2));
    statistics = struct('R2', undefined, 'AdjustedR2', undefined, 'PredictedR2', undefined, ...
        'PRESS', undefined, 'LackOfFitP', undefined);
end

function sumSq = jointSum(matrix, isIntercept, y, always)
    % What all columns except the intercept explain together, after ALWAYS.
    if all(isIntercept)
        sumSq = zeros(1, size(y, 2));
        return
    end
    parts = struct('Signature', [0; 1], 'Index', 2 - isIntercept, 'IsMixtureUnit', false);
    if ~any(isIntercept)
        parts.Signature = 1;
        parts.Index = ones(numel(isIntercept), 1);
    end
    result = patworks.doe.internal.termSumsOfSquares(matrix, parts, y, "partial", always);
    sumSq = result.SumSq(end, :);
end

function notes = errorNotes(model, anova, statistics, known, responseNames)
    % The assumption about the errors, and what cannot be estimated.
    structure = model.ErrorStructure;
    if structure.Type == "mixed"
        notes = "Random " + randomParts(structure) + ": variances by REML, F tests and " + ...
            "degrees of freedom by Kenward and Roger. Sums of squares, R2, PRESS and lack " + ...
            "of fit are not defined for such a model.";
        if structure.BlockEffects == "fixed"
            notes = notes + " Block effects are fixed.";
        end
        components = model.VarianceComponents;
        if any(known(components.Response(components.AtZero)))
            notes(end+1, 1) = "A variance is estimated as zero (see VarianceComponents). It is " + ...
                "kept in the degrees of freedom, so the tests are rather too careful.";
        end
        few = any(anova.DenominatorDF < 3 - 1e-6, 2);
        if any(few)
            notes(end+1, 1) = "Fewer than 3 denominator degrees of freedom for " + ...
                strjoin(reshape(anova.Source(few), 1, []), ", ") + ": the whole plots, " + ...
                "blocks or runs are repeated too little for a reliable test.";
        end
        if any(~known)
            notes(end+1, 1) = noEstimate(responseNames(~known));
        end
        return
    end

    notes = "Assumes independent runs with equal variance. If factors were hard to change " + ...
        "or runs fall into blocks, fit with WholePlots or Blocks.";
    if structure.Type == "fixed-blocks"
        notes = "Fixed block effects; assumes independent runs with equal variance inside the " + ...
            "blocks. Blocks have no F test. R2, adjusted and predicted R2 refer to the " + ...
            "variation inside blocks. Settings repeated in different blocks count as pure " + ...
            "error after the block effects are removed.";
    end
    if model.DFE == 0
        notes(end+1, 1) = "The model has no residual degrees of freedom (saturated), so " + ...
            "there is no estimate of the error: standard errors, intervals, tests, adjusted R2 " + ...
            "and PRESS are NaN.";
        return
    elseif any(~known)
        notes(end+1, 1) = noEstimate(responseNames(~known));
    end
    dfPure = anova.DF(anova.RowType == "pure-error");
    dfLack = anova.DF(anova.RowType == "lack-of-fit");
    pure = anova.SumSq(anova.RowType == "pure-error", :);
    repeated = statistics.NumSettings < size(model.Residuals, 1);
    if dfPure == 0 && ~repeated
        notes(end+1, 1) = "No runs were repeated at the same settings, so lack of fit " + ...
            "cannot be tested.";
    elseif dfPure == 0                     % only possible with fixed blocks
        notes(end+1, 1) = "Settings were repeated in different blocks only, and these repeats " + ...
            "are all needed to estimate the block effects, so lack of fit cannot be tested.";
    elseif dfLack == 0 && numel(model.TermNames) >= statistics.NumSettings
        notes(end+1, 1) = "The model has a term for every different setting, so lack of fit " + ...
            "cannot be tested.";
    elseif dfLack == 0
        notes(end+1, 1) = "The model and the block effects together describe every different " + ...
            "setting, so lack of fit cannot be tested.";
    elseif any(pure == 0 & known)
        apart = "";
        if structure.Type == "fixed-blocks", apart = " after the block effects are removed"; end
        notes(end+1, 1) = "Repeated runs have identical values of " + ...
            strjoin(responseNames(pure == 0 & known), ", ") + apart + ...
            ", so there is no pure error to test lack of fit against.";
    end
    if any(known & isnan(statistics.PRESS))
        notes(end+1, 1) = "At least one run has leverage 1: the model passes through it " + ...
            "whatever its value, so PRESS and predicted R2 are NaN.";
    end
end

function note = noEstimate(names)
    note = "The model fits " + strjoin(names, ", ") + " exactly, so there is no estimate " + ...
        "of the error: standard errors, intervals, tests, adjusted R2 and PRESS are NaN.";
end

function names = randomParts(structure)
    names = "whole plots";
    if structure.BlockEffects == "random"
        names = "blocks";
        if ~isempty(structure.WholePlots), names = "blocks and whole plots"; end
    end
end

function notes = termNotes(schema, info, groups, isTerm, coding, reason)
    % How to read the rows of categories and mixtures.
    notes = strings(0, 1);
    types = schema.Types(groups.UnitSource);
    degree = sum(groups.Signature, 2);
    hasCategory = any(groups.Signature(:, types == "categorical") > 0, 2);
    if coding == "treatment"
        notes(end+1, 1) = "Terms with a category lack lower-order terms (the intercept " + ...
            "counts as one), so the term rows of Anova depend on which label comes first.";
    elseif any(isTerm & hasCategory & degree > 1)
        notes(end+1, 1) = "Coefficients compare categories with their first label. With " + ...
            "products in the model, lower-order coefficients hold at that label only, and " + ...
            "their p-values can differ from those in Anova, which average over the labels.";
    end
    if any(groups.IsMixtureUnit)
        left = strjoin(info.DroppedMixtureFactors, ", ");
        notes(end+1, 1) = "Mixture terms in Coefficients are relative to the part left out (" + ...
            left + "), and their p-values and VIF change with the order of the parts. Read " + ...
            "Blending and the mixture rows of Anova instead.";
    end
    if reason ~= ""
        notes(end+1, 1) = reason;
    end
end
