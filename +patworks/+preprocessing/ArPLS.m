classdef ArPLS < patworks.preprocessing.internal.ReweightedWhittaker
    %ArPLS - Remove a baseline by asymmetrically reweighted least squares
    %   OBJ = ArPLS(Lambda=L, Ratio=R, MaxIterations=N, MaxIterAfterWarmstart=M, ...)
    %   removes rowwise baselines using logistic residual weights converged
    %   to relative threshold R in [0, 1] (defaults L=1e4, R=0.01, N=100, M=20).
    %
    %   See also AsLS, AirPLS

    properties (SetAccess = private)
        Ratio = 0.01
    end

    methods
        function obj = ArPLS(options)
            arguments
                options.Lambda (1,1) {mustBeNumeric, mustBeReal, mustBeFinite, mustBeNonnegative} = 1e4
                options.Ratio (1,1) {mustBeNumeric, mustBeReal, mustBeFinite, mustBeNonnegative, mustBeLessThanOrEqual(options.Ratio, 1)} = 0.01
                options.MaxIterations (1,1) {mustBeNumeric, mustBeReal, mustBeFinite, mustBeInteger, mustBePositive} = 100
                options.MaxIterAfterWarmstart (1,1) {mustBeNumeric, mustBeReal, mustBeFinite, mustBeInteger, mustBePositive} = 20
                options.SolverType {mustBeTextScalar, mustBeMember(options.SolverType, ["banded", "sparse"])} = "banded"
                options.NJobs {patworks.internal.mustBeParallelJobs} = "auto"
            end
            obj.Lambda = double(options.Lambda);
            obj.Ratio = double(options.Ratio);
            obj.MaxIterations = double(options.MaxIterations);
            obj.MaxIterAfterWarmstart = double(options.MaxIterAfterWarmstart);
            obj.SolverType = string(options.SolverType);
            obj.NJobs = options.NJobs;
        end
    end

    methods (Access = protected)
        function updater = weightUpdater(obj)
            ratioSq = obj.Ratio^2;
            updater = @(spectrum, baseline, weights, ~) ...
                updateArPLS(spectrum, baseline, weights, ratioSq);
        end
    end
end

function [weights, converged] = updateArPLS(spectrum, baseline, weights, ratioSq)
    residual = spectrum - baseline;
    negativeResidual = residual(residual < 0);
    if isempty(negativeResidual)
        converged = true;
        return
    end
    negativeMean = mean(negativeResidual);
    negativeSpread = std(negativeResidual, 1);
    if negativeSpread == 0
        converged = true;
        return
    end
    exponent = 2 * (residual - (2 * negativeSpread - negativeMean)) / negativeSpread;
    exponent = min(max(exponent, -709), 709);
    newWeights = 1 ./ (1 + exp(exponent));
    difference = weights - newWeights;
    converged = (difference * difference.') < ratioSq * (weights * weights.');
    weights = newWeights;
end
