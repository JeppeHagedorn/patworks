function [domain,reference] = exportDomain(model,X,metadata,confidence,limitMethod,probes,probeMetadata)
    % Apply the fitted prefix, then retain only latent maps and aggregate
    % calibration statistics. Neither new rows nor probes enter the limits.
    % LIMITMETHOD "percentile" takes the T2 and Q limits from the
    % calibration distances, "parametric" from the MATLAB detectors (the
    % limits of a new sample). The leverage limit is always a percentile.
    domain = [];
    reference = [];
    if isempty(X)
        if ~isempty(fieldnames(metadata)) || confidence~=0.95 || ...
                limitMethod~=patworks.io.internal.defaultLimitMethod()
            error('patworks:io:ExportCalibration','Supply CalibrationX with CalibrationMetadata, Confidence or LimitMethod.');
        end
        return
    end
    estimator = model;
    if isa(model,'patworks.Pipeline')
        estimator = model.Steps{end};
    end
    if ~ismember(string(class(estimator)),["patworks.regression.PLS", ...
            "patworks.regression.PCR","patworks.decomposition.PCA"])
        error('patworks:io:ExportDomain','Domain checks require terminal PLS, PCR or PCA.');
    end
    validateattributes(X,{'double'},{'real','nonsparse','2d','ncols',model.NumFeaturesIn}, ...
        'patworks.io.exportModel','CalibrationX');
    X = completeCalibration(model,estimator,X);
    n = size(X,1);
    a = size(estimator.XScores,2);
    if n~=size(estimator.XScores,1) || a==0 || n<=a
        error('patworks:io:ExportCalibration', ...
            'Supply the original fitting rows in training order, with more rows than fitted factors.');
    end
    d = patworks.diagnostics.latentDiagnostics(model,X,Metadata=metadata,Components=1:a, ...
        XTest=probes,TestMetadata=probeMetadata,Confidence=confidence);
    g = d.Geometry;
    if ~all(d.ValidComponents) || a~=g.NumRequestedComponents
        error('patworks:io:ExportDomain', ...
            'The full latent path is unstable. Fit fewer components before exporting diagnostics.');
    end
    scores = d.Calibration.Scores;
    patworks.diagnostics.internal.checkCalibrationRows(scores,estimator.XScores,eps, ...
        max(n,g.NumFeaturesIn),'CalibrationX must reproduce every training score in the fitted order.');
    % h = 1/n + || (score - centre) * V / S ||^2. Factor centred
    % scores directly to avoid forming or inverting the normal equations.
    center = mean(scores,1);
    [~,s,v] = svd(scores-center,'econ');
    singular = diag(s);
    if singular(end)<=max(size(scores))*eps(singular(1))
        error('patworks:io:ExportDomain','Centred fitted scores are rank deficient.');
    end
    leverageMap = v./singular.';
    leverage = 1/n + sum(((scores-center)*leverageMap).^2,2);
    hLimit = patworks.outliers.internal.linearPercentile(leverage,confidence);
    limits = [d.T2Limit(end),d.QLimit(end),hLimit];
    rules = ["calibration-percentile","calibration-percentile","calibration-percentile"];
    meaning = "A flag requests review. Calibration percentiles give no future coverage guarantee.";
    if limitMethod=="parametric"
        limits(1:2) = parametricLimits(model,estimator,X,metadata,confidence,a);
        rules(1:2) = ["F-prediction","Jackson-Mudholkar"];
        meaning = "A flag requests review. The T2 and Q limits are those MATLAB applies to new samples; " + ...
            "they assume normal scores and residuals. The leverage limit is a calibration percentile.";
    end
    if any(~isfinite([leverageMap(:);limits(:)]))
        error('patworks:io:ExportDomain','Nonfinite leverage map or calibration limits.');
    end
    summary = struct('Components',a,'CalibrationRows',n,'Confidence',confidence, ...
        'LimitMethod',limitMethod,'T2Limit',limits(1),'QLimit',limits(2), ...
        'LeverageLimit',limits(3),'T2LimitRule',rules(1),'QLimitRule',rules(2), ...
        'LeverageLimitRule',rules(3),'QUnits',g.Units.Q,'T2Definition',g.T2Definition, ...
        'Interpretation',meaning);
    % Text that both generated languages carry next to the limits.
    note = string(sprintf("Limits at confidence %.17g: T2 %.17g (%s), Q %.17g (%s), leverage %.17g (%s).", ...
        confidence,limits(1),rules(1),limits(2),rules(2),limits(3),rules(3)));
    domain = struct('Mean',g.Mean,'Scale',g.Scale,'Projection',g.Projection(:,1:a), ...
        'Loadings',g.Loadings(:,1:a),'ScoreScale',g.ScoreScales,'Center',center, ...
        'LeverageMap',leverageMap,'Limits',limits,'Summary',summary,'LimitNote',note);
    if ~isempty(probes)
        % Independent thin QR reference avoids squaring the condition number.
        [~,r] = qr(scores-center,0);
        h = 1/n + sum(((d.Test.Scores-center)/r).^2,2);
        calculated = 1/n + sum(((d.Test.Scores-center)*leverageMap).^2,2);
        if any(~isfinite(h)) || any(abs(h-calculated)>1e-10*(1+abs(h)))
            error('patworks:io:ExportDomain','Leverage is numerically unstable on these probes.');
        end
        metrics = [d.Test.T2(:,end),d.Test.Q(:,end),h];
        if any(~isfinite(metrics),'all')
            error('patworks:io:ExportDomain','Probe distances exceed the finite numeric range.');
        end
        flags = metrics>limits;
        reference = [metrics,repmat(limits,size(metrics,1),1),flags,any(flags,2)];
    end
