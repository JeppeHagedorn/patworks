function [filled, gaps] = missingStart(X, allowEmptyColumns)
    %missingStart - Check calibration gaps and fill them with column means
    %   [XF, GAPS] = missingStart(X) returns the logical mask GAPS of the
    %   NaN entries of the n-by-p matrix X and XF, a copy of X with every
    %   gap replaced by the mean of the observed values of its column. It
    %   is the starting point of the iterative (EM) imputation of
    %   MissingX="em" in PCA, PLS, PARAFAC and Tucker (Walczak and Massart
    %   2001; Tomasi and Bro 2005).
    %
    %   A row with every entry missing raises
    %   patworks:missing:AllVariablesMissing, and a column with every entry
    %   missing patworks:missing:AllSamplesMissing: neither can be
    %   estimated from the rest of the data by a bilinear model.
    %
    %   missingStart(X, true) accepts columns with every entry missing and
    %   starts them at the mean of all observed values; the multiway models
    %   use this, because their multilinear structure still determines such
    %   cells (for example a scatter region missing in every sample).
    %
    %   See also patworks.decomposition.PCA, patworks.regression.PLS,
    %   patworks.multiway.PARAFAC
    arguments
        X double
        allowEmptyColumns (1,1) logical = false
    end
    gaps = isnan(X);
    emptyRows = all(gaps, 2);
    if any(emptyRows)
        error('patworks:missing:AllVariablesMissing', ...
            ['Calibration sample %d has every variable missing; it cannot ' ...
             'be fitted. Remove it before fitting.'], find(emptyRows, 1));
    end
    means = mean(X, 1, 'omitnan');
    emptyColumns = all(gaps, 1);
    if any(emptyColumns)
        if ~allowEmptyColumns
            error('patworks:missing:AllSamplesMissing', ...
                ['Variable %d is missing in every calibration sample; it ' ...
                 'cannot be imputed. Remove it before fitting.'], find(emptyColumns, 1));
        end
        means(emptyColumns) = mean(X(~gaps));
    end
    filled = X;
    [~, columns] = find(gaps);
    filled(gaps) = means(columns);
end
