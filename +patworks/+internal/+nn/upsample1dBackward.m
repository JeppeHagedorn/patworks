function dX = upsample1dBackward(dY, index, weight, inputLength)
    %upsample1dBackward - Gradient of upsample1dForward with respect to its input
    %   DX = upsample1dBackward(DY,INDEX,WEIGHT,L) takes DY (M-by-C-by-N),
    %   the gradient of a scalar loss with respect to the resized output,
    %   and returns DX (L-by-C-by-N). The resize is the linear map Y = U*X
    %   along the axis, with the M-by-L matrix U holding WEIGHT(t,k) at
    %   (t, INDEX(t,k)), so DX = U.'*DY: every input position collects the
    %   gradients of the output positions it contributed to, with the same
    %   weights. U is built as a sparse matrix (entries of a row that point
    %   to the same input position add up).
    outputLength = size(index, 1);
    C = size(dY, 2);
    N = size(dY, 3);
    resize = sparse([1:outputLength, 1:outputLength].', index(:), weight(:), outputLength, inputLength);
    dX = reshape(full(resize.' * reshape(dY, outputLength, C * N)), inputLength, C, N);
end
