function [K, factor, scaledA, scaledB] = gpKernel(A, B, kind, lengthScale, signalSD)
    %gpKernel - Stationary Gaussian process covariance between rows of A and B
    %   K = gpKernel(A, B, KIND, L, SF) returns SF^2 * k(r) with the scaled
    %   distance r = |(a - b)./L| (L scalar: isotropic; 1-by-p: ARD):
    %       "squaredexponential" - exp(-r^2/2)
    %       "matern32"           - (1 + sqrt(3) r) exp(-sqrt(3) r)
    %       "matern52"           - (1 + sqrt(5) r + 5 r^2/3) exp(-sqrt(5) r)
    %   [K, FACTOR, SA, SB] also returns FACTOR such that
    %   dK/dlog(L_d) = FACTOR .* S_d, with S_d = (SA(:,d) - SB(:,d)').^2 the
    %   squared scaled differences along variable d (for isotropic L,
    %   dK/dlog(L) = FACTOR .* r.^2), and the scaled, centred inputs SA and
    %   SB (Rasmussen & Williams 2006, eq. 4.9 and 4.17).
    %
    %   See also gpLogLikelihood
    lengthScale = reshape(lengthScale, 1, []);
    centre = mean(B, 1);
    scaledA = (A - centre) ./ lengthScale;
    scaledB = (B - centre) ./ lengthScale;
    squared = sum(scaledA.^2, 2) + sum(scaledB.^2, 2).' - 2 * (scaledA * scaledB.');
    squared = max(squared, 0);
    variance = signalSD^2;
    switch string(kind)
        case "squaredexponential"
            K = variance * exp(-squared / 2);
            factor = K;
        case "matern32"
            a = sqrt(3 * squared);
            e = exp(-a);
            K = variance * (1 + a) .* e;
            factor = 3 * variance * e;
        case "matern52"
            a = sqrt(5 * squared);
            e = exp(-a);
            K = variance * (1 + a + a.^2 / 3) .* e;
            factor = (5 / 3) * variance * (1 + a) .* e;
        otherwise
            K = NaN(size(squared));
            factor = K;
    end
end
