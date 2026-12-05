function tolerance = responseTolerance(Y, prediction, referenceScale)
    %responseTolerance - Per-row roundoff tolerance for response residuals
    %   TOL = responseTolerance(Y,YHAT,REF) returns 1e4*eps*s_i for each row,
    %   with s_i = max(REF, max(abs([Y(i,:) YHAT(i,:)]))). Residual
    %   components below TOL along exactly fitted directions count as zero
    %   in patworks.internal.robust.mahalanobis. Each row's tolerance uses
    %   only that row and the calibration reference scale REF.
    %
    %   See also patworks.internal.robust.mahalanobis
    scale = max(referenceScale, max(abs([Y, prediction]), [], 2));
    tolerance = 1e4 * eps * scale;
end
