function [X, S] = checkUncertainMatrix(X, S)
    %checkUncertainMatrix - Validate a data matrix and its entrywise uncertainties
    %   [X,S] = checkUncertainMatrix(X,S) returns double copies of a finite
    %   real dense data matrix X and a same-size matrix S of strictly
    %   positive finite measurement standard deviations (one per entry).
    %   Invalid data raise patworks:multiway:MLPCAData; missing, misshaped
    %   or nonpositive uncertainties raise patworks:multiway:Uncertainties.
    %
    %   See also patworks.multiway.MLPCA, fitWeightedPCA
    %   (Wentzell et al. 1997, J. Chemometrics 11, 339-366)
    if ~isnumeric(X) || ~isreal(X) || ~ismatrix(X) || isempty(X) || ...
            issparse(X) || any(~isfinite(X), 'all')
        error('patworks:multiway:MLPCAData', ...
            'Use a nonempty finite real dense numeric matrix.');
    end
    if isempty(S)
        error('patworks:multiway:Uncertainties', ...
            'Provide StandardDeviations with one positive value per observed entry.');
    end
    if ~isnumeric(S) || ~isreal(S) || issparse(S) || ~isequal(size(S), size(X)) || ...
            any(~isfinite(S), 'all') || any(S <= 0, 'all')
        error('patworks:multiway:Uncertainties', ...
            'StandardDeviations must be finite, strictly positive and the same size as the data.');
    end
    X = double(X);
    S = double(S);
end
