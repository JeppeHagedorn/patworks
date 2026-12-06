function [distances,details] = spectralDistance(X,Y,options)
    %spectralDistance - Distances between every pair of spectra in two sets
    %   D = patworks.metrics.spectralDistance(X, Y) returns the n-by-m matrix of
    %   Euclidean distances between the rows of X and the rows of Y; D(i,j)
    %   compares spectrum i of X with spectrum j of Y. Both must have the same
    %   variables in the same order. Use it to find the nearest calibration
    %   spectrum of a new sample, to compare instruments, or as the distance
    %   for sample selection; use patworks.detection.spectralSimilarity for
    %   library matching scores.
    %
    %   [D, DETAILS] = spectralDistance(...) also returns DETAILS with
    %   UndefinedSamples, UndefinedReferences (rows that gave NaN) and, for
    %   Mahalanobis, CalibrationRows and CalibrationRank.
    %
    %   Options:
    %       Method         - "euclidean" (default), "manhattan", "cosine"
    %                        (1 - cosine similarity), "correlation" (1 - Pearson r
    %                        across variables), "spectral-angle" (radians) or
    %                        "mahalanobis"
    %       Calibration    - spectra whose sample covariance defines the
    %                        Mahalanobis metric (required for it, not used otherwise)
    %       Regularization - Mahalanobis only: add R times the largest covariance
    %                        eigenvalue to every eigenvalue (default 0)
    %
    %   Notes:
    %       Cosine, correlation and spectral angle ignore intensity (scale);
    %       correlation also ignores an offset. An all-zero or (for correlation)
    %       flat spectrum gives NaN in its row or column. Mahalanobis with
    %       Regularization=0 needs a full-rank covariance (more calibration
    %       spectra than variables); with typical spectra give a small positive
    %       Regularization. Use calibration rows independent of X and Y.
    %
    %   Example:
    %       d = patworks.datasets.load("beer");
    %       cal = d.role("calibration"); test = d.role("test");
    %       D = patworks.metrics.spectralDistance(test.X, cal.X, Method="spectral-angle");
    %       fprintf("Largest nearest-neighbour angle: %.4f rad\n", max(min(D, [], 2)));
    %
    %   See also patworks.detection.spectralSimilarity,
    %       patworks.modelSelection.selectSamples, patworks.modelSelection.nextReferenceSample
    arguments
        X
        Y
        options.Method (1,1) string {mustBeMember(options.Method, ...
            ["euclidean","manhattan","cosine","correlation","spectral-angle","mahalanobis"])} = "euclidean"
        options.Calibration = []
        options.Regularization (1,1) double {mustBeReal,mustBeFinite,mustBeNonnegative} = 0
    end
    X = patworks.internal.matrix(X);
    Y = patworks.internal.matrix(Y);
    if size(X,2)~=size(Y,2)
        error('patworks:metrics:DistanceWidth','X and Y must contain the same spectral bands in the same order.');
    end
    method = options.Method;
    details = struct('Method',method,'UndefinedSamples',false(size(X,1),1), ...
        'UndefinedReferences',false(size(Y,1),1),'CalibrationRows',0,'CalibrationRank',[], ...
        'Regularization',options.Regularization);
    if method=="mahalanobis"
        geometry = calibrationGeometry(options.Calibration,size(X,2),options.Regularization);
        details.CalibrationRows = size(options.Calibration,1);
        details.CalibrationRank = size(geometry.Basis,2);
    elseif ~isempty(options.Calibration) || options.Regularization~=0
        error('patworks:metrics:DistanceOptions','Calibration and Regularization apply to Mahalanobis distance.');
    end

    directional = ismember(method,["cosine","correlation","spectral-angle"]);
    if directional
        if method=="correlation"
            X = centerAcrossBands(X);
            Y = centerAcrossBands(Y);
        end
        [X,details.UndefinedSamples] = patworks.internal.unitSpectralDirections(X);
        [Y,details.UndefinedReferences] = patworks.internal.unitSpectralDirections(Y);
    end
    % Process one reference at a time to avoid a samples-by-references-by-bands array.
    distances = zeros(size(X,1),size(Y,1));
    for j=1:size(Y,1)
        delta = X-Y(j,:);
        switch method
            case "euclidean"
                distances(:,j) = rowNorm(delta);
            case "manhattan"
                distances(:,j) = sum(abs(delta),2);
            case {"cosine","correlation"}
                % For unit directions 1-dot(u,v) equals half the squared chord.
                distances(:,j) = min(2,0.5*sum(delta.^2,2));
            case "spectral-angle"
                % The half-angle formula preserves resolution near 0 and pi.
                distances(:,j) = 2*atan2(rowNorm(delta),rowNorm(X+Y(j,:)));
            case "mahalanobis"
                overflow = any(isinf(delta),2);
                delta(overflow,:) = X(overflow,:)/2-Y(j,:)/2;
                distances(:,j) = mahalanobisNorm(delta,geometry,overflow);
        end
    end
    distances(details.UndefinedSamples,:) = NaN;
    distances(:,details.UndefinedReferences) = NaN;
