function values = centralComposite(numFactors, type)
    %centralComposite - Coded runs of a central composite design inside the bounds
    %   VALUES = centralComposite(P) returns the face-centered design for P
    %   factors: the 2^P two-level factorial (first factor slowest), then the
    %   two axial runs -1 and +1 of factor 1, 2, ..., P with the other factors
    %   at 0. VALUES is (2^P+2*P)-by-P and holds no center run; the caller
    %   adds those.
    %
    %   VALUES = centralComposite(P, TYPE) takes TYPE "faced" (default) or
    %   "inscribed". Both keep every coded value in [-1, 1]:
    %       "faced"     - factorial at +-1, axial runs on its faces at +-1
    %                     (three levels, not rotatable)
    %       "inscribed" - axial runs at +-1, factorial shrunk to +-1/alpha
    %                     with alpha = (2^P)^(1/4) (five levels, rotatable:
    %                     sum x_i^4 = 3*sum x_i^2*x_j^2; Box & Hunter 1957)
    %   A circumscribed design has its axial runs at +-alpha, outside the
    %   declared bounds, and is not a type. It is the inscribed design on
    %   bounds that lie at the axial extremes.
    %
    %   The faced design estimates the full quadratic model without a center
    %   run. The inscribed design needs at least one for 2 and 4 factors: the
    %   factorial radius sqrt(P)/alpha is then 1, so the squared coded factors
    %   sum to 1 on every run and the squares are collinear with the constant.
    %   Other small inscribed designs lie close to that sphere (radius 1.03,
    %   0.94 and 0.87 for 3, 5 and 6 factors) and should have center runs too.
    %
    %   The caller checks P >= 2, TYPE and the run count before calling.
    %
    %   References:
    %       Box, G.E.P. and Wilson, K.B. (1951). On the experimental attainment
    %         of optimum conditions. J. R. Stat. Soc. B 13, 1-45.
    %       Box, G.E.P. and Hunter, J.S. (1957). Multi-factor experimental
    %         designs for exploring response surfaces. Ann. Math. Statist. 28,
    %         195-241.
    %
    %   See also twoLevelFactorial, boxBehnken, patworks.doe.design
    if nargin < 2
        type = "faced";
    end
    cube = patworks.doe.internal.twoLevelFactorial(numFactors);
    if type == "inscribed"
        cube = cube/2^(numFactors/4);
    end
    values = [cube; kron(eye(numFactors), [-1; 1])];
end
