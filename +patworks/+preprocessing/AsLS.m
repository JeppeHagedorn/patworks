classdef AsLS < patworks.preprocessing.internal.ReweightedWhittaker
    %AsLS - Remove a baseline by asymmetric least squares
    %   OBJ = AsLS(Lambda=L, Penalty=P, MaxIterations=N, MaxIterAfterWarmstart=M, ...)
    %   removes rowwise baselines assigning weight P in [0, 1] to nonnegative
    %   residuals and 1 - P to negative residuals (defaults L=1e4, P=0.01).
    %
    %   See also ArPLS, AirPLS

    properties (SetAccess = private)
        Penalty = 0.01
    end

    methods
        function obj = AsLS(options)
            arguments
                options.Lambda (1,1) {mustBeNumeric, mustBeReal, mustBeFinite, mustBeNonnegative} = 1e4
                options.Penalty (1,1) {mustBeNumeric, mustBeReal, mustBeFinite, mustBeNonnegative, mustBeLessThanOrEqual(options.Penalty, 1)} = 0.01
                options.MaxIterations (1,1) {mustBeNumeric, mustBeReal, mustBeFinite, mustBeInteger, mustBePositive} = 100
                options.MaxIterAfterWarmstart (1,1) {mustBeNumeric, mustBeReal, mustBeFinite, mustBeInteger, mustBePositive} = 20
                options.SolverType {mustBeTextScalar, mustBeMember(options.SolverType, ["banded", "sparse"])} = "banded"
                options.NJobs {patworks.internal.mustBeParallelJobs} = "auto"
            end
            obj.Lambda = double(options.Lambda);
            obj.Penalty = double(options.Penalty);
            obj.MaxIterations = double(options.MaxIterations);
            obj.MaxIterAfterWarmstart = double(options.MaxIterAfterWarmstart);
            obj.SolverType = string(options.SolverType);
            obj.NJobs = options.NJobs;
        end
    end

    methods (Access = protected)
        function updater = weightUpdater(obj)
            penalty = obj.Penalty;
            updater = @(spectrum, baseline, weights, ~) ...
                updateAsLS(spectrum, baseline, weights, penalty);
        end
    end
end

function [newWeights, converged] = updateAsLS(spectrum, baseline, weights, penalty)
    residual = spectrum - baseline;
    newWeights = repmat(penalty, size(weights));
    newWeights(residual < 0) = 1 - penalty;
    converged = isequal(newWeights, weights);
end
