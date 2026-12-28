function [draws, sets] = processDraws(fit, unit, labels, numDraws, seed)
    %processDraws - Joint draws of the true response at several settings
    %   [DRAWS, SETS] = processDraws(FIT, UNIT, LABELS, NUMDRAWS, SEED) draws
    %   the true response of FIT (see fitProcess) NUMDRAWS times at all settings
    %   together, in response units: one row per draw and one column per
    %   setting. SETS holds the parameter set of every draw (see dealSets), so
    %   all draws count equally.
    %
    %   The numbers are fixed by SEED (see fixedNormals): settings added at the
    %   end leave the draws at the earlier ones unchanged, up to the small term
    %   on the diagonal. Give every response its own seed. A constant response
    %   gives its value in all draws.
    %
    %   One covariance of settings-by-settings is held at a time, but the
    %   factors of all sets need settings-by-runs-by-sets numbers.
    %
    %   See also processMoments, processCovariance, fixedNormals
    number = size(unit, 1);
    sets = patworks.doe.internal.dealSets(fit.Weight, numDraws, seed);
    if fit.IsConstant
        draws = repmat(fit.Center, numDraws, number);
        return
    end
    [average, ~, basis] = patworks.doe.internal.processMoments(fit, unit, labels);
    draws = patworks.doe.internal.fixedNormals(numDraws, number, seed);
    for k = reshape(unique(sets), 1, [])
        covariance = patworks.doe.internal.processCovariance(fit, basis, basis, k);
        covariance = (covariance + covariance.')/2;
        extra = 1e-7*mean(diag(covariance)) + 1e-10*fit.Scale^2;
        [R, failed] = chol(covariance + extra*eye(number));
        while failed                             % rounding with many close settings
            extra = 10*extra;
            [R, failed] = chol(covariance + extra*eye(number));
        end
        rows = sets == k;
        draws(rows, :) = average(:, k).' + draws(rows, :)*R;
    end
end
