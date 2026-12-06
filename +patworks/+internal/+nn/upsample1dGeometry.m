function [index, weight] = upsample1dGeometry(inputLength, outputLength, method)
    %upsample1dGeometry - Source positions and weights of a 1-D resize
    %   [INDEX,WEIGHT] = upsample1dGeometry(L,M,METHOD) describes the resize
    %   of an axis of L positions to M positions (M >= 1, usually M > L) as
    %       Y(t) = WEIGHT(t,1)*X(INDEX(t,1)) + WEIGHT(t,2)*X(INDEX(t,2)),  t = 1..M
    %   INDEX and WEIGHT are M-by-2; the weights of a row are nonnegative
    %   and add up to one, so constants are kept. Output position t sits
    %   at s = (t-0.5)*L/M + 0.5 on the input axis (the centres of M equal
    %   cells laid over the L input cells, "half-pixel centres"), so the
    %   resize is symmetric about the middle of the axis and works for any
    %   pair of lengths, not only whole factors:
    %       "nearest"  the input position whose cell contains s,
    %                  floor((2t-1)*L/(2M)) + 1 (a tie between two cells
    %                  goes to the higher position); for M = r*L every
    %                  input position is repeated r times
    %       "linear"   linear interpolation between floor(s) and
    %                  floor(s)+1, with s clamped to [1, L] (the first
    %                  and last values are held at the ends)
    %   upsample1dForward and upsample1dBackward apply the resize and its
    %   transpose.
    target = (1:outputLength).';
    scaled = ((2 * target - 1) * inputLength) / (2 * outputLength);   % s - 0.5
    if method == "nearest"
        first = floor(scaled) + 1;
        index = [first, first];
        weight = [ones(outputLength, 1), zeros(outputLength, 1)];
    else
        position = min(max(scaled + 0.5, 1), inputLength);
        first = floor(position);
        fraction = position - first;
        index = [first, min(first + 1, inputLength)];
        weight = [1 - fraction, fraction];
    end
end
