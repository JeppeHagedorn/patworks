classdef ArPLS < patworks.preprocessing.internal.ReweightedWhittaker
    %ArPLS - Remove baselines by asymmetrically reweighted penalized least squares
    %   OBJ = patworks.preprocessing.ArPLS(Name=Value) fits a smooth baseline
    %   under each spectrum with a Whittaker smoother whose weights follow a
    %   logistic function of the residual, estimated from the points below the
    %   baseline, then subtracts it (arPLS, Baek et al. 2015, Analyst). Use it
    %   for noisy spectra with curved backgrounds: it cuts less into noise than
    %   AsLS and AirPLS. Prefer PolynomialBaseline for gentle low-order drifts.
    %
    %   Options:
    %       Lambda                - baseline stiffness (default 1e4); larger = smoother
    %       Tolerance             - stop when the weights change by less than this
    %                               fraction (default 0.01)
    %       MaxIterations         - reweighting iterations per spectrum (default 100)
    %       MaxIterationsAfterWarmStart - accepted for compatibility; no effect
    %                               since 0.21 (there is no warm start)
    %       Solver                - "banded" (Cholesky, default) or "sparse" (LU)
    %       NJobs                 - workers over spectra: "auto" (default; a
    %                               thread pool only if Parallel Computing
    %                               Toolbox is installed), a count, or 1 = serial
    %
    %   Notes:
    %       Each spectrum gets its own baseline, from unit weights, so a
    %       corrected spectrum depends only on itself (row-wise; screening
    %       applies it once to all rows). Up to 0.20 transform started from
    %       the weights fitted on the first calibration spectrum.
    %       Lambda acts on variable position, not axis units.
    %
    %   Example:
    %       d = patworks.datasets.load("beer");
    %       cal = d.role("calibration");
    %       fitted = fit(patworks.preprocessing.ArPLS(Lambda=1e5), cal);
    %       patworks.plot.spectra(transform(fitted, cal));
    %
    %   See also AsLS, AirPLS, WhittakerFilter

    properties (SetAccess = private)
        Tolerance = 0.01
    end

    methods
        function obj = ArPLS(options)
            arguments
                options.Lambda (1,1) {mustBeNumeric, mustBeReal, mustBeFinite, mustBeNonnegative} = 1e4
                options.Tolerance (1,1) {mustBeNumeric, mustBeReal, mustBeFinite, mustBeNonnegative, mustBeLessThanOrEqual(options.Tolerance, 1)} = 0.01
                options.MaxIterations (1,1) {mustBeNumeric, mustBeReal, mustBeFinite, mustBeInteger, mustBePositive} = 100
                options.MaxIterationsAfterWarmStart (1,1) {mustBeNumeric, mustBeReal, mustBeFinite, mustBeInteger, mustBePositive} = 20
                options.Solver {mustBeTextScalar, mustBeMember(options.Solver, ["banded", "sparse"])} = "banded"
                options.NJobs {patworks.internal.mustBeParallelJobs} = "auto"
            end
            obj.Lambda = double(options.Lambda);
            obj.Tolerance = double(options.Tolerance);
            obj.MaxIterations = double(options.MaxIterations);
            obj.MaxIterationsAfterWarmStart = double(options.MaxIterationsAfterWarmStart);
            obj.Solver = string(options.Solver);
            obj.NJobs = options.NJobs;
        end
    end

    methods (Access = protected)
        function updater = weightUpdater(obj)
            ratioSq = obj.Tolerance^2;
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
