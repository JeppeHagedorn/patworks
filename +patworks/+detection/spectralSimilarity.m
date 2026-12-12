function [scores,details] = spectralSimilarity(X,targets,options)
    %spectralSimilarity - Cosine similarity of spectra to target spectra (SAM, GSAM, ACE)
    %   SCORES = patworks.detection.spectralSimilarity(X, TARGETS) returns the
    %   N-by-T cosine of the angle between every spectrum in X and every
    %   target spectrum (spectral angle mapper, SAM): 1 for the same shape, 0
    %   for unrelated, -1 for opposite. Intensity does not matter. Use it to
    %   match spectra against a library one target at a time; use
    %   iterativeTargetDetection when targets are mixed with a background.
    %
    %   Inputs:
    %       X       - spectra (rows = spectra)
    %       TARGETS - target spectra on the same variables
    %
    %   Options:
    %       Method         - "sam" (default), "gsam" (whiten X and TARGETS with
    %                        the clutter covariance first) or "ace" (also
    %                        subtract the clutter mean: adaptive cosine estimator)
    %       Clutter        - background spectra, at least two rows; required
    %                        for "gsam" and "ace"
    %       Regularization - ridge added to the clutter covariance, as a
    %                        fraction of its largest eigenvalue (0.01; 0
    %                        needs full-rank clutter)
    %
    %   Second output DETAILS (struct): Method, Center (subtracted clutter
    %   mean), UndefinedSamples, UndefinedTargets (zero-norm spectra, whose
    %   scores are NaN).
    %
    %   References:
    %       Kruse, F.A. et al. (1993). The spectral image processing system
    %         (SIPS): interactive visualization and analysis of imaging
    %         spectrometer data. Remote Sens. Environ. 44, 145-163 (SAM).
    %       Kraut, S. and Scharf, L.L. (1999). The CFAR adaptive subspace
    %         detector is a scale-invariant GLRT. IEEE Trans. Signal Process. 47,
    %         2538-2541 (ACE).
    %       Method="ace" returns the signed cosine, whose square is the
    %       published ACE statistic.
    %
    %   Example:
    %       d = patworks.datasets.load("beer");
    %       cal = d.role("calibration"); test = d.role("test");
    %       sam = patworks.detection.spectralSimilarity(test.X, mean(cal.X, 1));
    %       gsam = patworks.detection.spectralSimilarity(test.X, mean(cal.X, 1), Method="gsam", Clutter=cal.X);
    %       disp([min(sam) min(gsam)])
    %
    %   See also patworks.metrics.spectralDistance, patworks.preprocessing.GLSW,
    %   patworks.detection.iterativeTargetDetection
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
