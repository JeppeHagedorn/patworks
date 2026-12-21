function outcomes = crossValidateCandidates(templates, X, y, options)
    %crossValidateCandidates - crossValidate several candidates, sharing PLS component paths
    %   OUTCOMES = crossValidateCandidates(TEMPLATES, X, Y, Name=Value)
    %   takes a cell of templates (or of factories) and the options of
    %   patworks.modelSelection.crossValidate. OUTCOMES{k} is
    %   struct('CV', CV, 'Problem', ME, 'Seconds', T): CV is what
    %   crossValidate(TEMPLATES{k}, X, Y, Name=Value) returns and ME the
    %   error it would throw ([] when it passes), T the candidate's own time
    %   (a shared fit split evenly across its group). Candidates that are the
    %   same PLS, or Pipeline ending in a PLS, apart from NumComponents
    %   share one fit per fold at their largest count, with each count's
    %   predictions equal to those of its own fit (runCVFolds,
    %   componentPathTemplate). OUTCOMES is [] when the design is outside
    %   that route (no responses given, X with NaN, a parallel fold plan,
    %   ReturnModels, Scoring="model", ...); call crossValidate per
    %   candidate then. FoldFcn=F is called as F(FOLD, FOLDS) after each
    %   fold; when it returns true the run stops and OUTCOMES is [] (the
    %   Model window's progress and Cancel). ReissueEMWarnings=false (the
    %   searches without AllowNonconvergedEM) suppresses the per-fold
    %   MissingX="em" warning as crossValidateCore does; each CV carries
    %   EMConverged and EMConvergence as crossValidate's does. Templates (not factories) need
    %   at least two with the same key, else OUTCOMES is []. Used by
    %   gridSearch and patworks.app.Model.
    %
    %   See also patworks.modelSelection.crossValidate,
    %       patworks.modelSelection.gridSearch,
    %       patworks.modelSelection.internal.componentPathDispatch
    arguments
        templates cell {mustBeVector}
        X {patworks.internal.mustBeDataInput}
        y = []
        options.FoldIDs = []
        options.Splits = []
        options.Groups = []
        options.Scoring = "auto"
        options.Aggregation (1,1) string {mustBeMember(options.Aggregation, ["auto", "mean-fold", "pooled"])} = "auto"
        options.SampleWeights = []
        options.Metadata (1,1) {mustBeA(options.Metadata, 'struct')} = struct()
        options.SampleMetadata (1,1) {mustBeA(options.SampleMetadata, 'struct')} = struct()
        options.ReturnModels (1,1) {mustBeA(options.ReturnModels, 'logical')} = false
        options.ReturnIndices (1,1) {mustBeA(options.ReturnIndices, 'logical')} = true
        options.NJobs {patworks.internal.mustBeParallelJobs} = "auto"
        options.Seed (1,1) {mustBeNumeric, mustBeReal, mustBeFinite, mustBeInteger, mustBeNonnegative, mustBeLessThanOrEqual(options.Seed, 4294967295)} = 2300
        options.FoldFcn = []   % stop = FOLDFCN(FOLD, FOLDS) after each fold; true stops (OUTCOMES = [])
        options.ReissueEMWarnings (1,1) logical = true   % false: as evaluateCandidate when non-converged EM fails the candidate
    end
    outcomes = [];
    if numel(templates) < 2 || isempty(y) || options.ReturnModels || ...
            ~patworks.modelSelection.internal.componentPathDispatch()
        return
    end
    try
        % as crossValidate: Y is given, so the template is not consulted
        [X, y, options.Metadata, options.SampleMetadata] = ...
            patworks.modelSelection.internal.splitRowMetadata( ...
            X, y, options.Metadata, options.SampleMetadata, templates{1});
        if ~(isnumeric(X) && isreal(X) && ismatrix(X) && all(isfinite(X), 'all'))
            return
        end
        X = patworks.internal.matrix(X);
    catch
        return
    end
    outcomes = patworks.modelSelection.internal.runCVFolds(templates, X, y, options, []);
end
