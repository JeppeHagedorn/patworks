function result = iterativeTargetDetection(X,targets,options)
%iterativeTargetDetection - Screen a reflectance image for known spectra
%   R = patworks.detection.iterativeTargetDetection(X,S) estimates target
%   contributions by jointly fitting the rows of S and an image-specific
%   clutter basis. X is pixels by bands or height by width by bands. S is
%   targets by bands on the same spectral axis. Rows are L1-normalized.
%
%   R = patworks.detection.iterativeTargetDetection(X,S,Mask=ROI) fits and
%   scores the indicated pixels. Rows in R follow MATLAB linear indexing.
%   R.Classifications has one column per target. R.PixelClass combines
%   target decisions, giving unexplained spectral residuals precedence.
%
%   R = patworks.detection.iterativeTargetDetection(...,XAxis=A,XAxisUnits=U)
%   records the ordered band coordinates and units of X and S. Supply
%   the same coordinates when applying R.Model to a new acquisition.
%
%   ClutterComponents selects the uncentered PCA dimension. Method is
%   "els-gls" or "els". MaxCondition bounds the residual covariance
%   condition number for GLS. LowThreshold and HighThreshold are in
%   clutter standard deviations. QConfidence sets the residual limit.
%   See docs/TARGET_DETECTION.md for assumptions and output definitions.
%
%   See also patworks.detection.applyTargetDetection,
%       patworks.detection.spectralSimilarity,
%       patworks.plotting.plotTargetDetection
    arguments
        X {mustBeNumeric,mustBeNonempty,mustBeReal}
        targets
        options.Mask = []
        options.TargetNames string = strings(1,0)
        options.XAxis = []
        options.XAxisUnits (1,1) string = ""
        options.ClutterComponents (1,1) double {mustBeInteger,mustBePositive,mustBeFinite} = 1
        options.Method (1,1) string {mustBeMember(options.Method,["els","els-gls"])} = "els-gls"
        options.MaxCondition (1,1) double {mustBeFinite,mustBeGreaterThanOrEqual(options.MaxCondition,1)} = 10
        options.LowThreshold (1,1) double {mustBeFinite,mustBePositive} = 2.5
        options.HighThreshold (1,1) double {mustBeFinite,mustBePositive} = 5
        options.QConfidence (1,1) double {mustBeGreaterThan(options.QConfidence,0.5),mustBeLessThan(options.QConfidence,1)} = 0.999
        options.MaxIterations (1,1) double {mustBeInteger,mustBeFinite,mustBePositive} = 10
    end
    if options.HighThreshold <= options.LowThreshold
        error('patworks:detection:InvalidThresholds','HighThreshold must exceed LowThreshold.');
    end
    [spectra,roi,imageSize] = patworks.detection.internal.itdSpectra(X,options.Mask);
    targets = patworks.internal.matrix(targets);
    bands = size(spectra,2);
    if size(targets,2) ~= bands
        error('patworks:detection:BandMismatch','X and the target library must have the same bands.');
    end
    nTargets = size(targets,1);
    names = reshape(options.TargetNames,1,[]);
    if isempty(names)
        names = "Target " + (1:nTargets);
    elseif numel(names)~=nTargets || any(ismissing(names) | strlength(strtrim(names))==0) || numel(unique(names))~=nTargets
        error('patworks:detection:InvalidNames','Supply one distinct nonempty name per target row.');
    end
    k = options.ClutterComponents;
    if bands <= k+nTargets || nnz(roi) < k+2
        error('patworks:detection:InsufficientData', ...
            'Provide at least K+2 included pixels and more than K+targets spectral bands.');
    end
    [axis,units] = patworks.detection.internal.itdAxis(options.XAxis,options.XAxisUnits,bands);
    targets = patworks.detection.internal.itdSpectra(targets,[]);
    fitMask = true(size(spectra,1),1);
    potential = false(size(spectra,1),nTargets);
    noCall = false(size(fitMask));
    history = zeros(options.MaxIterations,4);
    reason = "iteration-limit";
    for iteration = 1:options.MaxIterations
        fit = fitScene(spectra,targets,fitMask,options);
        noCall = noCall | fit.NoCall;
        potential = potential | fit.Possible;
        nextMask = ~noCall & ~any(potential,2);
        history(iteration,:) = [nnz(fitMask),nnz(nextMask),nnz(noCall),fit.Model.QLimit];
        if isequal(nextMask,fitMask)
            reason = "stable";
            break
        elseif nnz(nextMask) < k+2
            reason = "insufficient-clutter";
            break
        elseif iteration < options.MaxIterations
            fitMask = nextMask;
        end
    end
    finalRefit = reason=="iteration-limit";
    if finalRefit
        fitMask = nextMask;
        fit = fitScene(spectra,targets,fitMask,options);
        noCall = noCall | fit.NoCall;
        potential = potential | fit.Possible;
    end
    result = patworks.detection.internal.itdResult(fit,roi,imageSize,names,potential,noCall);
    result.DecisionMode = "iterative-scene";
    result.ModelClutterMask = false(size(roi));
    result.ModelClutterMask(roi) = fitMask;
    result.Model = fit.Model;
    result.Model.FormatVersion = 1;
    result.Model.TargetNames = names;
    result.Model.XAxis = axis;
    result.Model.XAxisUnits = units;
    result.History = array2table(history(1:iteration,:),'VariableNames', ...
        {'FittedClutter','RetainedClutter','NoCalls','QLimit'});
    result.Converged = isequal(result.ModelClutterMask,result.ClutterMask);
    if result.Converged, reason = "stable"; end
    result.StopReason = reason;
    result.FinalRefit = finalRefit;
    result.Settings = rmfield(options,{'Mask','TargetNames','XAxis','XAxisUnits'});
