function [results, model] = bootstrapPCA(template, X, options)
    %bootstrapPCA - Bootstrap confidence intervals for PCA loadings and scores
    %   [R, MODEL] = patworks.modelSelection.bootstrapPCA(TEMPLATE, X, NumBootstraps=B)
    %   refits the PCA model on B resampled sets of rows and returns confidence
    %   intervals for the loadings and scores (pointwise, and simultaneous
    %   bands that hold for all variables at once). MODEL is the PCA fitted on
    %   all rows. Use it to see which loading features are stable enough to
    %   interpret; use bootstrapPLS for regression models.
    %
    %   Inputs:
    %       TEMPLATE - unfitted patworks.decomposition.PCA, a Pipeline ending in
    %                  it, or a number of components k (then PCA(NumComponents=k))
    %       X        - spectra (rows = samples), or a SpectralData
    %
    %   Options:
    %       NumBootstraps   - resampled fits (default 500, at least 50)
    %       Confidence      - interval level (default 0.95)
    %       Method          - "bca" (default; needs the jackknife), "bc",
    %                         "percentile" or "basic"
    %       Resample        - "samples" (default), "groups" (whole groups) or
    %                         "moving-block" (consecutive rows, for time series)
    %       Groups          - group per row, for Resample="groups"
    %       BlockLength     - "moving-block": rows per block (default
    %                         round(n^(1/3)), at least 2)
    %       Quantities      - "loadings" and/or "scores" (default both)
    %       ExtraComponents - extra components fitted in each replicate so that
    %                         components that swap order can be matched (default 1)
    %       Alignment       - match each refit to the original: "correlation"
    %                         (default: sign flips), "procrustes" or "none"
    %       ProcrustesMode  - "both" (default), "scores" or "loadings"
    %       AllowReflection - allow reflections in Procrustes (default true)
    %       Jackknife       - "auto" (default: on up to 2000 units), "on" or "off";
    %                         without it "bca" falls back to "bc"
    %       KeepBootstraps  - keep every replicate (default false; memory)
    %       Seed            - seed of the mrg32k3a streams (default 0)
    %       MaxMemoryMB     - error before using more memory than this (default 512)
    %       Metadata, SampleMetadata - passed to the fits (Metadata=D.metadata()
    %                         also gives R.XAxis for plotting)
    %       NJobs           - "auto" (default), 1 for serial, or a worker count
    %
    %   Result:
    %       Loadings     - Original, Lower, Upper, SimultaneousLower/Upper, Mean,
    %                      StandardDeviation, Bias (variables by components)
    %       Scores       - the same per sample; ScoreGlobalLimits and
    %                      ScoreAsymptoticLimits are descriptive score ranges
    %       VarianceExplained, Method (as used), MethodFallback, NumValid,
    %       NumFailed, Jackknife, Diagnostics, XAxis, Execution, Time,
    %       Seconds (= Time.Total), Seed
    %
    %   Notes:
    %       Component signs and order are arbitrary; Alignment matches them
    %       before intervals are formed, but components with nearly equal
    %       variance may still mix. Resample whole groups when rows are
    %       replicates. See docs/UNCERTAINTY.md.
    %       RandomState= is a deprecated alias of Seed= (warns once per session).
    %
    %   Example:
    %       d = patworks.datasets.load("beer"); cal = d.role("calibration");
    %       result = patworks.modelSelection.bootstrapPCA(3, cal.X, NumBootstraps=100, ...
    %           Metadata=cal.metadata(), NJobs=1);
    %       patworks.plot.bootstrap(result, cal, Quantity="loadings");
    %
    %   See also bootstrapPLS, patworks.plot.bootstrap, patworks.decomposition.PCA

    arguments
        template
        X
        options.NumBootstraps (1,1) {mustBeNumeric, mustBeReal, mustBeFinite, mustBeInteger, mustBeGreaterThanOrEqual(options.NumBootstraps, 50)} = 500
        options.Confidence (1,1) {mustBeNumeric, mustBeReal, mustBeFinite, mustBeGreaterThan(options.Confidence, 0), mustBeLessThan(options.Confidence, 1)} = 0.95
        options.Method {mustBeTextScalar, mustBeMember(options.Method, ["bca", "bc", "percentile", "basic"])} = "bca"
        options.Resample {mustBeTextScalar, mustBeMember(options.Resample, ["samples", "groups", "moving-block"])} = "samples"
        options.Groups = []
        options.BlockLength = []
        options.Alignment {mustBeTextScalar, mustBeMember(options.Alignment, ["correlation", "procrustes", "none"])} = "correlation"
        options.ProcrustesMode {mustBeTextScalar, mustBeMember(options.ProcrustesMode, ["scores", "loadings", "both"])} = "both"
        options.AllowReflection (1,1) {mustBeA(options.AllowReflection, 'logical')} = true
        options.KeepBootstraps (1,1) {mustBeA(options.KeepBootstraps, 'logical')} = false
        options.Jackknife {mustBeTextScalar, mustBeMember(options.Jackknife, ["on", "off", "auto"])} = "auto"
        options.Seed (1,1) {mustBeNumeric, mustBeReal, mustBeFinite, mustBeInteger, mustBeNonnegative, mustBeLessThanOrEqual(options.Seed, 4294967295)} = 0
        options.RandomState (1,1) {mustBeNumeric, mustBeReal, mustBeFinite, mustBeInteger, mustBeNonnegative, mustBeLessThanOrEqual(options.RandomState, 4294967295)}   % deprecated alias of Seed
        options.NJobs {patworks.internal.mustBeParallelJobs} = "auto"
        options.Metadata (1,1) {mustBeA(options.Metadata, 'struct')} = struct()
        options.SampleMetadata (1,1) {mustBeA(options.SampleMetadata, 'struct')} = struct()
        options.MaxMemoryMB (1,1) {mustBeNumeric, mustBeReal, mustBeFinite, mustBePositive} = 512
        options.ExtraComponents (1,1) {mustBeNumeric, mustBeReal, mustBeFinite, mustBeInteger, mustBeNonnegative} = 1
        options.Quantities {mustBeText, mustBeMember(options.Quantities, ["loadings", "scores"])} = ["loadings", "scores"]
    end
    options = patworks.internal.deprecatedOption(options, "RandomState", "Seed", "patworks.modelSelection.bootstrapPCA", 0);
    [X, ~, options.Metadata, options.SampleMetadata] = ...
        patworks.modelSelection.internal.splitRowMetadata( ...
        X, [], options.Metadata, options.SampleMetadata);
    [results, model] = patworks.modelSelection.internal.runLatentBootstrap("pca", template, X, [], options);
end
