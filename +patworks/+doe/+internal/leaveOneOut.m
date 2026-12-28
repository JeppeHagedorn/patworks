function [residuals, standardized] = leaveOneOut(inverseRoot, fixed, y)
    %leaveOneOut - Error of predicting every run from all the others
    %   [RESIDUALS, STANDARDIZED] = leaveOneOut(INVERSEROOT, FIXED, Y) returns
    %   for the model Y = FIXED*b + error, with covariance A of the errors, the
    %   result of every run minus its prediction from the other runs. The
    %   coefficients b are estimated again without the run; A stays. FIXED has
    %   one column per term: a column of ones for the process model.
    %   INVERSEROOT is inv(R) with A = R'*R. STANDARDIZED is the same divided by
    %   its standard deviation under the model.
    %
    %   With Q = inv(A) - inv(A)*FIXED*inv(FIXED'*inv(A)*FIXED)*FIXED'*inv(A)
    %   the error of run i is (Q*Y)_i/Q_ii. No model is fitted again. Runs of
    %   the same block help to predict each other when A has a block variance.
    %
    %   Both are NaN for a run without which a term cannot be estimated (Q_ii
    %   below 1e-9 of the same element of inv(A)). FIXED may have more columns
    %   than independent terms.
    %
    %   Reference:
    %       Dubrule, O. (1983). Cross validation of kriging in a unique
    %         neighborhood. J. Int. Assoc. Math. Geol. 15, 687-699.
    %
    %   See also fitProcess, patworks.doe.GaussianProcessModel
    [columns, sizes, ~] = svd(inverseRoot.'*fixed, 'econ');
    sizes = diag(sizes);
    columns = columns(:, sizes > max(size(fixed))*eps(sizes(1)));
    projected = inverseRoot*(eye(size(columns, 1)) - columns*columns.')*inverseRoot.';
    own = diag(projected);
    own(own <= 1e-9*sum(inverseRoot.^2, 2)) = NaN;
    weighted = projected*y;
    residuals = weighted./own;
    standardized = weighted./sqrt(own);
end
