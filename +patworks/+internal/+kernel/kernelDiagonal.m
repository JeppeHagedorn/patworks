function d = kernelDiagonal(X, kind, scale, degree, coef0)
    %kernelDiagonal - Kernel values k(x,x) for every row of X
    %   D = kernelDiagonal(X, KIND, S, DEGREE, COEF0) returns the diagonal of
    %   kernelMatrix(X, X, ...) without forming the full matrix.
    %
    %   See also patworks.internal.kernel.kernelMatrix
    if nargin < 4 || isempty(degree)
        degree = 3;
    end
    if nargin < 5 || isempty(coef0)
        coef0 = 1;
    end
    squares = sum(X.^2, 2);
    switch string(kind)
        case "linear"
            d = squares;
        case "rbf"
            d = ones(size(X, 1), 1);
        case "polynomial"
            d = (squares / scale^2 + coef0).^degree;
        case "sigmoid"
            d = tanh(squares / scale^2 + coef0);
        otherwise
            d = NaN(size(X, 1), 1);
    end
end