end

function Z = centerAcrossBands(X)
    % Binary rescaling preserves small deviations at large offsets.
    [~,exponent] = log2(max(abs(X),[],2));
    Z = X./pow2(exponent-1);
    Z = Z-Z(:,1);
    Z = Z-mean(Z,2);
end

function n = rowNorm(X)
    scale = max(abs(X),[],2);
    overflow = isinf(scale);
    scale(scale==0 | overflow) = 1;
    n = scale.*sqrt(sum((X./scale).^2,2));
end

function geometry = calibrationGeometry(C,bands,ridge)
    if isempty(C)
        error('patworks:metrics:DistanceCalibration','Supply the calibration spectra for Mahalanobis distance.');
    end
    C = patworks.internal.matrix(C);
    if size(C,1)<2 || size(C,2)~=bands
        error('patworks:metrics:DistanceCalibration','Calibration must have at least two rows and the same spectral width.');
    end
    % An unrelated, large constant band must not set the covariance scale.
    % Halve before subtraction only if the original differences overflow.
    differences = C-C(1,:);
    halved = any(isinf(differences),'all');
    if halved, differences = C/2-C(1,:)/2; end
    [~,exponent] = log2(max(abs(differences),[],'all'));
    scaled = differences/pow2(exponent-1);
    [~,s,V] = patworks.decomposition.internal.svdParts(scaled-mean(scaled,1));
    keep = s>max(size(C))*eps(s(1));
    if ~any(keep) || (ridge==0 && nnz(keep)<bands)
        error('patworks:metrics:DistanceCovariance', ...
            'Use varying calibration spectra. Rank-deficient covariance requires positive Regularization.');
    end
    geometry.Basis = V(:,keep);
    geometry.AxisSD = hypot(s(keep)/s(1),sqrt(ridge)).';
    geometry.NullSD = sqrt(ridge);
    geometry.ScaleExponent = exponent-1+double(halved);
    geometry.RelativeScale = s(1)/sqrt(size(C,1)-1);
end

function d = mahalanobisNorm(delta,g,halved)
    % Work in dimensionless coordinates. Carry the input exponent to the
    % final norm so an overflowing raw difference can still yield a finite
    % distance relative to a large calibration SD.
    [~,exponent] = log2(max(abs(delta),[],2));
    unit = delta./pow2(exponent-1);
    projected = unit*g.Basis;
    d = rowNorm(projected./g.AxisSD);
    if size(g.Basis,2)<size(delta,2)
        remainder = unit-projected*g.Basis.';
        d = hypot(d,rowNorm(remainder)/g.NullSD);
    end
    d = pow2(d/g.RelativeScale,exponent-1-g.ScaleExponent+double(halved));
end
