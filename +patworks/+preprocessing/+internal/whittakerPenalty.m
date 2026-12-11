function penalty = whittakerPenalty(nFeatures, ~)
    %whittakerPenalty - Second-difference penalty D'*D of the Whittaker smoother
    %   PENALTY = whittakerPenalty(P, SOLVER) returns the sparse P-by-P matrix
    %   D'*D for the second-difference matrix D (Eilers 2003, Anal. Chem.
    %   75:3631). It is the same for every solver. Up to 0.20 the banded solver
    %   used 5 instead of 4 at (2,2) for P = 3 (an upstream special case), so
    %   "banded" and "sparse" disagreed on three-variable spectra.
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
end
