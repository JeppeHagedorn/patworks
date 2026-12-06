function [coefficients, center, halfWidth, singular] = lssFit(cellMeans, levels, numComponents, order)
    %lssFit - Fit the loading polynomials of loading space standardization
    %   [C,CENTER,HALFWIDTH,S] = lssFit(CELLS,LEVELS,A,ORDER) takes the
    %   N-by-p-by-K array CELLS of designed spectra (sample i at temperature
    %   level k in CELLS(i,:,k)) and the K ascending LEVELS. Following Chen,
    %   Morris and Martin (2005) as restated by Chen and Martin (2007, eqs
    %   5-7): the spectra averaged over the levels are decomposed by an
    %   uncentred SVD, Xmean = T*P' with A factors; the loadings at level k
    %   are P(t_k)' = pinv(T)*X(t_k); and a polynomial of degree ORDER in the
    %   scaled temperature z = (t - CENTER)/HALFWIDTH is fitted by least
    %   squares to every loading element. C is p-by-A-by-(ORDER+1) with
    %   C(:,:,d+1) the coefficient of z^d; S holds all singular values of
    %   Xmean. Raises patworks:adaptation:TooManyComponents when A exceeds
    %   the numerical rank of Xmean.
    %
    %   See also patworks.adaptation.internal.lssLoadings,
    %   patworks.adaptation.internal.lssApply
    [sampleCount, numVariables, levelCount] = size(cellMeans);
    [left, singular] = patworks.adaptation.internal.thinSvd(mean(cellMeans, 3));
    available = nnz(singular > max(sampleCount, numVariables)*eps*singular(1));
    if numComponents > available
        error('patworks:adaptation:TooManyComponents', ...
            ['NumComponents (%d) exceeds the rank (%d) of the mean spectra of the ' ...
             'designed samples; measure more distinct samples or lower NumComponents.'], ...
            numComponents, available);
    end
    left = left(:, 1:numComponents);
    retained = singular(1:numComponents);

    center = (levels(1) + levels(end))/2;
    halfWidth = (levels(end) - levels(1))/2;
    scaled = (levels(:) - center)/halfWidth;
    basis = scaled.^(0:order);
    atLevels = zeros(levelCount, numComponents*numVariables);
    for k = 1:levelCount
        current = (left.'*cellMeans(:, :, k))./retained;
        atLevels(k, :) = reshape(current, 1, []);
    end
    fitted = pinv(basis)*atLevels;
    coefficients = permute(reshape(fitted, order + 1, numComponents, numVariables), [3 2 1]);
end
