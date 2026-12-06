function result = iterativeTargetDetection(X,targets,options)
    %iterativeTargetDetection - Find known materials in a spectral image (target detection)
    %   R = patworks.detection.iterativeTargetDetection(X, S) fits every target
    %   spectrum in S together with a background (clutter) basis learned from
    %   the image X itself, and labels each pixel "detected", "possible",
    %   "no-call" (a residual the model cannot explain) or "clutter". Pixels
    %   that look like targets leave the background and the fit is repeated
    %   until the background is stable. Use it to screen an image for known
    %   materials; use applyTargetDetection to score a new image with the
    %   fitted R.Model, and spectralSimilarity for a single SAM/ACE score per
    %   spectrum and target.
    %
    %   Inputs:
    %       X - pixels-by-bands matrix or height-by-width-by-bands cube
    %       S - targets-by-bands reference spectra on the same bands and in
    %           the same units as X; every row is L1-normalized, like X
    %
    %   Options:
    %       TargetNames       - one distinct name per target ("Target 1", ...)
    %       ClutterComponents - number of background directions K (1); extra
    %                           components can absorb target signal
    %       LowThreshold, HighThreshold - one-sided score limits in clutter
    %                           SDs for "possible" (2.5) and "detected" (5)
    %       Confidence        - quantile of the residual (Q) limit (0.999)
    %       Method            - "els-gls" (default; weight bands by the
    %                           residual clutter covariance) or "els"
    %       MaxCondition      - largest condition number of that covariance
    %                           (10; 1 gives equal weights)
    %       MaxIterations     - maximum clutter-removal passes (10)
    %       Mask              - logical pixel mask; only these pixels are fitted
    %                           and scored ([] = all)
    %       Axis, AxisUnits   - band coordinates and units, recorded in the
    %                           model (Model.XAxis, Model.XAxisUnits) and
    %                           checked by applyTargetDetection
    %
    %   Result (struct; one row per pixel in MATLAB linear order):
    %       Classifications - pixels-by-targets labels
    %       PixelClass      - combined label; "no-call" overrides detections
    %       Scores          - standardized target coefficients (clutter SDs)
    %       Contributions   - nonnegative coefficients of the L1-normalized
    %                         targets (not mass fractions)
    %       QResiduals, QLimit - weighted squared residual and its limit
    %       Model           - fitted detector for applyTargetDetection
    %       ImageSize, TargetNames, ClutterMask, ModelClutterMask, History,
    %       Converged, StopReason (also as TerminationReason), FinalRefit, DecisionMode, Settings
    %
    %   Notes:
    %       Thresholds are screening settings; check false alarms on separate
    %       blank acquisitions before you trust them. Excluded pixels are
    %       labelled "excluded" with NaN diagnostics.
    %       Gallagher and Watson; Forland, Gallagher and Johnson (2025), J.
    %       Appl. Remote Sens. Guide: docs/TARGET_DETECTION.md.
    %       The Confidence default 0.999 is higher than the usual 0.95: the
    %       Q limit screens every pixel of an image.
    %       QConfidence=, XAxis= and XAxisUnits= are deprecated aliases of
    %       Confidence=, Axis= and AxisUnits= (warn once per session);
    %       R.Settings keeps QConfidence next to Confidence.
    %
    %   Example:
    %       rng(0); x = linspace(0, 1, 60);
    %       target = exp(-((x - 0.4)/0.05).^2);
    %       cube = reshape(1 + 0.3*x, 1, 1, []) .* (0.8 + 0.4*rand(20, 20)) + 0.002*randn(20, 20, 60);
    %       cube(5:8, 5:8, :) = cube(5:8, 5:8, :) + 0.3*reshape(target, 1, 1, []);
    %       r = patworks.detection.iterativeTargetDetection(cube, target, TargetNames="A");
    %       fprintf("%d pixels detected (16 planted), stop: %s\n", nnz(r.PixelClass == "detected"), r.StopReason);
    %       fig = patworks.plotting.plotTargetDetection(r, Visible="off");
    %       close(fig);
    %
    %   See also patworks.detection.applyTargetDetection,
    %   patworks.detection.scoreTargetTiles, patworks.detection.spectralSimilarity,
    %   patworks.plotting.plotTargetDetection
    arguments
        X {mustBeNumeric,mustBeNonempty,mustBeReal}
        targets
        options.Mask = []
        options.TargetNames string = strings(1,0)
        options.Axis = []
        options.XAxis   % deprecated alias of Axis
        options.AxisUnits (1,1) string = ""
        options.XAxisUnits (1,1) string   % deprecated alias of AxisUnits
        options.ClutterComponents (1,1) double {mustBeInteger,mustBePositive,mustBeFinite} = 1
        options.Method (1,1) string {mustBeMember(options.Method,["els","els-gls"])} = "els-gls"
        options.MaxCondition (1,1) double {mustBeFinite,mustBeGreaterThanOrEqual(options.MaxCondition,1)} = 10
        options.LowThreshold (1,1) double {mustBeFinite,mustBePositive} = 2.5
        options.HighThreshold (1,1) double {mustBeFinite,mustBePositive} = 5
        options.Confidence (1,1) double {mustBeGreaterThan(options.Confidence,0.5),mustBeLessThan(options.Confidence,1)} = 0.999
        options.QConfidence (1,1) double {mustBeGreaterThan(options.QConfidence,0.5),mustBeLessThan(options.QConfidence,1)}   % deprecated alias of Confidence
        options.MaxIterations (1,1) double {mustBeInteger,mustBeFinite,mustBePositive} = 10
    end
    options = patworks.internal.deprecatedOption(options, "XAxis", "Axis", "patworks.detection.iterativeTargetDetection", []);
    options = patworks.internal.deprecatedOption(options, "XAxisUnits", "AxisUnits", "patworks.detection.iterativeTargetDetection", "");
    options = patworks.internal.deprecatedOption(options, "QConfidence", "Confidence", "patworks.detection.iterativeTargetDetection", 0.999);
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
    [axis,units] = patworks.detection.internal.itdAxis(options.Axis,options.AxisUnits,bands);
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
    result.TerminationReason = reason;
    result.FinalRefit = finalRefit;
    result.Settings = rmfield(options,{'Mask','TargetNames','Axis','AxisUnits'});
    result.Settings.QConfidence = options.Confidence;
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
    qLimit = max(residualLimit(residual(mask,:),o.Confidence),roundoff^2);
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
