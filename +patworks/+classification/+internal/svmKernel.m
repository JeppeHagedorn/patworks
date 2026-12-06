function K = svmKernel(A, B, kind, scale, degree, coef0)
    %svmKernel - Evaluate native SVM kernel blocks and check their range
    %   K = svmKernel(A, B, KIND, S) evaluates the "linear" or "rbf" kernel;
    %   K = svmKernel(A, B, KIND, S, DEGREE, COEF0) also "polynomial" and
    %   "sigmoid" (see patworks.internal.kernel.kernelMatrix).
    if nargin < 5
        degree = 3;
    end
    if nargin < 6
        coef0 = 1;
    end
    K = patworks.internal.kernel.kernelMatrix(A, B, kind, scale, degree, coef0);
    if any(~isfinite(K), 'all')
        error('patworks:classification:KernelRange', ...
            'Kernel arithmetic exceeded numeric range; rescale predictors.');
    end
end
