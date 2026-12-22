function rank = coverageRank(count, coverage)
    %coverageRank - Smallest rank k with k/(count+1) >= coverage
    %   K = coverageRank(N, C) is ceil(C*(N+1)) without its rounding error:
    %   the product can land just above an integer it equals in decimal
    %   (0.55*100 = 55.000000000000007), and ceil then gives one rank too
    %   many. Comparing the fraction k/(N+1) with C avoids that. K is N+1
    %   when no rank among N values reaches C.
    total = double(count) + 1;
    coverage = double(coverage);
    rank = floor(total * coverage);
    if rank / total < coverage
        rank = rank + 1;
    end
end
