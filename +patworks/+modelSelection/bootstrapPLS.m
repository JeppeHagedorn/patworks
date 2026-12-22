function [results, model] = bootstrapPLS(template, X, Y, options)
    %bootstrapPLS - Bootstrap confidence intervals for PLS coefficients, VIP and loadings
    %   [R, MODEL] = patworks.modelSelection.bootstrapPLS(TEMPLATE, X, Y, NumBootstraps=B)
    %   refits the PLS model on B resampled calibration sets and returns
    %   confidence intervals for the regression coefficients, VIP, X loadings
    %   and weights (pointwise, and simultaneous bands that hold for all
    %   variables at once), plus out-of-bag prediction intervals. MODEL is the
    %   model fitted on all rows. Use it to judge which variables matter
    %   beyond resampling noise and how uncertain the model is; use
    %   patworks.regression.SplitConformalRegressor for prediction intervals
    %   with guaranteed coverage.
    %
    %   Inputs:
    %       TEMPLATE - unfitted PLS, a Pipeline ending in PLS, or a number of LVs
    %                  (then PLS(NumComponents=k, Scale=false))
    %       X, Y     - calibration spectra (rows = samples) and responses; X may be
    %                  a SpectralData (Y optional; SampleIDs sliced per resample)
    %
    %   Options:
    %       NumBootstraps - resampled fits (default 500, at least 50)
    %       Confidence    - interval level (default 0.95)
    %       Method        - "bca" (default; bias-corrected and accelerated, needs
    %                       the jackknife), "bc", "percentile" or "basic"
    %       Resample      - "samples" (default), "groups" (whole groups),
    %                       "moving-block" (blocks of consecutive rows, for time
    %                       series), "wild-rademacher" or "wild-mammen" (residual
    %                       bootstrap)
    %       Groups        - group per row, for "groups" or wild resampling
    %       BlockLength   - "moving-block": rows per block (default
    %                       round(n^(1/3)), at least 2 and at most n-1)
    %       QueryX        - new spectra; adds jackknife+-after-bootstrap prediction
    %                       intervals in R.QueryPrediction
    %       QueryMetadata - metadata passed when predicting QueryX
    %       Quantities    - which to bootstrap: "loadings", "weights", "reg"
    %                       (coefficients), "vip" (default all four)
    %       Alignment     - match each refit's latent vectors to the original:
    %                       "correlation" (default: sign flips), "procrustes" or "none"
    %       ProcrustesMode - "both" (default), "scores" or "loadings"
    %       AllowReflection - "procrustes" only. true (default): one orthogonal
    %                       Procrustes Q, which may include a reflection.
    %                       false: each replicate component is first matched
    %                       to the original by signed correlation (order and
    %                       sign flips are always resolved, so the overall Q
    %                       can still reverse a component, and
    %                       Diagnostics.Reflection can be true), then only a
    %                       proper rotation (det +1, RotationDeterminant) is
    %                       applied to what remains
    %       Jackknife     - "auto" (default: on when there are at most 2000 units),
    %                       "on" or "off"; without it "bca" falls back to "bc"
    %       KeepBootstraps - keep every replicate (default false; memory)
    %       Seed          - seed of the mrg32k3a streams (default 0)
    %       MaxMemoryMB   - error before using more memory than this (default 512)
    %       Metadata, SampleMetadata - passed to the fits (e.g. Metadata=D.metadata()
    %                       also gives R.XAxis for plotting)
    %       NJobs         - "auto" (default), 1 for serial, or a worker count
    %       (ExtraComponents is fixed at 0 for PLS; see bootstrapPCA.)
    %
    %   Result:
    %       RegressionCoefficients, VIP, Loadings, Weights - one block each with
    %                       Original, Lower, Upper, SimultaneousLower/Upper, Mean,
    %                       StandardDeviation, Bias
    %                       VIP has one column per response: VIP_jk =
    %                       sqrt(p*sum_a SSY_ak w_ja^2 / sum_a SSY_ak), with
    %                       SSY_ak = q_ak^2 t_a't_a and w_a the NIPALS weights
    %                       (XWeights) (Wold, Johansson & Cocchi 1993; Chong
    %                       & Jun 2005, the single-response form). For one
    %                       response it is VIPSelector's VIP; for several,
    %                       VIPSelector pools the responses (sum_k SSY_ak)
    %                       into one VIP per variable, which is none of
    %                       these columns.
    %       OOBPrediction - out-of-bag Mean, Median, Lower, Upper and RMSE per sample
    %                       (also as OutOfBagPredictions)
    %       QueryPrediction - Nominal, Lower, Upper for QueryX
    %                       (jackknife+-after-bootstrap, Kim, Xu & Barber
    %                       2020; -Inf and +Inf when (1-Confidence)*(n+1) < 1,
    %                       n the samples with an out-of-bag prediction; the
    %                       paper's coverage guarantee assumes a random
    %                       number of draws, here NumBootstraps is fixed)
    %       Method        - method actually used (MethodFallback says why it changed)
    %       NumValid, NumFailed, Jackknife, Diagnostics, XAxis, Execution, Time,
    %       Seconds (= Time.Total), Seed
    %
    %   Notes:
    %       A numeric TEMPLATE gives an unscaled PLS (Scale=false), matching
    %       PLS()'s default. Resample whole specimens or batches (Groups) when
    %       rows are replicates. Pointwise intervals are not simultaneous: across
    %       hundreds of variables some exclude zero by chance; use the
    %       simultaneous bands for that question. All intervals are
    %       approximate: with few samples they cover somewhat less often than
    %       Confidence, and more draws cannot replace more samples.
    %       See docs/UNCERTAINTY.md.
    %       With one response, a plain PLS and no Scores (or Procrustes on
    %       scores), all replicates are solved in one batched PLS1 run
    %       (serial; equal to refits to round-off; docs/PERFORMANCE.md).
    %
    %   Example:
    %       d = patworks.datasets.load("beer"); cal = d.role("calibration");
    %       result = patworks.modelSelection.bootstrapPLS(4, cal.X, cal.Y, NumBootstraps=100, ...
    %           Metadata=cal.metadata(), NJobs=1);
    %       patworks.plot.bootstrap(result, cal, Quantity="coefficients");
    %
    %   See also bootstrapPCA, patworks.plot.bootstrap,
    %       patworks.regression.SplitConformalRegressor, patworks.regression.PLS

    arguments
        template
        X
        Y = []
        options.NumBootstraps (1,1) {mustBeNumeric, mustBeReal, mustBeFinite, mustBeInteger, mustBeGreaterThanOrEqual(options.NumBootstraps, 50)} = 500
        options.Confidence (1,1) {mustBeNumeric, mustBeReal, mustBeFinite, mustBeGreaterThan(options.Confidence, 0), mustBeLessThan(options.Confidence, 1)} = 0.95
        options.Method {mustBeTextScalar, mustBeMember(options.Method, ["bca", "bc", "percentile", "basic"])} = "bca"
        options.Resample {mustBeTextScalar, mustBeMember(options.Resample, ["samples", "groups", "moving-block", "wild-rademacher", "wild-mammen"])} = "samples"
        options.Groups = []
        options.BlockLength = []
        options.QueryX = []
        options.QueryMetadata (1,1) {mustBeA(options.QueryMetadata, 'struct')} = struct()
        options.Alignment {mustBeTextScalar, mustBeMember(options.Alignment, ["correlation", "procrustes", "none"])} = "correlation"
        options.ProcrustesMode {mustBeTextScalar, mustBeMember(options.ProcrustesMode, ["scores", "loadings", "both"])} = "both"
        options.AllowReflection (1,1) {mustBeA(options.AllowReflection, 'logical')} = true
        options.KeepBootstraps (1,1) {mustBeA(options.KeepBootstraps, 'logical')} = false
        options.Jackknife {mustBeTextScalar, mustBeMember(options.Jackknife, ["on", "off", "auto"])} = "auto"
        options.Seed (1,1) {mustBeNumeric, mustBeReal, mustBeFinite, mustBeInteger, mustBeNonnegative, mustBeLessThanOrEqual(options.Seed, 4294967295)} = 0
        options.NJobs {patworks.internal.mustBeParallelJobs} = "auto"
        options.Metadata (1,1) {mustBeA(options.Metadata, 'struct')} = struct()
        options.SampleMetadata (1,1) {mustBeA(options.SampleMetadata, 'struct')} = struct()
        options.MaxMemoryMB (1,1) {mustBeNumeric, mustBeReal, mustBeFinite, mustBePositive} = 512
        options.Quantities {mustBeText} = ["loadings", "weights", "reg", "vip"]
    end
    options.ExtraComponents = 0;
    [X, Y, options.Metadata, options.SampleMetadata] = ...
        patworks.modelSelection.internal.splitRowMetadata( ...
        X, Y, options.Metadata, options.SampleMetadata);
    [results, model] = patworks.modelSelection.internal.runLatentBootstrap("pls", template, X, Y, options);
end
