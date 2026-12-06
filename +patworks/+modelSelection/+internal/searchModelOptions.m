function modelOptions = searchModelOptions(modelOptions)
    %searchModelOptions - PLS options a search builds with (Scale=false unless set)
    %   OPTS = searchModelOptions(OPTS) adds Scale=false when OPTS has no
    %   Scale field, so plsPathSearch, plsdaPathSearch, intervalPLSSearch and
    %   multiIntervalPLSSearch match screenPLS and bootstrapPLS: the search
    %   models do not autoscale unless ModelOptions=struct('Scale', true) is
    %   given. A directly constructed PLS keeps its own default (Scale=true).
    %
    %   See also patworks.modelSelection.plsPathSearch
    if ~any(strcmpi(fieldnames(modelOptions), 'Scale'))
        modelOptions.Scale = false;
    end
end
