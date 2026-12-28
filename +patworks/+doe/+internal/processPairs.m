function pairs = processPairs(unitA, labelsA, unitB, labelsB)
    %processPairs - Differences between two lists of settings, for processKernel
    %   PAIRS = processPairs(UNITA, LABELSA, UNITB, LABELSB) compares every
    %   setting of the first list with every one of the second (see
    %   processCoordinates). PAIRS is a scalar struct whose arrays have one row
    %   per pair, the first list running fastest:
    %       Distance - squared difference in every column of UNITA and UNITB
    %       Differs  - 1 where the labels of a category differ, 0 where they are
    %                  equal; one column per category
    %       Size     - number of settings in both lists
    %
    %   See also processKernel
    numA = size(unitA, 1);
    numB = size(unitB, 1);
    distance = zeros(numA*numB, size(unitA, 2));
    for k = 1:size(unitA, 2)
        distance(:, k) = reshape((unitA(:, k) - unitB(:, k).').^2, [], 1);
    end
    differs = zeros(numA*numB, size(labelsA, 2));
    for k = 1:size(labelsA, 2)
        differs(:, k) = reshape(labelsA(:, k) ~= labelsB(:, k).', [], 1);
    end
    pairs = struct('Distance', distance, 'Differs', differs, 'Size', [numA, numB]);
end
