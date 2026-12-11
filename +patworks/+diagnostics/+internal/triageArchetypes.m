function arch = triageArchetypes(redT2, redQ, normCook, studRes, training)
    %triageArchetypes - Outlier-triage class of every sample
    %   A = triageArchetypes(REDT2, REDQ, NORMCOOK, ABSSTUD, TRAINING)
    %   returns "inlier", "good-leverage" (T² above its limit, Q and the
    %   assay signal not), "spectral-residual" (Q above) or
    %   "influential-assay-suspect" from T², Q and Cook's distance divided by
    %   their limits and the absolute studentized residual. The assay signal
    %   of a TRAINING row is Cook's distance above 4/N with |studentized| >
    %   2; a new row has no Cook's distance, so its signal is a prediction-
    %   form studentized residual e/(s*sqrt(1+h)) above 2 (leverage enters
    %   through h). NaN (a statistic the model does not define) is never
    %   above a limit; a row with neither T² nor Q is "not-assessed".
    %   TRAINING defaults to all rows.
    %
    %   See also patworks.diagnostics.internal.outlierTriage,
    %   patworks.diagnostics.sampleDiagnostics
    if nargin < 5
        training = true(numel(redT2), 1);
    end
    training = reshape(training, [], 1);
    redT2 = redT2(:); redQ = redQ(:); normCook = normCook(:); studRes = studRes(:);
    n = numel(redT2);
    arch = repmat("inlier", n, 1);
    highT2 = redT2 > 1.0;
    highQ = redQ > 1.0;
    % Training rows: Cook's D > 4/N and a substantive Y residual (|r_stud| > 2)
    % so clean extreme-concentration leverage anchors stay "good-leverage".
    highAssay = (training & normCook > 1.0 & studRes > 2.0) | (~training & studRes > 2.0);
    arch(highT2 & ~highQ & ~highAssay) = "good-leverage";
    arch(highQ & ~highAssay) = "spectral-residual";
    arch(highAssay) = "influential-assay-suspect";
    arch(isnan(redT2) & isnan(redQ)) = "not-assessed";
end
