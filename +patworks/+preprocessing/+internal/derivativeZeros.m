function [ends, constants] = derivativeZeros(kernel, mode, p)
    %derivativeZeros - Outputs of a derivative filter that are zero in exact arithmetic
    %   ENDS = derivativeZeros(KERNEL, MODE, P) returns the output channels
    %   (of P) where every spectrum has derivative zero. An odd derivative
    %   vanishes where the padding reflects the spectrum about the point at
    %   which it is evaluated: both ends with "mirror" and an odd kernel
    %   length, the last channel with "reflect" and an even length (such a
    %   filter evaluates half a channel to the right).
    %   [~, CONSTANTS] = ... is true when the filter removes a constant
    %   spectrum, i.e. the weights sum to zero and the padding adds no zeros.
    %
    %   Computed as a sum of products these values are about 1e-17, not 0,
    %   and scaling each channel to unit variance then turns that noise into
    %   a predictor. The filters therefore set them to zero.
    %
    %   See also padRows, savitzkyGolayCore, flatRows
    kernel = kernel(:);
    tolerance = 1e-8 * sum(abs(kernel));
    constants = mode ~= "constant" && abs(sum(kernel)) <= tolerance;
    ends = zeros(1, 0);
    if sum(abs(kernel + flip(kernel))) <= tolerance   % antisymmetric: odd derivative
        isOdd = mod(numel(kernel), 2) == 1;
        if mode == "mirror" && isOdd
            ends = [1, p];
        elseif mode == "reflect" && ~isOdd
            ends = p;
        end
    end
end
