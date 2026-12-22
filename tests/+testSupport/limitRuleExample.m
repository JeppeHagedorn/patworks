function [model, X, y, probes] = limitRuleExample(kind)
    %limitRuleExample - A latent model and samples that the two T2 and Q limit rules judge differently
    %   [MODEL, X, Y, PROBES] = testSupport.limitRuleExample(KIND) fits KIND
    %   "pls", "pcr" or "pca" (two components, no preprocessing) to 24
    %   synthetic spectra X. Rows of PROBES: (1) only T2 raised, halfway
    %   between its calibration percentile and its F prediction limit; (2)
    %   only Q raised, halfway between its calibration percentile and its
    %   Jackson-Mudholkar limit; (3) the calibration mean; (4) far outside
    %   both. The percentiles are the lower limits here, so the exported
    %   LimitMethod="percentile" flags rows 1 and 2 and "parametric" does not.
    %
    %   See also ExportLimitTest, testSupport.exportCases
    i = (1:24)';
    j = 1:12;
    X = 1 + sin(i/3)*cos(j/3) + .5*cos(1.7*i)*sin(j/4) + .05*sin(i*j);
    y = sin(i/3) + .3*cos(1.7*i);
    switch kind
        case "pls"
            model = fit(patworks.regression.PLS(NumComponents=2), X, y);
        case "pcr"
            model = fit(patworks.regression.PCR(NumComponents=2), X, y);
        otherwise
            model = fit(patworks.decomposition.PCA(NumComponents=2), X);
    end
    % PCR and PCA share the PCA of X, and so their limits.
    reference = model;
    if kind == "pcr"
        reference = fit(patworks.decomposition.PCA(NumComponents=2), X);
    end
    parametric = [fit(patworks.outliers.HotellingT2(reference), X).PredictionLimit, ...
        fit(patworks.outliers.QResiduals(reference), X).CriticalValue];
    centre = mean(X, 1);
    inside = double(model.XLoadings(:, 1)).';         % moves the first score only
    P = double(model.XLoadings);
    % A calibration residual has zero scores: it moves Q only.
    scores = double(model.XScores);
    outside = X(1, :) - centre - scores(1, :)*P.';
    paths = patworks.diagnostics.latentDiagnostics(model, X, XTest=centre + [inside; outside]);
    percentile = [paths.T2Limit(end), paths.QLimit(end)];
    middle = (percentile + parametric)/2;
    steps = sqrt(middle ./ [paths.Test.T2(1, end), paths.Test.Q(2, end)]);
    probes = centre + [steps(1)*inside; steps(2)*outside; zeros(1, 12); 10*steps(1)*inside + 10*steps(2)*outside];
end
