function pipeline = reconstructScreenedPipeline(screeningResult, modelID)
    %reconstructScreenedPipeline - Materialize an unfitted Pipeline for any screened model
    %   PIPE = patworks.modelSelection.reconstructScreenedPipeline(RESULT, MODELID)
    %   reconstructs the exact unfitted patworks.Pipeline corresponding to
    %   MODELID from a screenPLS RESULT struct without storing 100,000 pipeline
    %   objects during screening.
    %
    %   See also screenPLS, patworks.Pipeline

    arguments
        screeningResult (1,1) struct
        modelID (1,1) double {mustBeInteger, mustBePositive, mustBeFinite}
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

    steps = cell(1, 0);
    for s = 1:numel(stageCells)
        step = stageCells{s}{choices(s)};
        if ~isempty(step)
            steps{end + 1} = step; %#ok<AGROW>
        end
    end

    modelArgs = namedargs2cell(screeningResult.ModelOptions);
    steps{end + 1} = patworks.regression.PLS(modelArgs{:}, NumComponents=numComp);
    pipeline = patworks.Pipeline(steps);
end
