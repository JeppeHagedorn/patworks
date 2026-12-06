function splits = recordedSplits(given, cv)
    %recordedSplits - The folds behind the cross-validated predictions, when recorded
    %   SPLITS = recordedSplits(GIVEN,CV) returns the struct array with
    %   TrainIndices and TestIndices that describes the folds: GIVEN (the
    %   Splits option of a report) when it is one, else the Splits field of
    %   the crossValidate result CV, else [] (not recorded).
    splits = [];
    fields = {'TrainIndices', 'TestIndices'};
    if isstruct(given) && ~isempty(given) && all(isfield(given, fields))
        splits = given;
    elseif isstruct(cv) && isscalar(cv) && isfield(cv, 'Splits') && isstruct(cv.Splits) && ...
            ~isempty(cv.Splits) && all(isfield(cv.Splits, fields))
        splits = cv.Splits;
    end
end
