function Y = upsample1dForward(X, index, weight)
    %upsample1dForward - Resize the axis of a mini-batch (nearest or linear)
    %   Y = upsample1dForward(X,INDEX,WEIGHT) resizes X (L-by-C-by-N:
    %   positions, channels, samples) along its first dimension with the
    %   M-by-2 INDEX and WEIGHT of upsample1dGeometry:
    %       Y(t,c,n) = WEIGHT(t,1)*X(INDEX(t,1),c,n) + WEIGHT(t,2)*X(INDEX(t,2),c,n)
    %   Y is M-by-C-by-N. The layer has no parameters; followed by a
    %   stride-1 convolution it forms the "resize-convolution" upsampling
    %   step of a decoder (Odena et al. 2016), which, unlike a transposed
    %   convolution, covers every output position equally often. Only
    %   indexing and arithmetic are used, so it runs on numeric arrays and
    %   on dlarray.
    Y = weight(:, 1) .* X(index(:, 1), :, :) + weight(:, 2) .* X(index(:, 2), :, :);
end
