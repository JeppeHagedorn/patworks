function [canonical, count] = componentPathTemplate(model)
    %componentPathTemplate - Key of a model that a shared PLS component path reproduces
    %   [KEY, A] = componentPathTemplate(MODEL) returns MODEL with the
    %   NumComponents of its PLS set to 1 (KEY) and that count (A) when
    %   MODEL is one the shared path of crossValidate candidates reproduces
    %   exactly; KEY = [] and A = NaN otherwise. Two candidates whose KEYs
    %   are isequal differ only in A: in each fold one fit with the largest
    %   A gives every candidate's prediction (PLS.predictComponentCounts).
    %
    %   Compatibility rule (all must hold, otherwise the candidate is
    %   cross-validated by its own fit, as crossValidate does):
    %     - MODEL is an unfitted patworks.regression.PLS, or a
    %       patworks.Pipeline whose last step is one (the class itself, not
    %       a subclass or a nested Pipeline); earlier steps are kept as they
    %       are and fitted on each training fold, as in the Pipeline's fit;
    %     - Algorithm 1 or 2 (IKPLS: the coefficients of A components are
    %       the first A steps of the recurrence whatever NumComponents is),
    %       DType "double" and MissingX "error";
    %     - the PLS (and the Pipeline) equals the one its constructor builds
    %       from its own settings (steps), so those are its whole state.
    %   The caller adds the design-level rules (runCVFolds: complete numeric
    %   X and Y, serial folds, no ReturnModels, no "model" scoring, a
    %   factory that leaves the random stream untouched).
    %
    %   See also patworks.modelSelection.internal.runCVFolds,
    %       patworks.modelSelection.internal.crossValidateCandidates
    canonical = [];
    count = NaN;
    final = model;
    prefix = {};
    if strcmp(class(model), 'patworks.Pipeline')
        final = model.Steps{end};
        prefix = model.Steps(1:end-1);
    end
    if ~strcmp(class(final), 'patworks.regression.PLS') || final.IsFitted || ...
            ~isnumeric(final.Algorithm) || final.DType ~= "double" || final.MissingX ~= "error"
        return
    end
    build = @(a) patworks.regression.PLS(NumComponents=a, Scale=final.Scale, ...
        Algorithm=final.Algorithm, DType=final.DType, MissingY=final.MissingY, ...
        StoreCovariance=final.StoreCovariance, MissingX=final.MissingX, ...
        MaxIterations=final.MaxIterations, Tolerance=final.Tolerance);
    if ~isequal(build(final.NumComponents), final)
        return
    end
    count = double(final.NumComponents);
    canonical = build(1);
    if strcmp(class(model), 'patworks.Pipeline')
        if ~isequal(patworks.Pipeline(model.Steps), model)
            canonical = [];
            count = NaN;
            return
        end
        canonical = patworks.Pipeline([prefix, {canonical}]);
    end
end
