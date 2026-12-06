classdef AsLS < patworks.preprocessing.internal.ReweightedWhittaker
    %AsLS - Remove baselines by asymmetric least squares
    %   OBJ = patworks.preprocessing.AsLS(Lambda=L, Penalty=P) fits a smooth
    %   Whittaker baseline under each spectrum, giving weight P to points above
    %   the baseline and 1 - P to points below it, and subtracts it (Eilers and
    %   Boelens 2005). A small P lets peaks rise above the baseline. Use it as
    %   a simple, predictable baseline removal; ArPLS and AirPLS choose the
    %   weights adaptively.
    %
    %   Options:
    %       Lambda                - baseline stiffness (default 1e4); larger = smoother
    %       Penalty               - weight of points above the baseline, 0 to 1
    %                               (default 0.01; typical 0.001 to 0.05)
    %       MaxIterations         - reweighting iterations during fit (default 100)
    %       MaxIterAfterWarmstart - iterations per spectrum in transform (default 20)
    %       SolverType            - "banded" (Cholesky, default) or "sparse" (LU)
    %       NJobs                 - workers over spectra: "auto" (default; a
    %                               thread pool only if Parallel Computing
    %                               Toolbox is installed), a count, or 1 = serial
    %
    %   Notes:
    %       Each spectrum gets its own baseline. Fit only stores starting
    %       weights from the first calibration spectrum to speed up transform.
    %       Lambda acts on variable position, not axis units.
    %
    %   Example:
    %       d = patworks.datasets.load("beer");
    %       cal = d.role("calibration");
    %       fitted = fit(patworks.preprocessing.AsLS(Lambda=1e5, Penalty=0.01), cal);
    %       patworks.plot.spectra(transform(fitted, cal));
    %
    %   See also ArPLS, AirPLS, WhittakerFilter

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
