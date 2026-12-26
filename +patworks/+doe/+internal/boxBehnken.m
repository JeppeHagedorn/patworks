function values = boxBehnken(numFactors)
    %boxBehnken - Coded runs of a Box-Behnken three-level design
    %   VALUES = boxBehnken(K) returns the runs for K >= 3 factors as an
    %   N-by-K matrix of -1, 0 and +1, without center runs. The blocks of
    %   boxBehnkenBlocks follow each other in table order. Inside a block the
    %   listed factors run through their two-level factorial, the first listed
    %   factor slowest, and every other factor stays at 0. In a half fraction
    %   the last listed factor is the product of the others, so the product of
    %   the moving factors is +1.
    %
    %   Every run moves the same number s of factors, so the squared coded
    %   factors sum to s on every row: the full quadratic model needs at least
    %   one center run. The caller adds those, and checks K and the run count
    %   before calling.
    %
    %   References:
    %       Box, G.E.P. and Behnken, D.W. (1960). Some new three level designs
    %         for the study of quantitative variables. Technometrics 2, 455-475.
    %
    %   See also boxBehnkenBlocks, twoLevelFactorial, patworks.doe.design
    [blocks, halfFraction] = patworks.doe.internal.boxBehnkenBlocks(numFactors);
    [numBlocks, blockSize] = size(blocks);
    if halfFraction
        runs = patworks.doe.internal.twoLevelFactorial(blockSize - 1);
        runs = [runs, prod(runs, 2)];
    else
        runs = patworks.doe.internal.twoLevelFactorial(blockSize);
    end
    perBlock = size(runs, 1);
    values = zeros(numBlocks*perBlock, numFactors);
    for b = 1:numBlocks
        values((b-1)*perBlock + (1:perBlock), blocks(b, :)) = runs;
    end
end
