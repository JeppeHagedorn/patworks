function normals = fixedNormals(numRows, numColumns, seed)
    %fixedNormals - Standard normal numbers that are the same on every call
    %   NORMALS = fixedNormals(NUMROWS, NUMCOLUMNS) spreads NUMROWS points
    %   evenly over NUMCOLUMNS normal variables: a maximin Latin hypercube whose
    %   ranks are turned into normal quantiles. Every column holds the
    %   quantiles of (r - 0.5)/NUMROWS, r = 1..NUMROWS, once each. For the
    %   parameter sets of fitProcess; at most 300 rows.
    %
    %   NORMALS = fixedNormals(NUMROWS, NUMCOLUMNS, SEED) puts the same
    %   quantiles in every column in a random order of its own. Column j does
    %   not depend on NUMCOLUMNS: with one more column the others stay as they
    %   are. For draws from the model, with one seed per response.
    %
    %   The global random stream does not move.
    %
    %   See also maximinLatinHypercube, processSets, processDraws
    persistent stored
    share = ((1:numRows).' - 0.5)/numRows;
    quantiles = -sqrt(2)*erfcinv(2*share);
    if nargin > 2
        stream = RandStream('mrg32k3a', 'Seed', seed);
        normals = zeros(numRows, numColumns);
        for k = 1:numColumns
            stream.Substream = k;
            normals(:, k) = quantiles(randperm(stream, numRows));
        end
        return
    end
    % The hypercube takes some time and every fit asks for the same few.
    if isempty(stored), stored = struct(); end
    name = sprintf('of%dby%d', numRows, numColumns);
    if ~isfield(stored, name)
        [~, info] = patworks.doe.internal.maximinLatinHypercube(numRows, numColumns, ...
            RandStream('mrg32k3a', 'Seed', 1400));
        stored.(name) = reshape(quantiles(info.Ranks), numRows, numColumns);
    end
    normals = stored.(name);
end
