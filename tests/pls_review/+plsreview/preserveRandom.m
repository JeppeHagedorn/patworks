function preserveRandom(testCase)
    %preserveRandom - Isolate vendor randomness from the caller's stream
    %   preserveRandom(TESTCASE) installs a temporary stream and registers
    %   restoration of the original global stream handle and its state.
    original = RandStream.getGlobalStream();
    originalState = original.State;
    testCase.addTeardown(@() restoreStream(original,originalState));
    RandStream.setGlobalStream(RandStream('mt19937ar','Seed',20261113));
end

function restoreStream(original,originalState)
    original.State = originalState;
    RandStream.setGlobalStream(original);
end
