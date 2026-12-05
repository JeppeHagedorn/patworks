function [stream, cleanupObj] = mcStreams(seed, substreamIndex, preserveCaller)
    %mcStreams - Create deterministic parallel-safe mrg32k3a random streams
    %   STREAM = mcStreams(SEED, SUBSTREAM) returns an independent mrg32k3a
    %   RandStream positioned at SUBSTREAM (default 1) without touching the
    %   caller's global stream.
    %
    %   [STREAM, CLEANUP] = mcStreams(SEED, SUBSTREAM, true) captures the
    %   caller's global RandStream state and restores it when CLEANUP is
    %   cleared.

    arguments
        seed (1,1) double {mustBeReal,mustBeFinite,mustBeInteger,mustBeNonnegative,mustBeLessThanOrEqual(seed,4294967295)} = 2300
        substreamIndex (1,1) double {mustBeReal,mustBeFinite,mustBeInteger,mustBePositive} = 1
        preserveCaller (1,1) logical = false
    end

    cleanupObj = [];
    if preserveCaller
        callerStream = RandStream.getGlobalStream();
        callerState = callerStream.State;
        cleanupObj = onCleanup(@() restoreGlobalStream(callerStream, callerState));
    end
    stream = RandStream('mrg32k3a', 'Seed', double(seed));
    stream.Substream = double(substreamIndex);
end

function restoreGlobalStream(stream, state)
    RandStream.setGlobalStream(stream);
    stream.State = state;
end
