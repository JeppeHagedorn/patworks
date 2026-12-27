function result = planDiagnostics(plan, region)
    %planDiagnostics - Rank, aliasing and prediction variance of a plan
    %   RESULT = planDiagnostics(PLAN, REGION) computes the fields that
    %   patworks.doe.diagnostics documents. PLAN needs Schema, PhysicalRuns,
    %   Model and Terms. REGION is the output of predictionRegion for the terms
    %   of the plan. It is passed in so that design describes the region once
    %   for the search and for the diagnostics.
    %
    %   PredictionVariance is filled when REGION holds prediction runs. The
    %   average variance is then the mean and the maximum the largest value
    %   over those runs; otherwise the maximum is taken over REGION.CheckRows
    %   and the plan's own runs.
    %
    %   Every variance comes from the triangular factor R of the model matrix,
    %   never from C'*C: narrow mixture bounds give condition numbers above
    %   1e6, and their square would leave few correct digits. For a plan with
    %   whole plots or block effects R is the factor of F*C, where F'*F is the
    %   precision matrix of the runs (see planErrors).
    %
    %   A plan with PotentialTerms gets the field PotentialTerms as well. Every
    %   other field describes the stated model only.
    %
    %   See also modelRank, predictionRegion, planErrors, patworks.doe.diagnostics
    [matrix, terms] = patworks.doe.modelMatrix(plan.Schema, plan.PhysicalRuns, ...
        Model=plan.Model, Terms=plan.Terms);
    [n, q] = size(matrix);
    [termRank, tolerance, values] = patworks.doe.internal.modelRank(matrix, plan.Schema);
    aliases = null(matrix, tolerance);
    [structure, errors] = patworks.doe.internal.planErrors(plan);
    weighted = matrix; numContrasts = 0;            % C, or F*C with an error structure
    if ~isempty(errors)
        weighted = errors.Factor*matrix;
        if ~isempty(errors.BlockColumns)
            degrees = patworks.doe.internal.errorDegreesOfFreedom(matrix, {errors.BlockColumns});
            numContrasts = degrees(1);
        end
    end
    fullRank = termRank == q && ...
        (isempty(errors) || numContrasts == size(errors.BlockColumns, 2));

    if region.Source == "plan-runs"
        region.Rows = matrix; region.NumPoints = n; region.MomentRank = termRank;
    end
    listed = region.Source == "prediction-runs";
    checkSource = region.CheckSource; checkRows = region.CheckRows;
    if ~listed
        checkRows = [checkRows; matrix];
        if checkSource == "", checkSource = "plan-runs";
        else, checkSource = checkSource + "+plan-runs"; end
    end

    condition = Inf; logDet = -Inf; leverage = NaN(n, 1); variance = [];
    dEfficiency = 0; average = NaN; largest = NaN; gEfficiency = NaN;
    standardError = NaN(1, q);
    if fullRank
        condition = values(1)/values(q);
        [~, r] = qr(weighted, 0);
        leverage = scaledVariance(matrix, r);
        logDet = 2*sum(log(abs(diag(r))));
        dEfficiency = exp(logDet/q)/n;
        standardError = sqrt(sum((r\eye(q)).^2, 2)).';
        if isempty(region.Rows)
            average = trace((r.'\region.Moments)/r);
        else
            pointVariance = scaledVariance(region.Rows, r);
            average = mean(pointVariance);
            if listed, variance = pointVariance; end
        end
        largest = max(scaledVariance(checkRows, r));
        gEfficiency = q/(n*largest);
    elseif listed
        variance = NaN(region.NumPoints, 1);
    end

    norms = sqrt(sum(matrix.^2, 1));
    normalized = matrix./max(norms, eps);
    result = struct('Rank', termRank, 'NumTerms', q, 'NumRuns', n, ...
        'ResidualDegreesOfFreedom', n - termRank - numContrasts, ...
        'IsFullRank', fullRank, 'ConditionNumber', condition, ...
        'SingularValues', values, 'AliasDirections', aliases, ...
        'NormalizedTermGram', normalized.'*normalized, ...
        'PredictionVariance', variance, 'Leverage', leverage, ...
        'LogDetInformation', logDet, 'TermNames', terms.TermNames, ...
        'DroppedMixtureFactors', terms.DroppedMixtureFactors, ...
        'Scope', scopeText(structure, ~isempty(errors) && ~isempty(errors.PlotIndicator)), ...
        'DEfficiency', dEfficiency, 'AveragePredictionVariance', average, ...
        'MaxPredictionVariance', largest, 'GEfficiency', gEfficiency);
    result.PredictionRegion = struct('Source', region.Source, ...
        'NumPoints', region.NumPoints, 'MomentRank', region.MomentRank, ...
        'CheckSource', checkSource, 'NumCheckPoints', size(checkRows, 1));
    result.RelativeStandardError = standardError;
    [result.WholePlotDegreesOfFreedom, result.BlockDegreesOfFreedom, ...
        result.RunDegreesOfFreedom] = errorDegrees(plan, matrix, errors, termRank, tolerance);
    result.ErrorStructure = structure;
    if isfield(plan, 'PotentialTerms')
        result.PotentialTerms = potentialReport(plan, matrix, terms, fullRank);
        result.Scope = result.Scope + "; potential terms are not part of it, see PotentialTerms";
    end
end

function report = potentialReport(plan, matrix, terms, fullRank)
    % What the runs say about each term that is only possible. Nothing can be
    % added to a model that is not estimable itself. A term that has since been
    % added to plan.Terms belongs to the stated model and gets no row.
    requested = plan.PotentialTerms.Terms;
    requested = requested(~ismember(requested, terms.Terms, 'rows'), :);
    variables = {'Term', 'EstimableAlone', 'EstimableTogether', 'LargestAlias', 'ShiftedTerm'};
    if isempty(requested)                    % modelMatrix would read this as Model
        report = table(strings(0, 1), false(0, 1), false(0, 1), NaN(0, 1), strings(0, 1), ...
            VariableNames=variables);
        return
    end
    [columns, info] = patworks.doe.modelMatrix(plan.Schema, plan.PhysicalRuns, Terms=requested);
    count = size(columns, 2);
    alone = false(count, 1); together = false(count, 1);
    largest = NaN(count, 1); shifted = strings(count, 1);
    if fullRank
        together = estimable(matrix, columns, plan.Schema);
        groups = patworks.doe.internal.termGroups(plan.Schema, info);
        for g = 1:size(groups.Signature, 1)
            members = groups.Index == g;         % all labels of a category, for example
            alone(members) = estimable(matrix, columns(:, members), plan.Schema);
        end
        aliases = patworks.doe.aliasMatrix(plan, Omitted="potential");
        shifts = abs(aliases{:, :});
        shifts(all(terms.Terms == 0, 2), :) = 0; % a square always shifts the intercept
        [highest, row] = max(shifts, [], 1);
        largest = highest.';
        names = terms.TermNames(row);
        shifted(largest > 0) = names(largest > 0);
    end
    report = table(reshape(info.TermNames, [], 1), alone, together, largest, shifted, ...
        VariableNames=variables);
end

function possible = estimable(stated, columns, schema)
    % Whether each coefficient of COLUMNS is determined in the model that holds
    % STATED and COLUMNS: its column adds one to the rank of all others.
    count = size(columns, 2);
    possible = false(count, 1);
    complete = patworks.doe.internal.modelRank([stated, columns], schema);
    for k = 1:count
        others = columns(:, (1:count) ~= k);
        possible(k) = patworks.doe.internal.modelRank([stated, others], schema) < complete;
    end
end

function [betweenPlots, betweenBlocks, betweenRuns] = errorDegrees(plan, matrix, errors, termRank, tolerance)
    % What is left to estimate each variance; NaN for a part the plan does not
    % have. With an error structure these are the numbers that the fit checks.
    betweenPlots = NaN; betweenBlocks = NaN;
    if ~isempty(errors)
        parts = {errors.BlockIndicator, errors.PlotIndicator};
        present = ~cellfun(@isempty, parts);
        degrees = patworks.doe.internal.errorDegreesOfFreedom( ...
            [matrix, errors.BlockColumns], parts(present));
        betweenRuns = degrees(end);
        if present(1), betweenBlocks = degrees(1); end
        if present(2), betweenPlots = degrees(end-1); end
        return
    end
    n = size(matrix, 1);
    betweenRuns = n - termRank;
    if ~isfield(plan, 'WholePlots') || isempty(plan.WholePlots), return; end
    % Such a plan can have thousands of whole plots. Their indicators explain
    % the averages of the whole plots, so that the rank of both together is the
    % number of whole plots plus the rank of what varies inside them.
    plots = patworks.doe.internal.runLabels(plan.WholePlots, n, "WholePlots");
    numPlots = max(plots);
    means = sparse(plots, (1:n).', 1)*matrix./accumarray(plots, 1);
    varying = sum(svd(matrix - means(plots, :)) > tolerance);
    betweenPlots = numPlots + varying - termRank;
    betweenRuns = n - numPlots - varying;
end

function text = scopeText(structure, hasPlots)
    if ~structure.Structured
        text = "Conditional on the stated model; blocks and correlated errors are not fitted effects";
        return
    end
    parts = strings(1, 0);
    if structure.BlockEffects == "fixed"
        parts = "fixed block effects";
    elseif structure.BlockEffects == "random"
        parts = sprintf("random blocks (variance ratio %g)", structure.BlockVarianceRatio);
    end
    if hasPlots
        parts(end+1) = sprintf("random whole plots (variance ratio %g)", ...
            structure.WholePlotVarianceRatio);
    end
    text = "Conditional on the stated model and on " + strjoin(parts, " and ") + ...
        "; variances in units of the run-to-run variance";
end

function variance = scaledVariance(rows, r)
    % c*inv(C'*C)*c' for every row c, with r'*r = C'*C.
    variance = sum((rows/r).^2, 2);
end
