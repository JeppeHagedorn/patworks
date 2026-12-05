function [spectra,roi,imageSize] = itdSpectra(X,mask)
    %itdSpectra - Unfold a scene and normalize included spectra by L1 norm
    imageSize = [];
    if issparse(X) || ndims(X)>3
        error('patworks:detection:InvalidImage','Use a dense matrix or a spatial-by-spectral cube.');
    elseif ismatrix(X)
        rows = X;
    else
        imageSize = [size(X,1),size(X,2)];
        rows = reshape(X,[],size(X,3));
    end
    if isempty(mask)
        roi = true(size(rows,1),1);
    elseif islogical(mask) && numel(mask)==size(rows,1) && ...
            (isvector(mask) || isequal(size(mask),imageSize))
        roi = mask(:);
    else
        error('patworks:detection:InvalidMask','Mask must be a logical pixel vector or match the spatial dimensions.');
    end
    if ~any(roi)
        spectra = zeros(0,size(rows,2));
        return
    end
    spectra = patworks.internal.matrix(rows(roi,:));
    % Scale first so finite inputs always have a representable L1 norm.
    largest = max(abs(spectra),[],2);
    if any(largest==0)
        error('patworks:detection:ZeroSpectrum','A target or included pixel has zero L1 norm.');
    end
    spectra = spectra./largest;
    spectra = spectra./sum(abs(spectra),2);
end
