function stream = globalRandomState()
    %globalRandomState - Return the shared native augmentation stream
    persistent sharedStream
    if isempty(sharedStream) || ~isvalid(sharedStream)
        previous = rng;
        restoreRandomState = onCleanup(@() rng(previous));
        seed = randi([0,2^32-1],1,1,'uint32');
        sharedStream = patworks.augmentation.internal.RandomState(seed);
    end
    stream = sharedStream;
end
