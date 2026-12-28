function covariance = processCovariance(fit, first, second, sets)
    %processCovariance - Covariance of the true response between settings
    %   COVARIANCE = processCovariance(FIT, FIRST, SECOND) returns the
    %   covariance, given the results of FIT, between the true response at the
    %   settings FIRST and at the settings SECOND, both the output BASIS of
    %   processMoments. It has one row per setting of FIRST, one column per
    %   setting of SECOND and one page per parameter set, in squared response
    %   units.
    %
    %   COVARIANCE = processCovariance(FIT, FIRST, SECOND, SETS) does so for the
    %   parameter sets SETS only. With many settings take one set at a time.
    %
    %   The response must not be constant. The variance of processMoments is the
    %   diagonal of processCovariance(FIT, B, B), but never below 1e-12 scaled.
    %
    %   See also processMoments, processDraws
    if nargin < 4, sets = 1:numel(fit.Weight); end
    sets = reshape(sets, 1, []);
    numFirst = size(first.Unit, 1);
    numSecond = size(second.Unit, 1);
    pairs = patworks.doe.internal.processPairs(first.Unit, first.Labels, second.Unit, second.Labels);
    covariance = reshape(patworks.doe.internal.processKernel(fit.Theta(sets, :), pairs, fit.Layout), ...
        numFirst, numSecond, numel(sets));
    if fit.HasBlocks
        sameBlock = double(first.Block > 0 & first.Block == second.Block.');
        covariance = covariance + sameBlock.*reshape(fit.BlockVariance(sets), 1, 1, []);
    end
    levers = reshape(first.Lever(:, sets), numFirst, 1, numel(sets)).* ...
        reshape(second.Lever(:, sets), 1, numSecond, numel(sets));
    covariance = covariance + levers./reshape(fit.Q(sets), 1, 1, []) - ...
        pagemtimes(first.White(:, :, sets), 'none', second.White(:, :, sets), 'transpose');
    covariance = fit.Scale^2*covariance;
end
