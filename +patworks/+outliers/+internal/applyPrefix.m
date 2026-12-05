function X = applyPrefix(X, preprocessing, metadata)
    %applyPrefix - Apply an already fitted prefix without refitting any step
    for index = 1:numel(preprocessing)
        step = preprocessing{index};
        X = step.transform(X,Metadata=metadata);
        metadata = step.transformMetadata(metadata);
    end
end
