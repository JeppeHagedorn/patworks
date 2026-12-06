function [model, value, featureMetadata] = fitBootstrapModel(kind, template, X, Y, metadata, required)
    %fitBootstrapModel - Fit and extract native latent quantities in fitted feature units
    %   [M, V, F] = fitBootstrapModel(KIND, T, X, Y, META, K) recalibrates the
    %   value object or pipeline and extracts latent factors, coefficients, and VIP.
    %
    %   See also patworks.decomposition.PCA, patworks.regression.PLS

    model = template.fit(X, Y, Metadata=metadata);
    latent = model;
    featureMetadata = metadata;
    if isa(model, 'patworks.Pipeline')
        latent = model.Steps{end};
        for index = 1:numel(model.Steps) - 1
            featureMetadata = model.Steps{index}.transformMetadata(featureMetadata);
        end
    end
    if ~isfield(featureMetadata, 'FeatureNames') || ...
            numel(featureMetadata.FeatureNames) ~= latent.NumFeaturesIn
        error('patworks:modelSelection:FeatureIdentity', ...
            'Preprocessing must expose stable feature identities.');
    end
    featureMetadata.FeatureNames = reshape(string(featureMetadata.FeatureNames), 1, []);

    value = struct();
    if kind == "pca"
        eigenvalues = latent.ExplainedVariance;
        numericalRank = nnz(eigenvalues > max(size(X)) * eps(max(eigenvalues)));
        if numericalRank < required
            error('patworks:modelSelection:RankDeficient', ...
                'A PCA replicate has insufficient numerical rank.');
        end
        keep = min(numericalRank, size(latent.XLoadings, 2));
        value.Loadings = latent.XLoadings(:, 1:keep);
        value.Scores = latent.XScores(:, 1:keep);
        value.VarianceExplained = latent.ExplainedVarianceRatio(1:required);
    else
        if latent.MaxStableComponents < required
            error('patworks:modelSelection:RankDeficient', ...
                'A PLS replicate has insufficient stable components.');
        end
        value.Loadings = latent.XLoadings(:, 1:required);
        value.Weights = latent.XWeights(:, 1:required);
        value.Scores = latent.XScores(:, 1:required);
        value.RegressionCoefficients = latent.Coef.';
        weights = latent.XWeights(:, 1:required);
        weights = weights ./ sqrt(sum(weights.^2, 1));
        explained = sum(latent.XScores(:, 1:required).^2, 1).' .* ...
            (latent.YLoadings(:, 1:required).^2).';
        value.VIP = sqrt(latent.NumFeaturesIn * (weights.^2 * explained) ./ sum(explained, 1));
        value.VarianceExplained = latent.ExplainedXVarianceRatio(1:required);
    end
end
