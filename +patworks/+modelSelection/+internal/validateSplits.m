function [splits, coverage] = validateSplits(splits, sampleCount)
    %validateSplits - Normalize explicit training and validation row indices
    %   SPLITS = validateSplits(SPLITS,N) validates a nonempty vector of
    %   structures with TrainIndices and TestIndices fields. Each field
    %   contains distinct, finite integer row indices in 1:N, or a logical
    %   mask with N elements. Outputs contain numeric column indices.
    %
    %   [SPLITS,COVERAGE] = validateSplits(...) also returns an N-by-1
    %   vector counting validation appearances. Partial and repeated
    %   coverage are allowed; training and validation must not overlap
    %   within a split. Additional structure fields are preserved.
    %
    %   See also patworks.modelSelection.makeSplits,
    %       patworks.modelSelection.crossValidate
    arguments
        splits {mustBeA(splits,'struct')}
        sampleCount (1,1) {mustBeNumeric,mustBeReal,mustBeFinite,mustBeInteger,mustBeGreaterThanOrEqual(sampleCount,2)}
    end
    if isempty(splits) || ~isvector(splits) || ...
            ~all(isfield(splits,{'TrainIndices','TestIndices'}))
        error('patworks:modelSelection:InvalidSplits', ...
            'Splits must be a nonempty structure vector with TrainIndices and TestIndices.');
    end
    splits = reshape(splits,1,[]);
    coverage = zeros(double(sampleCount),1);
    for splitIndex = 1:numel(splits)
        train = indices(splits(splitIndex).TrainIndices,sampleCount);
        test = indices(splits(splitIndex).TestIndices,sampleCount);
        if any(ismember(train,test))
            error('patworks:modelSelection:InvalidSplits', ...
                'Training and validation indices must not overlap within a split.');
        end
        splits(splitIndex).TrainIndices = train;
        splits(splitIndex).TestIndices = test;
        if isfield(splits,'GapIndices')
            gap = indices(splits(splitIndex).GapIndices,sampleCount,true);
            if any(ismember(gap,[train;test]))
                error('patworks:modelSelection:InvalidSplits','Gap rows overlap training or test rows.');
            end
            splits(splitIndex).GapIndices = gap;
        end
        coverage(test) = coverage(test)+1;
    end
end

function value = indices(value, sampleCount, allowEmpty)
    if nargin<3, allowEmpty=false; end
    if allowEmpty && isnumeric(value) && isempty(value)
        value=zeros(0,1);
        return
    end
    if islogical(value)
        if ~isvector(value) || numel(value)~=sampleCount
            error('patworks:modelSelection:InvalidSplits', ...
                'Logical split masks must contain one element per sample.');
        end
        value = find(value(:));
    elseif isnumeric(value) && isreal(value) && isvector(value)
        value = double(value(:));
        if any(~isfinite(value) | value<1 | value>sampleCount | fix(value)~=value)
            error('patworks:modelSelection:InvalidSplits', ...
                'Split indices must be finite integers between one and the sample count.');
        end
    else
        error('patworks:modelSelection:InvalidSplits', ...
            'Split indices must be numeric vectors or logical sample masks.');
    end
    if (~allowEmpty && isempty(value)) || numel(unique(value))~=numel(value)
        error('patworks:modelSelection:InvalidSplits', ...
            'Each split requires nonempty, distinct training and validation indices.');
    end
end
