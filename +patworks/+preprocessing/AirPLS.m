classdef AirPLS < patworks.preprocessing.internal.ReweightedWhittaker
    %AirPLS - Remove curved baselines by adaptive iteratively reweighted least squares
    %   OBJ = patworks.preprocessing.AirPLS(Name=Value) fits a smooth baseline
    %   under each spectrum with a Whittaker smoother whose weights are updated
    %   from the points that fall below it, then subtracts the baseline
    %   (airPLS, Zhang et al. 2010, Analyst). Use it for curved backgrounds
    %   such as fluorescence without choosing anchor points; prefer ArPLS when
    %   noise makes AirPLS cut into peaks, AsLS for a fixed asymmetry, and
    %   PolynomialBaseline for gentle low-order drifts.
    %
    %   Options:
    %       Lambda                - baseline stiffness (default 1e4); larger = smoother
    %       MaxIterations         - reweighting iterations per spectrum (default 100)
    %       MaxIterationsAfterWarmStart - accepted and ignored (default 20);
    %                               there is no warm start
    %       Solver                - "banded" (Cholesky, default) or "sparse" (LU)
    %       NJobs                 - workers over spectra: "auto" (default; a
    %                               thread pool only if Parallel Computing
    %                               Toolbox is installed), a count, or 1 = serial
    %
    %   Notes:
    %       Each spectrum gets its own baseline, from unit weights, so a
    %       corrected spectrum depends only on itself (row-wise; screening
    %       applies it once to all rows).
    %       Weights follow Zhang et al. (2010): points above the baseline get
    %       0, points below it exp(t*|d|/sum|d_neg|), the two end points the
    %       largest of these, and iteration stops when sum|d_neg| falls
    %       below 0.001*sum|x|. Unlike the paper, t counts from 0 (as in
    %       chemotools), so the first reweighting gives every point below
    %       the baseline weight 1 and the paper's t = 1 weights come one
    %       pass later.
    %       Lambda acts on variable position, not axis units.
    %
    %   Example:
    %       d = patworks.datasets.load("beer");
    %       cal = d.role("calibration");
    %       fitted = fit(patworks.preprocessing.AirPLS(), cal);
    %       patworks.plot.spectra(transform(fitted, cal));
    %
    %   See also ArPLS, AsLS, WhittakerFilter, PolynomialBaseline

    methods
        function obj = AirPLS(options)
            arguments
                options.Lambda (1,1) {mustBeNumeric, mustBeReal, mustBeFinite, mustBeNonnegative} = 1e4
                options.MaxIterations (1,1) {mustBeNumeric, mustBeReal, mustBeFinite, mustBeInteger, mustBePositive} = 100
                options.MaxIterationsAfterWarmStart (1,1) {mustBeNumeric, mustBeReal, mustBeFinite, mustBeInteger, mustBePositive} = 20
                options.Solver {mustBeTextScalar, mustBeMember(options.Solver, ["banded", "sparse"])} = "banded"
                options.NJobs {patworks.internal.mustBeParallelJobs} = "auto"
            end
            obj.Lambda = double(options.Lambda);
            obj.MaxIterations = double(options.MaxIterations);
            obj.MaxIterationsAfterWarmStart = double(options.MaxIterationsAfterWarmStart);
            obj.Solver = string(options.Solver);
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
