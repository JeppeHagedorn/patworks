function [value, gradient] = processObjective(theta, data)
    %processObjective - What the fit of the process model makes small
    %   [VALUE, GRADIENT] = processObjective(THETA, DATA) returns minus the log
    %   of likelihood times prior at the parameters THETA (column, see
    %   processPrior), without constants, and its derivatives (column). DATA is
    %   a scalar struct:
    %       Y         - the response, centered and divided by its standard
    %                   deviation (column)
    %       Pairs     - processPairs of the runs with themselves
    %       SameBlock - runs-by-runs, 1 where two runs share a block, else 0
    %       Layout    - output of processPrior
    %
    %   The runs have the covariance A = K + w*SameBlock + (s + 1e-9)*I with the
    %   kernel K, the block variance w and the variance s of a run. The constant
    %   mean takes its generalized least-squares value. With A = R'*R and a the
    %   residual divided by R', VALUE is a'*a/2 + sum(log(diag(R))) - log(prior).
    %   VALUE is 1e10, with a gradient of zero, where A has no Cholesky factor.
    %
    %   Reference:
    %       Rasmussen, C.E. and Williams, C.K.I. (2006). Gaussian Processes for
    %         Machine Learning. MIT Press, eqs. 2.30 and 5.9.
    %
    %   See also processKernel, processPrior, fitProcess
    layout = data.Layout;
    numRuns = numel(data.Y);
    [covariance, slope] = patworks.doe.internal.processKernel(theta.', data.Pairs, layout);
    noise = exp(theta(layout.Noise));
    total = reshape(covariance, numRuns, numRuns);
    if ~isempty(layout.Block)
        total = total + exp(theta(layout.Block))*data.SameBlock;
    end
    diagonal = 1:numRuns+1:numRuns^2;
    total(diagonal) = total(diagonal) + noise + 1e-9;
    [R, failed] = chol(total);
    if failed
        value = 1e10;
        gradient = zeros(numel(theta), 1);
        return
    end
    white = R.'\[ones(numRuns, 1), data.Y];
    average = (white(:, 1).'*white(:, 2))/(white(:, 1).'*white(:, 1));
    residual = white(:, 2) - average*white(:, 1);

    % The prior. For a correlation 2.5*log(rho) + 1.5*log(1-rho).
    z = (theta - layout.Center)./layout.Deviation;
    priorSlope = -z./layout.Deviation;
    logit = theta(layout.Correlation);
    rho = 1./(1 + exp(-logit));
    z(layout.Correlation) = 0;
    priorSlope(layout.Correlation) = 2.5*(1 - rho) - 1.5*rho;
    logPrior = -sum(z.^2)/2 - sum(2.5*log1p(exp(-logit)) + 1.5*log1p(exp(logit)));
    value = (residual.'*residual)/2 + sum(log(diag(R))) - logPrior;
    if nargout < 2, return; end

    solved = R\residual;
    inverseRoot = R\eye(numRuns);
    weight = reshape(solved*solved.' - inverseRoot*inverseRoot.', [], 1);
    gradient = zeros(numel(theta), 1);
    gradient(layout.Length) = (data.Pairs.Distance.'*(weight.*slope)).* ...
        exp(-2*theta(layout.Length));
    gradient(layout.Noise) = noise*sum(weight(diagonal));
    gradient(layout.Output) = weight.'*covariance;
    gradient(layout.Correlation) = (data.Pairs.Differs.'*(weight.*covariance)).*(1 - rho);
    if ~isempty(layout.Block)
        gradient(layout.Block) = exp(theta(layout.Block))*(weight.'*data.SameBlock(:));
    end
    gradient = -gradient/2 - priorSlope;
end
