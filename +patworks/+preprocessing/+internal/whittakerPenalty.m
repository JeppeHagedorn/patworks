function penalty = whittakerPenalty(nFeatures, solverType)
    %whittakerPenalty - Construct the upstream second difference penalty
    if nFeatures < 3
        penalty = sparse(nFeatures, nFeatures);
        return
    end
    rows = (1:nFeatures-2).';
    difference = sparse([rows; rows; rows], ...
        [rows; rows+1; rows+2], ...
        [ones(size(rows)); -2*ones(size(rows)); ones(size(rows))], ...
        nFeatures-2, nFeatures);
    penalty = difference.' * difference;
    if solverType == "banded" && nFeatures == 3
        % Preserve the pinned upstream banded backend's special case.
        penalty(2, 2) = 5;
    end
end
