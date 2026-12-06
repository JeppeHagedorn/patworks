function [Kc, columnMean, totalMean] = centerKernel(K, columnMean, totalMean)
    %centerKernel - Centre a kernel matrix in feature space (Scholkopf 1998)
    %   [KC,M,T] = centerKernel(K) centres the n-by-n training kernel K as
    %   if the mapped training rows had zero mean: KC = H*K*H with
    %   H = I - 1/n. M (1-by-n, the column means of K) and T (the mean of
    %   all entries) are kept for new rows.
    %
    %   KC = centerKernel(KT,M,T) centres the m-by-n kernel KT between m new
    %   rows and the n training rows with the training means:
    %   KC = KT - M - mean(KT,2) + T.
    %
    %   See also patworks.internal.kernelMatrix
    if nargin == 1
        columnMean = mean(K, 1);
        totalMean = mean(columnMean);
        Kc = K - columnMean - columnMean.' + totalMean;
        Kc = (Kc + Kc.') / 2;
    else
        Kc = K - columnMean - mean(K, 2) + totalMean;
    end
end
