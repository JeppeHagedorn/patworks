function words = standardGenerators(numFactors)
    %standardGenerators - Generators of a common two-level fraction
    %   WORDS = standardGenerators(P) returns the Generators option of
    %   patworks.doe.design for a two-level fraction of 3 to 11 factors, and ""
    %   for every other number of factors. The fraction is the smallest one that
    %   keeps main effects clear of each other and, from four factors on, clear
    %   of two-factor interactions. Among the fractions of that size it has
    %   minimum aberration: the fewest words of the shortest length.
    %
    %       Factors     3    4    5    6 to 8    9 to 11
    %       Runs        4    8   16      16         32
    %       Resolution III   IV   V      IV         IV
    %
    %   For five factors the half fraction is used, which also keeps the
    %   two-factor interactions clear of each other.
    %
    %   References:
    %       Fries, A. and Hunter, W.G. (1980). Minimum aberration 2^(k-p)
    %         designs. Technometrics 22, 601-608.
    %       Box, G.E.P., Hunter, J.S. and Hunter, W.G. (2005). Statistics for
    %         Experimenters, 2nd ed. Wiley (tables of two-level fractions).
    %
    %   See also parseGenerators, aliasStructure, patworks.doe.suggestDesign
    words = "";
    fractions = ["a b ab", "a b c abc", "a b c d abcd", "a b c d abc bcd", ...
        "a b c d abc bcd acd", "a b c d abc abd acd bcd", ...
        "a b c d e bcde acde abde abce", "a b c d e abcd abce abde acde bcde", ...
        "a b c d e abc bcd cde acd ade bde"];
    if numFactors >= 3 && numFactors <= 11
        words = fractions(numFactors - 2);
    end
end
