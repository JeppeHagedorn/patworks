function [values, slope] = processKernel(theta, pairs, layout)
    %processKernel - Covariance of the true response between pairs of settings
    %   VALUES = processKernel(THETA, PAIRS, LAYOUT) returns one row per pair of
    %   PAIRS (see processPairs) and one column per row of THETA, the
    %   parameters of the model in the order of LAYOUT (see processPrior):
    %
    %       v * (1 + a + a^2/3) * exp(-a) * rho^(labels differ)
    %       a = sqrt(5 * sum of (difference/length)^2)
    %
    %   the Matern covariance with parameter 5/2, one length per numeric factor
    %   and one correlation rho per category.
    %
    %   [VALUES, SLOPE] = processKernel(...) also returns
    %   v * 5/3 * (1 + a) * exp(-a) * rho^(labels differ). Times the squared
    %   difference over the squared length it is the derivative of VALUES with
    %   respect to the logarithm of that length.
    %
    %   Reference:
    %       Rasmussen, C.E. and Williams, C.K.I. (2006). Gaussian Processes for
    %         Machine Learning. MIT Press, eq. 4.17.
    %
    %   See also processPairs, processObjective, processMoments
    a = sqrt(5*(pairs.Distance*exp(-2*theta(:, layout.Length)).'));
    decay = exp(-a).*exp(theta(:, layout.Output)).';
    if ~isempty(layout.Correlation)
        % log(rho) of rho = 1/(1 + exp(-t))
        logCorrelation = -log1p(exp(-theta(:, layout.Correlation)));
        decay = decay.*exp(pairs.Differs*logCorrelation.');
    end
    values = (1 + a + a.^2/3).*decay;
    if nargout > 1, slope = 5/3*(1 + a).*decay; end
end
