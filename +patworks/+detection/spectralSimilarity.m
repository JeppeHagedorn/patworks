function [scores,details] = spectralSimilarity(X,targets,options)
    %spectralSimilarity - Compare sample spectra with target spectra
    %   SCORES = spectralSimilarity(X,TARGETS) returns the signed spectral
    %   angle mapper cosine for every row of X against every row of TARGETS.
    %   Columns of both matrices must describe the same spectral variables.
    %
    %   SCORES = spectralSimilarity(...,Method="gsam",Clutter=C) whitens
    %   the samples and targets using the covariance of the rows in C.
    %   Method="ace" first subtracts the clutter mean from both. Supply at
    %   least two clutter spectra. Method="sam" uses only X and TARGETS.
    %
    %   SCORES = spectralSimilarity(...,Regularization=R) uses a diagonal
    %   ridge of R times the largest clutter covariance eigenvalue. The
    %   default R is 0.01. R=0 requires full-rank covariance. For constant
    %   clutter and R>0 the whitening weights are isotropic.
    %
    %   [SCORES,DETAILS] = spectralSimilarity(...) identifies zero-norm
    %   samples and targets after centering. Their cosine is undefined
    %   and their entries in SCORES are NaN. Finite scores range from
    %   -1 for opposite directions to 1 for parallel directions.
    %
    %   See also patworks.metrics.spectralDistance,
    %       patworks.preprocessing.GLSW
    arguments
        X
        targets
        options.Method (1,1) string {mustBeMember(options.Method, ...
            ["sam","gsam","ace"])} = "sam"
        options.Clutter = []
        options.Regularization (1,1) double {mustBeReal,mustBeFinite, ...
            mustBeNonnegative} = 0.01
    end
    X = patworks.internal.matrix(X);
    targets = patworks.internal.matrix(targets);
    nBands = size(X,2);
    if size(targets,2)~=nBands
        error('patworks:detection:SimilarityWidth', ...
            'Targets and observations must share the same spectral columns.');
    end

    center = zeros(1,nBands);
    if options.Method~="sam"
        if isempty(options.Clutter)
            error('patworks:detection:SimilarityClutter', ...
                'GSAM and ACE require a clutter matrix with at least two rows.');
        end
        clutter = patworks.internal.matrix(options.Clutter);
        if size(clutter,1)<2 || size(clutter,2)~=nBands
            error('patworks:detection:SimilarityClutter', ...
                'Clutter must have at least two rows and match the observation width.');
        end
        % Global scaling cancels from the covariance-weighted cosine.
        [~,exponent] = log2(max(abs(clutter),[],'all'));
        scale = pow2(exponent-1);
        scaledClutter = clutter/scale;
        % Subtract an observed row first to preserve exactly constant bands.
        differences = scaledClutter-scaledClutter(1,:);
        meanDifference = mean(differences,1);
        if options.Method=="ace"
            center = mean(clutter,1);
            overflow = ~isfinite(center);
            center(overflow) = (scaledClutter(1,overflow)+meanDifference(overflow))*scale;
            constant = ~any(differences,1);
            center(constant) = clutter(1,constant);
        end
        filter = patworks.preprocessing.GLSW(Center=false);
        filter = filter.fit(differences-meanDifference);
    end

    vectors = [X; targets];
    % Scale each row before centering so finite inputs can span the full
    % numerical range without overflowing a difference or squared norm.
    scales = max(max(abs(vectors),[],2),max(abs(center)));
    scales(scales==0)=1;
    vectors = vectors./scales - center./scales;
    undefined = ~any(vectors,2);
    if options.Method~="sam"
        vectors = whitenDirections(vectors,filter,options.Regularization);
    end
    [directions,zeroDirection] = patworks.internal.unitSpectralDirections(vectors);
    undefined = undefined | zeroDirection;
    n = size(X,1);
    scores = directions(1:n,:)*directions(n+1:end,:).';
    scores = max(-1,min(1,scores));
    undefinedSamples = undefined(1:n);
    undefinedTargets = undefined(n+1:end);
    scores(undefinedSamples,:) = NaN;
    scores(:,undefinedTargets) = NaN;
    if nargout>1
        details = struct('Method',options.Method,'Center',center, ...
            'UndefinedSamples',undefinedSamples,'UndefinedTargets',undefinedTargets);
    end
end

function vectors = whitenDirections(vectors,filter,ridge)
    basis = filter.Basis;
    fullRank = size(basis,2)==size(vectors,2);
    if ridge==0 && ~fullRank
        error('patworks:detection:SingularClutter', ...
            'The clutter covariance is rank deficient. Supply a positive Regularization.');
    end
    if isempty(basis), return; end
    % The leading common factor in an inverse square root cancels when
    % taking angles. SVD coordinates avoid solving normal equations.
    relative = filter.Eigenvalues./max(filter.Eigenvalues);
    if fullRank
        vectors = (vectors*basis)./sqrt(relative.'+ridge);
    else
        coordinates = vectors*basis;
        residual = vectors-coordinates*basis.';
        weights = sqrt(ridge)./sqrt(relative.'+ridge);
        vectors = [coordinates.*weights, residual];
    end
end
