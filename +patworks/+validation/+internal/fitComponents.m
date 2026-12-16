function [constrained,signed] = fitComponents(design,target)
    %fitComponents - Signed and nonnegative variance components for many columns
    %   [V,S] = fitComponents(DESIGN,T) solves the pair-weighted moment
    %   equations DESIGN.WeightedA * v = T(:,c) for every column c of the
    %   targets T from pairMoments. Rows of V and S follow the columns of
    %   DESIGN.A (scan, then the factors).
    %
    %   S (signed) is the unconstrained weighted least-squares solution: for
    %   a balanced nested layout, the classical ANOVA estimates, which can be
    %   negative. Columns of A that are all zero (a factor that never
    %   differs within a material) are NaN in S. When the remaining columns
    %   are collinear (aliased factors), S is the minimum-norm solution: its
    %   individual entries are not meaningful, but every estimable linear
    %   combination of them is (the caller decides estimability from
    %   DESIGN.A and reports the rest as NaN).
    %
    %   V (constrained) is the nonnegative least-squares solution, the
    %   estimate precisionStudy reports (zero columns stay 0, as lsqnonneg
    %   leaves them). For a full-rank design, a column whose signed solution
    %   is already nonnegative is its unique NNLS solution, so lsqnonneg runs
    %   only for the other columns; an aliased design runs lsqnonneg for
    %   every column, like precisionStudy.
    %
    %   See also contrastDesign, pairMoments, precisionStudy
    p = size(design.A,2);
    q = size(target,2);
    constrained = zeros(p,q);
    signed = nan(p,q);
    if isempty(design.A) || q==0
        return
    end
    active = any(design.A~=0,1);
    A = design.WeightedA(:,active);
    options = optimset('Display','off');
    if rank(A)==nnz(active)
        s = A\target;
        signed(active,:) = s;
        c = s;
        for j = find(any(s<0,1))
            c(:,j) = lsqnonneg(A,target(:,j),options);
        end
        constrained(active,:) = c;
    else
        signed(active,:) = pinv(A)*target;
        c = zeros(nnz(active),q);
        for j = 1:q
            c(:,j) = lsqnonneg(A,target(:,j),options);
        end
        constrained(active,:) = c;
    end
end
