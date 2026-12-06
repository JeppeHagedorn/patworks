function seedGlobalRandomState(seed)
    %seedGlobalRandomState - Reset the shared random stream of the augmenters
    %   patworks.augmentation.seedGlobalRandomState(SEED) restarts the stream
    %   shared by every augmenter created with RandomState=[] (the default),
    %   including ones already fitted. Use it to make a script with default
    %   augmenters reproducible; give each augmenter an integer RandomState
    %   instead when steps must be independent or run in parallel.
    %
    %   Inputs:
    %       SEED - integer from 0 to 2^32-1
    %
    %   Notes:
    %       MATLAB's global random stream (rng) is not changed. Before the first
    %       call the shared stream is seeded once from the global stream, without
    %       advancing it.
    %
    %   Example:
    %       noise = patworks.augmentation.AddNoise(Scale=0.1);
    %       patworks.augmentation.seedGlobalRandomState(42);
    %       a = fitTransform(noise, zeros(2, 4));
    %       patworks.augmentation.seedGlobalRandomState(42);
    %       b = fitTransform(noise, zeros(2, 4));
    %       isequal(a, b)
    %
    %   See also AddNoise, Augmenter, rng

    arguments
        seed (1,1) {mustBeNumeric,mustBeReal,mustBeFinite,mustBeInteger,mustBeNonnegative,mustBeLessThanOrEqual(seed,4294967295)}
    end
    stream = patworks.augmentation.internal.globalRandomState();
    initial = patworks.augmentation.internal.RandomState(seed);
    stream.setState(initial.getState());
end
