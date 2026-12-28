function [average, covariance] = processJoint(fit, unit, labels, block)
    %processJoint - Mean and covariance of new runs together, for one response
    %   [AVERAGE, COVARIANCE] = processJoint(FIT, UNIT, LABELS, BLOCK) predicts
    %   one new run at each of the settings with the coordinates UNIT and LABELS
    %   (see processCoordinates). BLOCK holds the number of the block of every
    %   run: a block of the fit, or a new number of 1 or more for a new block.
    %   Runs with the same number share its shift. AVERAGE is a column and
    %   COVARIANCE a symmetric matrix in response units and their square. Both
    %   are averaged over the parameter sets of FIT (see fitProcess); COVARIANCE
    %   includes the differences between the means of the sets and the scatter
    %   of the runs. It is NaN for a response that was the same in all runs.
    %
    %   See also processCovariance, patworks.doe.GaussianProcessModel
    numRuns = size(unit, 1);
    [each, ~, basis] = patworks.doe.internal.processMoments(fit, unit, labels, block);
    average = each*fit.Weight;
    covariance = NaN(numRuns);
    if fit.IsConstant, return; end
    covariance = zeros(numRuns);
    for k = 1:numel(fit.Weight)
        apart = each(:, k) - average;
        covariance = covariance + fit.Weight(k)*(apart*apart.' + ...
            patworks.doe.internal.processCovariance(fit, basis, basis, k) + ...
            fit.Scale^2*fit.Noise(k)*eye(numRuns));
    end
    covariance = (covariance + covariance.')/2;
end
