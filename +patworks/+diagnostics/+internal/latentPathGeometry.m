function geometry=latentPathGeometry(model)
    %latentPathGeometry - Retain model-owned cumulative diagnostic geometry
    %   G = latentPathGeometry(M) reads fitted factor and metric values.
    %   No reference or query data can alter the returned model geometry.
    %
    %   The squared Mahalanobis statistic follows Hotelling's score-space
    %   formulation. Native PLS divides by its score variances on an N-1
    %   divisor, the definition of patworks.outliers.HotellingT2;
    %   empirical limits avoid a Gaussian/Phase-I/Phase-II coverage claim.
    %   Jackson and Mudholkar (1979), Technometrics 21, 341-349, define Q
    %   after a retained PCA prefix. NIST/SEMATECH, sections 6.3.4.1 and
    %   6.5.4.3, distinguishes covariance metrics from control-limit laws.
    %
    %   See also patworks.diagnostics.latentDiagnostics
    n=size(model.XScores,1);loadings=double(model.XLoadings);fitted=size(loadings,2);
    center=zeros(1,fitted);scale=ones(1,model.NumFeaturesIn);dtype="double";
    if isa(model,'patworks.decomposition.PCA')
        kind="pca";label="PC";count=model.NumComponentsFitted;maximum=fitted;
        origin=double(model.Mean);projection=loadings;
        covariance=diag(double(model.ExplainedVariance));
        definition="Raw PCA scores and fitted sample eigenvalues; no whitening or query recentering.";
    elseif isa(model,'patworks.decomposition.RobustPCA')
        kind="robust-pca";label="PC";count=model.NumComponents;maximum=model.NumComponentsFitted;
        origin=double(model.Mean);projection=loadings;
        covariance=diag(double(model.ExplainedVariance));
        definition="Fitted robust score eigenvalues and robust predictor origin; no classical F limits.";
    elseif isa(model,'patworks.regression.RobustPLS')
        kind="robust-pls";label="LV";count=model.NumComponents;maximum=model.NumComponentsFitted;
        origin=double(model.XMean);projection=double(model.XRotations);
        covariance=double(model.ScoreCovariance);center=double(model.ScoreCenter);
        definition="Fitted robust score center and full leading robust score covariance; no query recentering.";
    elseif isa(model,'patworks.regression.PCR')
        kind="pcr";label="PC";count=model.NumComponents;maximum=model.NumComponentsFitted;
        origin=double(model.XMean);scale=double(model.XScale);projection=loadings;
        covariance=diag(double(model.ExplainedVariance));
        definition="Fitted PCA score sample eigenvalues about the fitted predictor origin.";
        if ~model.FitIntercept
            definition="Quadratic zero-origin score distance using fitted uncentered singular-value second moments /(n-1); not centered-covariance Hotelling inference.";
        end
    else
        kind="pls";label="LV";count=model.NumComponents;maximum=model.MaxStableComponents;
        origin=double(model.XMean);scale=double(model.XStd);projection=double(model.XRotations);
        covariance=diag(double(var(model.XScores,0,1)));dtype=string(model.DType);
        definition="Native PLS raw score squares divided by fitted training-score variances (N-1 divisor, as HotellingT2), at the model origin.";
    end
    count=double(count);maximum=min([double(maximum),fitted,count]);
    covariance=(covariance+covariance.')/2;
    valid=false(1,count);reasons=repmat("Component exceeds the fitted stable path.",1,count);
    diagonal=diag(covariance);diagonal=diagonal(1:maximum);
    tolerance=NaN(1,count);stable=0;factor=[];correlationFactor=[];
    scales=sqrt(diagonal).';eigenvalueMetric=ismember(kind,["pca","robust-pca","pcr"]);
    for component=1:maximum
        block=covariance(1:component,1:component);
        blockDiagonal=diag(block);
        if any(~isfinite(block),'all') || any(blockDiagonal<=0)
            reasons(component:end)="Retained score variance is numerically zero or nonfinite.";break
        end
        % Assess an eigenvalue against its leading prefix, never a later
        % unselected factor. PCA still rejects negligible eigenvalues.
        tolerance(component)=0;
        if eigenvalueMetric
            tolerance(component)=max([n,component,1])*eps(max(blockDiagonal));
            if any(blockDiagonal<=tolerance(component))
                reasons(component:end)="Retained score variance is numerically zero or nonfinite.";break
            end
        end
        % C = D*Correlation*D: standardization preserves the fitted metric
        % while preventing score coordinate units from determining rank.
        prefixScale=scales(1:component);
        correlation=(block./prefixScale.')./prefixScale;
        correlation=(correlation+correlation.')/2;
        [candidate,status]=chol(correlation);
        if status~=0 || rcond(candidate)^2<=max([n,fitted,1])*eps
            reasons(component:end)="Leading fitted score covariance is numerically rank deficient.";break
        end
        correlationFactor=candidate;factor=candidate.*prefixScale;
        stable=component;valid(component)=true;reasons(component)="";
    end
    units=struct('Q',"Squared original estimator-input units after fitted preprocessing", ...
        'T2',"Dimensionless fitted score quadratic distance", ...
        'T2Increment',"Conditional cumulative-prefix increment, not a raw-coordinate contribution");
    geometry=struct('Kind',kind,'ComponentLabel',label,'NumRequestedComponents',count, ...
        'NumComponentsFitted',fitted,'NumStableComponents',stable,'NumTrainingSamples',n, ...
        'NumFeaturesIn',model.NumFeaturesIn,'Mean',origin,'Scale',scale, ...
        'Projection',projection,'Loadings',loadings,'ScoreCenter',reshape(center,1,[]), ...
        'ScoreCovariance',covariance,'ScoreCholesky',factor,'ScoreScales',scales(1:stable), ...
        'ScoreCorrelationCholesky',correlationFactor,'VarianceTolerance',tolerance, ...
        'InputDType',dtype,'ValidComponents',valid,'InvalidReasons',reasons,'Units',units, ...
        'QDefinition',"Squared reconstruction residual after the first a fitted factors; not independent-component Q.", ...
        'T2Definition',definition, ...
        'T2IncrementDefinition',"T2(a)-T2(a-1), computed in conditional Cholesky coordinates; T2(0)=0.", ...
        'References',["https://www.stat.cmu.edu/technometrics/70-79/VOL-21-03/v2103341.pdf", ...
        "https://www.itl.nist.gov/div898/handbook/pmc/section3/pmc341.htm", ...
        "https://www.itl.nist.gov/div898/handbook/pmc/section5/pmc543.htm"]);
end
