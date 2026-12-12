function arch = robustArchetypes(sd, od, standardized, sdCutoff, odCutoff, residualCutoff)
    %robustArchetypes - Regions of the robust outlier maps of RobustPLS
    %   A = robustArchetypes(SD, OD, R, SDCUT, ODCUT, RCUT) classifies every
    %   row by the regression outlier map (standardized residual R against
    %   the score distance SD) and the orthogonal distance OD of Hubert &
    %   Vanden Branden (2003, sec. 5):
    %       "bad-leverage"      - SD > SDCUT and |R| > RCUT
    %       "vertical-outlier"  - SD <= SDCUT and |R| > RCUT
    %       "spectral-residual" - |R| <= RCUT and OD > ODCUT (orthogonal
    %                             outlier)
    %       "good-leverage"     - SD > SDCUT, |R| <= RCUT and OD <= ODCUT
    %       "inlier"            - otherwise
    %   A row without a reference (R NaN) is classified by SD and OD only.
    %
    %   See also patworks.diagnostics.internal.robustStatistics
    sd = sd(:); od = od(:); standardized = standardized(:);
    highSD = sd > sdCutoff;
    highOD = od > odCutoff;
    highR = abs(standardized) > residualCutoff;
    arch = repmat("inlier", numel(sd), 1);
    arch(highSD & ~highR & ~highOD) = "good-leverage";
    arch(~highR & highOD) = "spectral-residual";
    arch(~highSD & highR) = "vertical-outlier";
    arch(highSD & highR) = "bad-leverage";
end
