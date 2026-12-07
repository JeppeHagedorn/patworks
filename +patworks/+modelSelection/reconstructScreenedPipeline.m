function pipeline = reconstructScreenedPipeline(screeningResult, modelID)
    %reconstructScreenedPipeline - Rebuild the pipeline of any model in a screenPLS or screenPLSDA result
    %   PIPE = patworks.modelSelection.reconstructScreenedPipeline(RESULT, ID)
    %   returns the unfitted Pipeline (its preprocessing steps and PLS, or
    %   PLSDA for a screenPLSDA result, with the model's LV count) of row ID
    %   of RESULT.Models. The screens keep only the recipes, not thousands of
    %   pipeline objects. Use it to fit a model other than BestEstimator, for
    %   example MinRMSECVModelID or a simpler model from the sweet spot.
    %
    %   PIPE = reconstructScreenedPipeline(RESULT) rebuilds RESULT.BestModelID.
    %
    %   Inputs:
    %       RESULT - screenPLS or screenPLSDA result
    %       ID     - a ModelID (row of RESULT.Models; default RESULT.BestModelID)
    %
    %   Example:
    %       d = patworks.datasets.load("beer"); cal = d.role("calibration");
    %       sg = patworks.preprocessing.SavGol(Window=11, PolyOrder=2, Derivative=1);
    %       stages = {{[], patworks.preprocessing.SNV()}, {[], sg}};
    %       result = patworks.modelSelection.screenPLS(stages, 1:6, cal.X, cal.Y, Refit=false, NJobs=1);
    %       pipe = patworks.modelSelection.reconstructScreenedPipeline(result, result.MinRMSECVModelID);
    %       model = fit(pipe, cal);
    %       patworks.plot.predicted(model, cal, d.role("test"));
    %
    %   See also screenPLS, screenPLSDA, patworks.Pipeline, patworks.plot.screening

    arguments
        screeningResult (1,1) struct
        modelID double {mustBeScalarOrEmpty, mustBeInteger, mustBePositive, mustBeFinite} = []
    end
    if isempty(modelID)
        if ~isfield(screeningResult, 'BestModelID')
            error('patworks:modelSelection:InvalidModelID', ...
                'The result has no BestModelID; give the ModelID to rebuild.');
        end
        modelID = screeningResult.BestModelID;
    end

    if ~isfield(screeningResult, 'Models') || ~istable(screeningResult.Models) || ...
            modelID > height(screeningResult.Models)
        error('patworks:modelSelection:InvalidModelID', ...
            'ModelID (%d) is out of range for the supplied screening result.', modelID);
    end

    row = screeningResult.Models(modelID, :);
    pipeID = row.PipelineID;
    numComp = row.NumComponents;
    choices = screeningResult.ChoiceMatrix(pipeID, :);
    stageCells = screeningResult.StageCells;

    order = 1:numel(stageCells);
    if isfield(screeningResult, 'StageOrder') && ~isempty(screeningResult.StageOrder)
        order = screeningResult.StageOrder(pipeID, :);   % the order the steps were applied
    end
    steps = cell(1, 0);
    for s = order
        step = stageCells{s}{choices(s)};
        if ~isempty(step)
            steps{end + 1} = step; %#ok<AGROW>
        end
    end

    modelArgs = namedargs2cell(screeningResult.ModelOptions);
    if isfield(screeningResult, 'Task') && screeningResult.Task == "classification"
        steps{end + 1} = patworks.classification.PLSDA(modelArgs{:}, NumComponents=numComp);
    else
        steps{end + 1} = patworks.regression.PLS(modelArgs{:}, NumComponents=numComp);
    end
    pipeline = patworks.Pipeline(steps);
end
