function value = factorNormSquared(F)
    %factorNormSquared - 2-norm of a scatter matrix from its factor
    %   V = factorNormSquared(F) returns norm(F*F.'), the largest eigenvalue
    %   of the scatter matrix F*F.', as the squared largest singular value
    %   of F, without forming the matrix; 0 for an empty F. For a p-by-k
    %   factor with k much smaller than p this takes O(p*k^2) operations
    %   where the norm of the p-by-p matrix takes O(p^3). Both agree to
    %   rounding (a few eps relative).
    %
    %   See also patworks.internal.robust.rsimpls
    singularValues = svd(F);
    if isempty(singularValues)
        value = 0;
    else
        value = singularValues(1) ^ 2;
    end
end
