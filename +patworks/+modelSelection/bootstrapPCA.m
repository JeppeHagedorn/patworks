function [results, model] = bootstrapPCA(template, X, options)
    %bootstrapPCA - Bootstrap native PCA loadings, scores, and simultaneous sup-t bands
    %   [R, M] = bootstrapPCA(TEMPLATE, X, NumBootstraps=B, Method="bca")
    %   refits an unfitted native PCA or Pipeline ending in PCA across
    %   deterministic mrg32k3a substreams ("samples", "groups", or "moving-block").
    %
    %   See also bootstrapPLS, patworks.plotting.plotBootstrapCI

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
        options.RandomState (1,1) {mustBeNumeric, mustBeReal, mustBeFinite, mustBeInteger, mustBeNonnegative, mustBeLessThanOrEqual(options.RandomState, 4294967295)} = 0
        options.NJobs {patworks.internal.mustBeParallelJobs} = "auto"
        options.Metadata (1,1) {mustBeA(options.Metadata, 'struct')} = struct()
        options.SampleMetadata (1,1) {mustBeA(options.SampleMetadata, 'struct')} = struct()
        options.MaxMemoryMB (1,1) {mustBeNumeric, mustBeReal, mustBeFinite, mustBePositive} = 512
        options.ExtraComponents (1,1) {mustBeNumeric, mustBeReal, mustBeFinite, mustBeInteger, mustBeNonnegative} = 1
        options.Quantities = ["loadings", "scores"]
    end
    [results, model] = patworks.modelSelection.internal.runLatentBootstrap("pca", template, X, [], options);
end
