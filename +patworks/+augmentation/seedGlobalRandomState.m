function seedGlobalRandomState(seed)
    %seedGlobalRandomState - Reset the shared native augmentation stream
    %   seedGlobalRandomState(SEED) resets the shared stream in place. Fitted
    %   augmenters configured with RandomState=[] continue using this handle.
    %   SEED is an integer from zero to 2^32-1. MATLAB's global RNG is unchanged.
    %
    %   The initial shared seed is derived once from the caller's MATLAB RNG
    %   state without advancing it.
    %
    %   See also AddNoise, patworks.augmentation.internal.RandomState

    arguments
        seed (1,1) {mustBeNumeric,mustBeReal,mustBeFinite,mustBeInteger,mustBeNonnegative,mustBeLessThanOrEqual(seed,4294967295)}
    end
    stream = patworks.augmentation.internal.globalRandomState();
    initial = patworks.augmentation.internal.RandomState(seed);
    stream.setState(initial.getState());
end