end

function limits = parametricLimits(model,estimator,X,metadata,confidence,a)
    % The limits HotellingT2, QResiduals, sampleDiagnostics and the app
    % windows apply to a new sample, from the same code. The fitted prefix
    % is applied first: it may fill the NaN of X, which the detectors refuse.
    if isa(model,'patworks.Pipeline')
        X = patworks.outliers.internal.applyPrefix(X,model.Steps(1:end-1),metadata);
    end
    if isa(estimator,'patworks.regression.PCR')
        if ~estimator.FitIntercept
            error('patworks:io:ExportLimit', ...
                ['LimitMethod="parametric" needs centred scores, so a PCR with FitIntercept=false ' ...
                 'has no parametric T2 limit. Refit with FitIntercept=true or use LimitMethod="percentile".']);
        end
        latent = patworks.diagnostics.internal.pcrLatent(estimator,X,[],confidence,struct());
        limits = [latent.T2PredictionLimit,latent.QCritical];
    else
        t2 = fit(patworks.outliers.HotellingT2(estimator,Confidence=confidence),X);
        q = fit(patworks.outliers.QResiduals(estimator,Confidence=confidence),X);
        if t2.NumInformativeComponents~=a
            error('patworks:io:ExportLimit', ...
                ['The parametric T2 limit counts %d of the %d components; the others have no score ' ...
                 'variance. Fit fewer components.'],t2.NumInformativeComponents,a);
        end
        limits = [t2.PredictionLimit,q.CriticalValue];
    end
    if ~isfinite(limits(1))
        error('patworks:io:ExportLimit', ...
            ['The parametric T2 limit is undefined for %d calibration rows and %d components. ' ...
             'Fit fewer components or use more calibration rows.'],size(X,1),a);
    end
    if ~isfinite(limits(2)) || limits(2)<=0
        error('patworks:io:ExportLimit', ...
            ['The parametric Q limit is undefined: the %d components leave no residual variation in ' ...
             'the %d calibration rows. Fit fewer components, use more calibration rows or use ' ...
             'LimitMethod="percentile".'],a,size(X,1));
    end
end

function X = completeCalibration(model,estimator,X)
    % Raw training rows may hold NaN in two documented cases: a pipeline
    % that starts with a FittedImputer (its fitted prefix fills them) and a
    % bare MissingX="em" model, whose fitted scores come from the completed
    % matrix X(MissingIndices) = ImputedValues.
    gaps = isnan(X);
    if any(isinf(X),'all')
        error('patworks:io:ExportCalibration','CalibrationX must not contain Inf.');
    end
    if ~any(gaps,'all')
        return
    end
    steps = {};
    if isa(model,'patworks.Pipeline')
        steps = model.Steps;
        if isa(steps{1},'patworks.io.FeatureSchema')
            steps = steps(2:end);
        end
    end
    if ~isempty(steps) && isa(steps{1},'patworks.preprocessing.FittedImputer')
        return
    end
    if ~isa(model,'patworks.Pipeline') && isprop(estimator,'MissingX') && ...
            estimator.MissingX=="em" && size(X,1)==size(estimator.XScores,1) && ...
            isequal(find(gaps),sort(double(estimator.MissingIndices(:))))
        X(double(estimator.MissingIndices)) = double(estimator.ImputedValues);
        return
    end
    error('patworks:io:ExportCalibrationMissing', ...
        ['CalibrationX contains NaN. Keep NaN only for a pipeline that starts with a ' ...
         'FittedImputer, or for a bare MissingX="em" model at exactly the entries fit ' ...
         'imputed (they are completed with ImputedValues). A pipeline that imputes ' ...
         'inside a later MissingX="em" step cannot be checked from raw rows.']);
end
