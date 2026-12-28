function [average, variance, basis] = processMoments(fit, unit, labels, block)
    %processMoments - Mean and variance of the true response per parameter set
    %   [AVERAGE, VARIANCE] = processMoments(FIT, UNIT, LABELS) predicts the
    %   response of FIT (see fitProcess) at the settings with the coordinates
    %   UNIT and LABELS (see processCoordinates). AVERAGE and VARIANCE have one
    %   row per setting and one column per parameter set, in response units and
    %   their square. They describe the true response, without the scatter of a
    %   run and without the shift of a block. They are conditional on the set:
    %   average them with FIT.Weight, or use processPrediction.
    %
    %   [...] = processMoments(FIT, UNIT, LABELS, BLOCK) describes the true
    %   response in a given block. BLOCK holds per setting the number of a block
    %   as in the fit, 0 for the response without any shift. In a block without
    %   results of its own the shift adds its full variance.
    %
    %   [..., BASIS] = processMoments(...) also returns what processCovariance
    %   needs for these settings. All settings are then held at once; without
    %   BASIS they are taken 2000 at a time.
    %
    %   Method: with V = K*inv(R) and h = 1 - V*White, both per set,
    %   AVERAGE = mean + K*Coefficients and
    %   VARIANCE = max(prior variance - sum(V.^2) + h^2/Q, 1e-12), scaled. The
    %   last term is for the estimated mean. For a constant response AVERAGE is
    %   its value and VARIANCE 0.
    %
    %   Reference:
    %       Rasmussen, C.E. and Williams, C.K.I. (2006). Gaussian Processes for
    %         Machine Learning. MIT Press, eqs. 2.25, 2.26 and 2.42.
    %
    %   See also processCovariance, processPrediction, processDraws
    number = size(unit, 1);
    if nargin < 4, block = zeros(number, 1); end
    numSets = numel(fit.Weight);
    basis = [];
    if fit.IsConstant
        average = repmat(fit.Center, number, 1);
        variance = zeros(number, 1);
        return
    end
    limit = 2000;
    if nargout < 3 && number > limit
        average = zeros(number, numSets);
        variance = average;
        for first = 1:limit:number
            rows = first:min(first + limit - 1, number);
            if nargout < 2
                average(rows, :) = patworks.doe.internal.processMoments( ...
                    fit, unit(rows, :), labels(rows, :), block(rows));
            else
                [average(rows, :), variance(rows, :)] = patworks.doe.internal.processMoments( ...
                    fit, unit(rows, :), labels(rows, :), block(rows));
            end
        end
        return
    end

    numRuns = numel(fit.Y);
    pairs = patworks.doe.internal.processPairs(unit, labels, fit.Unit, fit.Labels);
    kernel = reshape(patworks.doe.internal.processKernel(fit.Theta, pairs, fit.Layout), ...
        number, numRuns, numSets);
    hasShift = fit.HasBlocks && any(block > 0);
    if hasShift
        sameBlock = double(block > 0 & block == fit.Block.');
        kernel = kernel + sameBlock.*reshape(fit.BlockVariance, 1, 1, []);
    end
    average = reshape(pagemtimes(kernel, reshape(fit.Coefficients, numRuns, 1, numSets)), ...
        number, numSets);
    average = fit.Center + fit.Scale*(fit.Mean.' + average);
    if nargout < 2, return; end

    white = pagemtimes(kernel, fit.InverseRoot);
    lever = 1 - reshape(pagemtimes(white, reshape(fit.White, numRuns, 1, numSets)), ...
        number, numSets);
    prior = exp(fit.Theta(:, fit.Layout.Output)).';
    if hasShift, prior = prior + (block > 0).*fit.BlockVariance.'; end
    variance = prior - reshape(sum(white.^2, 2), number, numSets) + lever.^2./fit.Q.';
    variance = fit.Scale^2*max(variance, 1e-12);
    basis = struct('Unit', unit, 'Labels', labels, 'Block', block, 'White', white, 'Lever', lever);
end
