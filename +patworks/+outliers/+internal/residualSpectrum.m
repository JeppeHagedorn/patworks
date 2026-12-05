function residual = residualSpectrum(X, estimator)
    %residualSpectrum - Subtract the decoded original-unit model spectrum
    scores = estimator.transform(X);
    residual = X-estimator.inverseTransform(scores);
end
