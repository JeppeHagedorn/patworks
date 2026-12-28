function sets = dealSets(weight, numDraws, seed)
    %dealSets - Parameter set of every draw from the process model
    %   SETS = dealSets(WEIGHT, NUMDRAWS, SEED) deals NUMDRAWS draws out to the
    %   parameter sets in proportion to WEIGHT (which adds up to one) and
    %   returns the number of the set per draw, as a column. All draws then
    %   count equally. Before mixing, draw t takes the set in which
    %   (t - 0.5)/NUMDRAWS falls on the scale of the summed weights. The order
    %   is random but fixed by SEED: give every response its own seed, so that
    %   the sets of two responses are not paired.
    %
    %   See also fitProcess, fixedNormals, processDraws
    share = ((1:numDraws) - 0.5)/numDraws;
    ends = cumsum(weight(:));
    sets = sum(share > ends(1:end-1, 1), 1).' + 1;
    stream = RandStream('mrg32k3a', 'Seed', seed);
    stream.Substream = 2^20;                     % far from the columns of fixedNormals
    sets = sets(randperm(stream, numDraws));
end
