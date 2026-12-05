function kind = modelKind(model)
    %modelKind - Identify explicitly supported native latent models
    kind = "";
    if isa(model,'patworks.decomposition.RotatedPredictor')
        kind = model.ModelKind;
    elseif isa(model,'patworks.decomposition.PCA') || ...
            isa(model,'patworks.decomposition.RotatedPCA') || isa(model,'patworks.decomposition.SparsePCA')
        kind = "pca";
    elseif isa(model,'patworks.regression.PLS')
        kind = "pls";
    end
end
