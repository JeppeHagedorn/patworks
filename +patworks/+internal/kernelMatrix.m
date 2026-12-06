function K = kernelMatrix(A, B, kernel)
    %kernelMatrix - Evaluate a linear, Gaussian or polynomial kernel block
    %   K = kernelMatrix(A,B,KERNEL) returns the size(A,1)-by-size(B,1)
    %   kernel matrix between the rows of A and B. KERNEL is a struct with
    %   fields Kind ("linear", "rbf" or "polynomial"), Scale (width s),
    %   Degree and Offset:
    %       linear      K = A*B'
    %       rbf         K = exp(-|a-b|^2 / (2*s^2))
    %       polynomial  K = (A*B'/s^2 + Offset).^Degree
    %   The Gaussian distances are formed after subtracting the mean row of
    %   B, which keeps the expansion |a|^2+|b|^2-2a'b accurate; negative
    %   rounding is clipped to zero. Used by KernelPLS and KernelPCA (the
    %   SVM kernels of SVMDA live in classification.internal.svmKernel).
    %
    %   See also patworks.internal.kernelScale, patworks.internal.centerKernel
    switch kernel.Kind
        case "linear"
            K = A * B.';
        case "rbf"
            if isempty(A) || isempty(B)
                K = zeros(size(A, 1), size(B, 1));
                return
            end
            reference = mean(B, 1);
            A = (A - reference) / kernel.Scale;
            B = (B - reference) / kernel.Scale;
            squared = sum(A.^2, 2) + sum(B.^2, 2).' - 2 * (A * B.');
            K = exp(-max(squared, 0) / 2);
        otherwise
            K = ((A * B.') / kernel.Scale^2 + kernel.Offset).^kernel.Degree;
    end
end
