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
    %   1e6, and their square would leave few correct digits.
    %
    %   See also predictionRegion, patworks.doe.diagnostics
    [matrix, terms] = patworks.doe.modelMatrix(plan.Schema, plan.PhysicalRuns, ...
        Model=plan.Model, Terms=plan.Terms);
    [n, q] = size(matrix);
    values = svd(matrix);
    tolerance = max(n, q)*eps(max([values; 1]));
    modelRank = sum(values > tolerance);
    aliases = null(matrix, tolerance);
    fullRank = modelRank == q;

    if region.Source == "plan-runs"
        region.Rows = matrix; region.NumPoints = n; region.MomentRank = modelRank;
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
    if fullRank
        condition = values(1)/values(q);
        [~, r] = qr(matrix, 0);
        leverage = scaledVariance(matrix, r);
        logDet = 2*sum(log(abs(diag(r))));
        dEfficiency = exp(logDet/q)/n;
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
    result = struct('Rank', modelRank, 'NumTerms', q, 'NumRuns', n, ...
        'ResidualDegreesOfFreedom', n - modelRank, ...
        'IsFullRank', fullRank, 'ConditionNumber', condition, ...
        'SingularValues', values, 'AliasDirections', aliases, ...
        'NormalizedTermGram', normalized.'*normalized, ...
        'PredictionVariance', variance, 'Leverage', leverage, ...
        'LogDetInformation', logDet, 'TermNames', terms.TermNames, ...
        'DroppedMixtureFactors', terms.DroppedMixtureFactors, ...
        'Scope', "Conditional on the stated model; blocks and correlated errors are not fitted effects", ...
        'DEfficiency', dEfficiency, 'AveragePredictionVariance', average, ...
        'MaxPredictionVariance', largest, 'GEfficiency', gEfficiency);
    result.PredictionRegion = struct('Source', region.Source, ...
        'NumPoints', region.NumPoints, 'MomentRank', region.MomentRank, ...
        'CheckSource', checkSource, 'NumCheckPoints', size(checkRows, 1));
end

function variance = scaledVariance(rows, r)
    % c*inv(C'*C)*c' for every row c, with r'*r = C'*C.
    variance = sum((rows/r).^2, 2);
end
