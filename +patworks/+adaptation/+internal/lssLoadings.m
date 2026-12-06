function loadings = lssLoadings(coefficients, scaled)
    %lssLoadings - Evaluate the LSS loading polynomials at one scaled temperature
    %   P = lssLoadings(C,Z) returns the p-by-A loadings at the scalar scaled
    %   temperature Z from the p-by-A-by-(ORDER+1) coefficients C of lssFit
    %   (ascending powers), by Horner's rule.
    %
    %   See also patworks.adaptation.internal.lssFit
    last = size(coefficients, 3);
    loadings = coefficients(:, :, last);
    for degree = last - 1:-1:1
        loadings = loadings*scaled + coefficients(:, :, degree);
    end
end
