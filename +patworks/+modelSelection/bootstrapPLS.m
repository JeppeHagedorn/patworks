function [results, model] = bootstrapPLS(template, X, Y, options)
    %bootstrapPLS - Bootstrap native PLS factors, coefficients, VIP, and JaB+ intervals
    %   [R, M] = bootstrapPLS(TEMPLATE, X, Y, NumBootstraps=B, Method="bca")
    %   refits native PLS (IKPLS, SIMPLS, DSPLS) or a Pipeline
    %   ending in it across case, group, moving-block, or wild residual draws,
    %   reporting pointwise/sup-t intervals plus OOB and QueryX JaB+ bounds.
    %
    %   See also bootstrapPCA, patworks.plotting.plotBootstrapCI

    arguments
        template
        X
        Y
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
        options.RandomState (1,1) {mustBeNumeric, mustBeReal, mustBeFinite, mustBeInteger, mustBeNonnegative, mustBeLessThanOrEqual(options.RandomState, 4294967295)} = 0
        options.NJobs {patworks.internal.mustBeParallelJobs} = "auto"
        options.Metadata (1,1) {mustBeA(options.Metadata, 'struct')} = struct()
        options.SampleMetadata (1,1) {mustBeA(options.SampleMetadata, 'struct')} = struct()
        options.MaxMemoryMB (1,1) {mustBeNumeric, mustBeReal, mustBeFinite, mustBePositive} = 512
        options.Quantities = ["loadings", "weights", "reg", "vip"]
    end
    options.ExtraComponents = 0;
    [results, model] = patworks.modelSelection.internal.runLatentBootstrap("pls", template, X, Y, options);
end
