classdef AirPLS < patworks.preprocessing.internal.ReweightedWhittaker
    %AirPLS - Remove baselines by adaptive penalized least squares
    %   OBJ = AirPLS(Lambda=L, MaxIterations=N, MaxIterAfterWarmstart=M, ...)
    %   removes rowwise baselines with adaptive exponential reweighting on
    %   negative residuals (defaults L=1e4, N=100, M=20, SolverType="banded").
    %
    %   See also ArPLS, AsLS, WhittakerFilter

    methods
        function obj = AirPLS(options)
            arguments
                options.Lambda (1,1) {mustBeNumeric, mustBeReal, mustBeFinite, mustBeNonnegative} = 1e4
                options.MaxIterations (1,1) {mustBeNumeric, mustBeReal, mustBeFinite, mustBeInteger, mustBePositive} = 100
                options.MaxIterAfterWarmstart (1,1) {mustBeNumeric, mustBeReal, mustBeFinite, mustBeInteger, mustBePositive} = 20
                options.SolverType {mustBeTextScalar, mustBeMember(options.SolverType, ["banded", "sparse"])} = "banded"
                options.NJobs {patworks.internal.mustBeParallelJobs} = "auto"
            end
            obj.Lambda = double(options.Lambda);
            obj.MaxIterations = double(options.MaxIterations);
            obj.MaxIterAfterWarmstart = double(options.MaxIterAfterWarmstart);
            obj.SolverType = string(options.SolverType);
            obj.NJobs = options.NJobs;
        end
    end

    methods (Access = protected)
        function updater = weightUpdater(~)
            updater = @updateAirPLS;
        end
    end
end

function [weights, converged] = updateAirPLS(spectrum, baseline, weights, iteration)
    residual = spectrum - baseline;
    if all(residual == 0)
        converged = true;
        return
    end
    negative = residual < 0;
    negativeResidual = residual .* negative;
    negativeSum = -sum(negativeResidual);
    if negativeSum < 0.001 * sum(abs(spectrum))
        converged = true;
        return
    end
    newWeights = zeros(size(weights));
    if negativeSum > 0
        newWeights(negative) = exp(iteration * (-negativeResidual(negative)) / negativeSum);
        newWeights(1) = exp(iteration * (-min(negativeResidual)) / negativeSum);
        newWeights(end) = newWeights(1);
    end
    weights = newWeights;
    converged = false;
end
