function [blocks, halfFraction, construction] = boxBehnkenBlocks(numFactors)
    %boxBehnkenBlocks - Factors that move together in a Box-Behnken design
    %   [BLOCKS, HALF, TEXT] = boxBehnkenBlocks(K) returns one row per block
    %   for K >= 3 factors. A row lists the factors that run through their
    %   two-level factorial while the others stay at 0. HALF is true when each
    %   block runs a half fraction of that factorial (11 factors only), so the
    %   design has size(BLOCKS,1)*2^(size(BLOCKS,2)-HALF) runs without center
    %   runs. TEXT is a one-line description (string).
    %
    %   3 to 7, 9 to 12 and 16 factors use designs 1 to 10 of Table 4 of Box
    %   and Behnken (1960), blocks in the printed order. The order of the
    %   blocks and of the factors in a block fixes the standard order of the
    %   runs, and with it the run IDs of a plan: do not sort the tables. The
    %   9-factor design repeats its first three blocks at the end, as printed.
    %   For 11 factors the paper gives no sign for the half fraction; the
    %   principal one (product +1) is used.
    %
    %   Every other size uses all factor pairs in lexicographic order, which is
    %   the balanced construction of designs 1 to 3: 2*K*(K-1) runs.
    %
    %   References:
    %       Box, G.E.P. and Behnken, D.W. (1960). Some new three level designs
    %         for the study of quantitative variables. Technometrics 2, 455-475.
    %
    %   See also boxBehnken, patworks.doe.design
    halfFraction = numFactors == 11;
    switch numFactors
        case 3
            number = 1;
            blocks = [1 2; 1 3; 2 3];
        case 4
            number = 2;
            blocks = [1 2; 3 4; 1 4; 2 3; 1 3; 2 4];
        case 5
            number = 3;
            blocks = [1 2; 3 4; 2 5; 1 3; 4 5; ...
                2 3; 1 4; 3 5; 1 5; 2 4];
        case 6
            number = 4;
            blocks = [1 2 4; 2 3 5; 3 4 6; ...
                1 4 5; 2 5 6; 1 3 6];
        case 7
            number = 5;
            blocks = [4 5 6; 1 6 7; 2 5 7; 1 2 4; ...
                3 4 7; 1 3 5; 2 3 6];
        case 9
            number = 6;
            blocks = [1 4 7; 2 5 8; 3 6 9; ...
                1 2 3; 4 5 6; 7 8 9; ...
                1 5 9; 3 4 8; 2 6 7; ...
                1 6 8; 2 4 9; 3 5 7; ...
                1 4 7; 2 5 8; 3 6 9];
        case 10
            number = 7;
            blocks = [2 6 7 10; 1 2 5 10; 2 3 7 8; ...
                2 4 6 9; 1 8 9 10; 3 4 5 10; ...
                1 4 7 8; 3 5 7 9; 1 3 6 9; ...
                4 5 6 8];
        case 11
            number = 8;
            blocks = [3 7 8 9 11; 1 4 8 9 10; 2 5 9 10 11; ...
                1 3 6 10 11; 1 2 4 7 11; 1 2 3 5 8; ...
                2 3 4 6 9; 3 4 5 7 10; 4 5 6 8 11; ...
                1 5 6 7 9; 2 6 7 8 10];
        case 12
            number = 9;
            blocks = [1 2 5 7; 2 3 6 8; 3 4 7 9; 4 5 8 10; ...
                5 6 9 11; 6 7 10 12; 1 7 8 11; 2 8 9 12; ...
                1 3 9 10; 2 4 10 11; 3 5 11 12; 1 4 6 12];
        case 16
            number = 10;
            blocks = [1 2 6 9; 3 4 8 11; 5 10 13 14; 7 12 15 16; ...
                2 3 7 10; 1 4 5 12; 6 11 14 15; 8 9 13 16; ...
                2 5 6 13; 4 7 8 15; 1 9 10 14; 3 11 12 16; ...
                3 6 7 14; 1 5 8 16; 2 10 11 15; 4 9 12 13; ...
                1 3 13 15; 2 4 14 16; 5 7 9 11; 6 8 10 12; ...
                4 6 10 16; 3 5 9 15; 1 7 11 13; 2 8 12 14];
        otherwise
            [second, first] = find(tril(true(numFactors), -1));
            blocks = [first, second];
            construction = sprintf("All %d factor pairs (no tabulated Box-Behnken design for %d factors)", ...
                size(blocks, 1), numFactors);
            return
    end
    construction = sprintf("Box and Behnken (1960), Table 4, design %d: %d blocks of %d factors", ...
        number, size(blocks, 1), size(blocks, 2));
    if halfFraction
        construction = construction + ", half fraction in each block";
    end
end
