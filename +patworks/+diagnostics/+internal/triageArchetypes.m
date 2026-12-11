function arch = triageArchetypes(redT2, redQ, normCook, studRes)
    %triageArchetypes - Outlier-triage class of every sample
    %   A = triageArchetypes(REDT2, REDQ, NORMCOOK, ABSSTUD) returns
    %   "inlier", "good-leverage" (T² above its limit, Q and Cook's not),
    %   "spectral-residual" (Q above) or "influential-assay-suspect" (Cook's
    %   distance above 4/N and |studentized residual| > 2), from T², Q and
    %   Cook's distance divided by their limits. NaN (a statistic the model
    %   does not define) is never above a limit; a row with neither T² nor Q
    %   is "not-assessed".
    %
    %   See also patworks.diagnostics.internal.outlierTriage,
    %   patworks.diagnostics.sampleDiagnostics
    n = numel(redT2);
    arch = repmat("inlier", n, 1);
    highT2 = redT2 > 1.0;
    highQ = redQ > 1.0;
    % Require both Cook's D > 4/N and a substantive Y residual (|r_stud| > 2)
    % so clean extreme-concentration leverage anchors stay "good-leverage".
    highAssay = (normCook > 1.0) & (studRes > 2.0);
    arch(highT2 & ~highQ & ~highAssay) = "good-leverage";
    arch(highQ & ~highAssay) = "spectral-residual";
    arch(highAssay) = "influential-assay-suspect";
    arch(isnan(redT2(:)) & isnan(redQ(:))) = "not-assessed";
end