end

function fit = fitScene(X,targets,mask,o)
    clutter = X(mask,:);
    [~,s,V] = patworks.decomposition.internal.svdParts(clutter);
    rankTolerance = max(size(clutter))*eps(s(1));
    k = o.ClutterComponents;
    if s(k) <= rankTolerance
        error('patworks:detection:ClutterRank','ClutterComponents exceeds the rank of the retained spectra.');
    end
    P = V(:,1:k);
    directions = zeros(size(X,2),0);
    factors = zeros(0,1);
    if o.Method=="els-gls" && o.MaxCondition>1 && numel(s)>k && s(k+1)>rankTolerance
        % In units of the residual covariance maximum, its eigenvalues
        % are (s_j/s_{k+1})^2. The common whitening scale cancels in GLS.
        ratios = s(k+1:end)/s(k+1);
        use = ratios > 1/sqrt(o.MaxCondition);
        tail = V(:,k+1:end);
        directions = tail(:,use);
        factors = 1./(sqrt(o.MaxCondition)*ratios(use));
    end
    [C,residual,signed,sv] = patworks.detection.internal.itdContributions(X,targets,P,directions,factors);
    % A blank fluctuates on both sides of zero. The nonnegativity
    % constraint on the physical mixture would censor its negative noise.
    mu = mean(signed(mask,:),1);
    sigma = std(signed(mask,:),0,1);
    % Below this resolution, fitting error dominates a clutter SD.
    roundoff = 64*max(size(targets))*eps(max(vecnorm(X,2,2)));
    resolution = roundoff/sv(end);
    scale = max(sigma,resolution);
    qLimit = max(residualLimit(residual(mask,:),o.QConfidence),roundoff^2);
    model = struct('Targets',targets,'ClutterBasis',P,'WhiteningDirections',directions, ...
        'WhiteningFactors',factors,'ClutterMeanContribution',mu,'ClutterSD',sigma, ...
        'ScoreScale',scale,'CoefficientResolution',resolution, ...
        'NullEstimator',"signed-joint-ls",'NetTargetSingularValues',sv, ...
        'LowThreshold',o.LowThreshold,'HighThreshold',o.HighThreshold,'QLimit',qLimit);
    fit = patworks.detection.internal.itdDecisions(model,C,sum(residual.^2,2));
end

function limit = residualLimit(residual,confidence)
    % The uncentered residual second moment models squared distance to zero.
    s = svd(residual,'econ');
    if s(1)==0
        limit = 0;
        return
    end
    eigenvalues = (s/s(1)).^2;
    [limit,shape] = patworks.outliers.internal.jacksonMudholkar(eigenvalues,confidence);
    if shape<=0 || ~isfinite(limit) || limit<=0
        % A two-moment scaled chi-square remains defined for this spectrum.
        first = sum(eigenvalues);
        second = sum(eigenvalues.^2);
        limit = second/first*patworks.outliers.internal.chiSquareQuantile(confidence,first^2/second);
    end
    limit = limit*(s(1)^2/size(residual,1));
end
