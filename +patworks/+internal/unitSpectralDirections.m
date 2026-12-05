function [directions,undefined] = unitSpectralDirections(X)
    %unitSpectralDirections - Normalize signed rows without squaring large values
    largest = max(abs(X),[],2);
    undefined = largest==0;
    largest(undefined) = 1;
    directions = X./largest;
    lengths = vecnorm(directions,2,2);
    lengths(undefined) = 1;
    directions = directions./lengths;
end
