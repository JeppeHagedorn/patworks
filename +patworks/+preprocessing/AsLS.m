classdef AsLS < patworks.preprocessing.internal.ReweightedWhittaker
    %AsLS - Remove baselines by asymmetric least squares
    %   OBJ = patworks.preprocessing.AsLS(Lambda=L, Asymmetry=P) fits a smooth
    %   Whittaker baseline under each spectrum, giving weight P to points above
    %   the baseline and 1 - P to points below it, and subtracts it (Eilers and
    %   Boelens 2005). A small P lets peaks rise above the baseline. Use it as
    %   a simple, predictable baseline removal; ArPLS and AirPLS choose the
    %   weights adaptively.
    %
    %   Options:
    %       Lambda                - baseline stiffness (default 1e4); larger = smoother
    %       Asymmetry             - weight of points above the baseline, 0 to 1
    %                               (default 0.01; typical 0.001 to 0.05)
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
    %       Penalty (option and property) is a deprecated alias of Asymmetry: it is the asymmetry weight p, not a penalty.
    %
    %   Example:
    %       d = patworks.datasets.load("beer");
    %       cal = d.role("calibration");
    %       fitted = fit(patworks.preprocessing.AsLS(Lambda=1e5, Asymmetry=0.01), cal);
    %       patworks.plot.spectra(transform(fitted, cal));
    %
    %   See also ArPLS, AirPLS, WhittakerFilter

    properties (SetAccess = private)
        Asymmetry = 0.01
    end

    methods
        function obj = AsLS(options)
            arguments
                options.Lambda (1,1) {mustBeNumeric, mustBeReal, mustBeFinite, mustBeNonnegative} = 1e4
                options.Asymmetry (1,1) {mustBeNumeric, mustBeReal, mustBeFinite, mustBeNonnegative, mustBeLessThanOrEqual(options.Asymmetry, 1)} = 0.01
                options.Penalty (1,1) {mustBeNumeric, mustBeReal, mustBeFinite, mustBeNonnegative, mustBeLessThanOrEqual(options.Penalty, 1)}   % deprecated alias of Asymmetry
                options.MaxIterations (1,1) {mustBeNumeric, mustBeReal, mustBeFinite, mustBeInteger, mustBePositive} = 100
                options.MaxIterationsAfterWarmStart (1,1) {mustBeNumeric, mustBeReal, mustBeFinite, mustBeInteger, mustBePositive} = 20
                options.MaxIterAfterWarmstart (1,1) {mustBeNumeric, mustBeReal, mustBeFinite, mustBeInteger, mustBePositive}   % deprecated alias of MaxIterationsAfterWarmStart
                options.Solver {mustBeTextScalar, mustBeMember(options.Solver, ["banded", "sparse"])} = "banded"
                options.SolverType {mustBeTextScalar, mustBeMember(options.SolverType, ["banded", "sparse"])}   % deprecated alias of Solver
                options.NJobs {patworks.internal.mustBeParallelJobs} = "auto"
            end
            options = patworks.internal.deprecatedOption(options, "Penalty", "Asymmetry", "patworks.preprocessing.AsLS", 0.01);
            options = patworks.internal.deprecatedOption(options, "MaxIterAfterWarmstart", "MaxIterationsAfterWarmStart", "patworks.preprocessing.AsLS", 20);
            options = patworks.internal.deprecatedOption(options, "SolverType", "Solver", "patworks.preprocessing.AsLS", "banded");
            obj.Lambda = double(options.Lambda);
            obj.Asymmetry = double(options.Asymmetry);
            obj.MaxIterations = double(options.MaxIterations);
            obj.MaxIterationsAfterWarmStart = double(options.MaxIterationsAfterWarmStart);
            obj.Solver = string(options.Solver);
            obj.NJobs = options.NJobs;
        end
    end

    methods (Access = protected)
        function updater = weightUpdater(obj)
            penalty = obj.Asymmetry;
            updater = @(spectrum, baseline, weights, ~) ...
                updateAsLS(spectrum, baseline, weights, penalty);
        end
    end

    properties (Dependent, Hidden, SetAccess = private)
        Penalty % deprecated: use Asymmetry
    end

    methods
        function value = get.Penalty(obj)
            value = obj.Asymmetry;
        end

        function obj = set.Penalty(obj, value)
            % Lets objects saved before the rename load their value.
            obj.Asymmetry = value;
        end
    end
end

function [newWeights, converged] = updateAsLS(spectrum, baseline, weights, penalty)
    residual = spectrum - baseline;
    newWeights = repmat(penalty, size(weights));
    newWeights(residual < 0) = 1 - penalty;
    converged = isequal(newWeights, weights);
end
