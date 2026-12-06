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
    %       MaxIterations         - reweighting iterations during fit (default 100)
    %       MaxIterationsAfterWarmStart - iterations per spectrum in transform (default 20)
    %       Solver                - "banded" (Cholesky, default) or "sparse" (LU)
    %       NJobs                 - workers over spectra: "auto" (default; a
    %                               thread pool only if Parallel Computing
    %                               Toolbox is installed), a count, or 1 = serial
    %
    %   Notes:
    %       Each spectrum gets its own baseline. Fit only stores starting
    %       weights from the first calibration spectrum to speed up transform.
    %       Lambda acts on variable position, not axis units.
    %       SolverType and MaxIterAfterWarmstart (options and properties) are deprecated aliases of Solver and MaxIterationsAfterWarmStart.
    %       Ratio (option and property) is a deprecated alias of Tolerance.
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
                options.Ratio (1,1) {mustBeNumeric, mustBeReal, mustBeFinite, mustBeNonnegative, mustBeLessThanOrEqual(options.Ratio, 1)}   % deprecated alias of Tolerance
                options.MaxIterations (1,1) {mustBeNumeric, mustBeReal, mustBeFinite, mustBeInteger, mustBePositive} = 100
                options.MaxIterationsAfterWarmStart (1,1) {mustBeNumeric, mustBeReal, mustBeFinite, mustBeInteger, mustBePositive} = 20
                options.MaxIterAfterWarmstart (1,1) {mustBeNumeric, mustBeReal, mustBeFinite, mustBeInteger, mustBePositive}   % deprecated alias of MaxIterationsAfterWarmStart
                options.Solver {mustBeTextScalar, mustBeMember(options.Solver, ["banded", "sparse"])} = "banded"
                options.SolverType {mustBeTextScalar, mustBeMember(options.SolverType, ["banded", "sparse"])}   % deprecated alias of Solver
                options.NJobs {patworks.internal.mustBeParallelJobs} = "auto"
            end
            options = patworks.internal.deprecatedOption(options, "Ratio", "Tolerance", "patworks.preprocessing.ArPLS", 0.01);
            options = patworks.internal.deprecatedOption(options, "MaxIterAfterWarmstart", "MaxIterationsAfterWarmStart", "patworks.preprocessing.ArPLS", 20);
            options = patworks.internal.deprecatedOption(options, "SolverType", "Solver", "patworks.preprocessing.ArPLS", "banded");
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

    properties (Dependent, Hidden, SetAccess = private)
        Ratio % deprecated: use Tolerance
    end

    methods
        function value = get.Ratio(obj)
            value = obj.Tolerance;
        end

        function obj = set.Ratio(obj, value)
            % Lets objects saved before the rename load their value.
            obj.Tolerance = value;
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
