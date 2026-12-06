function band = bandedSelectedInverse(lowerFactor, bandwidth)
    %bandedSelectedInverse - Band of the inverse of a banded SPD matrix
    %   BAND = bandedSelectedInverse(L, B) returns the entries of inv(A)
    %   within B of the diagonal, where A = L*L' and L is the lower Cholesky
    %   factor of A with lower bandwidth B (sparse or full). BAND is n-by-(B+1)
    %   with BAND(i, d+1) = Z(i+d, i), Z = inv(A); entries past the end of
    %   the matrix are zero. The recursion (Takahashi, Fagan and Chin 1973;
    %   Hutchinson and de Hoog 1985) runs from the last row up and costs
    %   O(n*B^2); inv(A) itself is never formed, so long spectra need no
    %   dense n-by-n matrix. Used for the hat-matrix diagonal of Whittaker
    %   and P-spline smoothers (GCV and leave-one-out CV).
    %
    %   See also patworks.preprocessing.WhittakerFilter,
    %   patworks.preprocessing.PSplineSmoother
    arguments
        lowerFactor {mustBeNumeric}
        bandwidth (1,1) double {mustBeInteger, mustBeNonnegative}
    end
    n = size(lowerFactor, 1);
    factorBand = zeros(n, bandwidth + 1);
    for d = 0:min(bandwidth, n - 1)
        factorBand(1:n-d, d+1) = full(diag(lowerFactor, -d));
    end
    band = zeros(n, bandwidth + 1);
    for i = n:-1:1
        kmax = min(bandwidth, n - i);
        lii = factorBand(i, 1);
        for d = kmax:-1:1
            j = i + d;
            total = 0;
            for e = 1:kmax
                k = i + e;
                if j >= k
                    total = total + band(k, j - k + 1) * factorBand(i, e + 1);
                else
                    total = total + band(j, k - j + 1) * factorBand(i, e + 1);
                end
            end
            band(i, d + 1) = -total / lii;
        end
        total = band(i, 2:kmax+1) * factorBand(i, 2:kmax+1).';
        band(i, 1) = (1 / lii - total) / lii;
    end
end
