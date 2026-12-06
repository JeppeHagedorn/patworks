function validateSpectralView(view)
    %validateSpectralView - Require fresh deterministic calibration preprocessing
    if ~isa(view, 'patworks.Transformer') || ~isscalar(view) || view.IsFitted || ...
            isa(view, 'patworks.augmentation.Augmenter') || isa(view, 'handle')
        error('patworks:regression:SpectralView', ...
            'Use an unfitted deterministic PATworks preprocessing value.');
    end
    if isprop(view, 'Model') && isobject(view.Model) && ...
            isprop(view.Model, 'IsFitted') && view.Model.IsFitted
        error('patworks:regression:SpectralView', ...
            'A preprocessing view contains an already fitted supporting model.');
    end
    if (isa(view, 'patworks.preprocessing.SavGol') || ...
            isa(view, 'patworks.preprocessing.ModifiedSincFilter')) && view.Dimension == 1
        error('patworks:regression:SpectralView', ...
            'Filter wavelengths (Dimension=2) to predict each specimen independently.');
    end
    if isa(view, 'patworks.Pipeline')
        for k = 1:numel(view.Steps)
            patworks.regression.internal.validateSpectralView(view.Steps{k});
        end
    elseif isa(view, 'patworks.compose.ColumnTransformer')
        for k = 1:size(view.Branches, 1)
            branch = view.Branches{k, 2};
            if isobject(branch) && ~isstring(branch)
                patworks.regression.internal.validateSpectralView(branch);
            end
        end
    end
end
