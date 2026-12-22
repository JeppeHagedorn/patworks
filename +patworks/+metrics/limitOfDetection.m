function result=limitOfDetection(model,X,Y,options)
    %limitOfDetection - Estimate detection and quantitation limits of a PLS, PCR or MLR model
    %   R = patworks.metrics.limitOfDetection(MODEL, X, Y) estimates the limit
    %   of detection (LOD) and of quantitation (LOQ) of a fitted multivariate
    %   calibration from its calibration spectra X and reference values Y,
    %   following Allegrini and Olivieri (2014), Anal. Chem. Multivariate
    %   limits depend on the sample background, so the result is an interval
    %   (LODMin to LODMax) rather than one number. Use it to state the low end
    %   of the working range; for a univariate signal with blanks use
    %   patworks.validation.assessMethodPerformance (Role="blank").
    %
    %   Inputs:
    %       MODEL - fitted native PLS, PCR or MLR, or a fitted Pipeline ending in
    %               one (the preprocessing is applied; limits refer to the
    %               preprocessed spectra); PLSDA is not accepted
    %       X, Y  - the calibration matrices the model was fitted on (numeric)
    %
    %   Options:
    %       Multiplier         - k in LOD = k * SD (default 3.3); [] derives k from
    %                            Alpha and Beta
    %       Alpha, Beta        - false-positive and false-negative probabilities when
    %                            Multiplier=[] (default 0.05 each)
    %       LOQFactor          - LOQ = LOQFactor * LOD (default 10/3.3)
    %       SpectralVariance   - spectral noise variance (default: calibration
    %                            reconstruction residual sum of squares over
    %                            (n-1-A)*(p-A); required for MLR)
    %       BlankSpectra       - blank spectra to estimate the spectral variance from
    %       ResponseVariance   - reference-error variance, scalar or one per response
    %                            (default: calibration residual SSE / residual df)
    %       CVPredictions      - cross-validated predictions of Y; their MSE is used
    %                            as the response variance instead
    %       XTest, YTest       - independent test set; adds
    %                            TestPseudounivariateLOD
    %       Response           - responses to report (default all)
    %       Legacy             - true uses the older average-leverage and
    %                            test-residual conventions; needs BlankSpectra and a
    %                            test set (default false)
    %       Metadata, BlankMetadata, TestMetadata - metadata passed to the Pipeline
    %                            for X, BlankSpectra and XTest
    %
    %   Result (one column per reported response):
    %       LODMin, LODMax           - detection-limit interval (response units)
    %       LOQMin, LOQMax           - quantitation-limit interval
    %       PseudounivariateLOD/LOQ  - limit from the predicted-vs-reference line
    %       Sensitivity              - 1 / norm of the regression vector
    %       AnalyticalSensitivity    - Sensitivity / spectral noise SD
    %       Defined, Reasons         - whether the limits exist, and why not
    %       SpectralVariance, ResponseVariance and their ...Source fields,
    %       Leverage, GeometryRank, Multiplier
    %
    %   Notes:
    %       No cross-validation is run: the default response variance comes from
    %       the calibration fit and is optimistic; pass CVPredictions (e.g.
    %       crossValidate's OutOfFoldPredictions) for a realistic one. The model
    %       must be centered (have an intercept).
    %       Allegrini and Olivieri take the instrumental noise variance as
    %       given. Estimated from the calibration residuals E (n rows, p
    %       variables, A latent variables, centred), it is
    %       sum(E(:).^2)/((n-1-A)*(p-A)): fitting the mean and the A
    %       components removes those degrees of freedom, as in the pooled
    %       residual SD of SIMCA (Wold 1978, Technometrics 20, 397-405).
    %       Blank residuals are averaged
    %       over all their entries.
    %       Alpha and Beta hold for a sample judged detected above LOD/2
    %       (Alpha = Beta), when the model is unbiased at low levels, the
    %       errors are normal and independent and the noise variance is
    %       right. A noise SD that is too small raises both error rates:
    %       check them on independent blanks and low-level samples. LODMin
    %       to LODMax spans the sample backgrounds; it is not a confidence
    %       interval.
    %
    %   Example:
    %       d = patworks.datasets.load("beer");
    %       cal = d.role("calibration");
    %       model = fit(patworks.regression.PLS(NumComponents=4), cal.X, cal.Y);
    %       r = patworks.metrics.limitOfDetection(model, cal.X, cal.Y);
    %       fprintf("LOD between %.2f and %.2f\n", r.LODMin, r.LODMax);
    %
    %   See also detectionPerformance, patworks.regression.PLS,
    %       patworks.validation.assessMethodPerformance
    arguments
        model
        X {mustBeNumeric,mustBeReal,mustBeFinite,mustBeNonempty}
        Y {mustBeNumeric,mustBeReal,mustBeFinite,mustBeNonempty}
        options.SpectralVariance {mustBeNumeric,mustBeReal,mustBeFinite,mustBeNonnegative}=[]
        options.ResponseVariance {mustBeNumeric,mustBeReal,mustBeFinite,mustBeNonnegative}=[]
        options.CVPredictions {mustBeNumeric,mustBeReal,mustBeFinite}=[]
        options.BlankSpectra {mustBeNumeric,mustBeReal,mustBeFinite}=[]
        options.XTest {mustBeNumeric,mustBeReal,mustBeFinite} = []
        options.YTest {mustBeNumeric,mustBeReal,mustBeFinite} = []
        options.Multiplier {mustBeNumeric,mustBeReal,mustBeFinite,mustBePositive}=3.3
        options.Alpha (1,1) {mustBeNumeric,mustBeReal,mustBeFinite,mustBeGreaterThan(options.Alpha,0),mustBeLessThan(options.Alpha,1)}=.05
        options.Beta (1,1) {mustBeNumeric,mustBeReal,mustBeFinite,mustBeGreaterThan(options.Beta,0),mustBeLessThan(options.Beta,1)}=.05
        options.LOQFactor (1,1) {mustBeNumeric,mustBeReal,mustBeFinite,mustBePositive}=10/3.3
        options.Response {mustBeNumeric,mustBeReal,mustBeFinite,mustBeInteger,mustBePositive} = []
        options.Legacy (1,1) {mustBeA(options.Legacy,'logical')}=false
        options.Metadata (1,1) {mustBeA(options.Metadata,'struct')}=struct()
        options.BlankMetadata (1,1) {mustBeA(options.BlankMetadata,'struct')}=struct()
        options.TestMetadata (1,1) {mustBeA(options.TestMetadata,'struct')}=struct()
    end
    X=patworks.internal.matrix(X);Y=patworks.internal.matrix(Y);
    [estimator,Z]=terminal(model,X,options.Metadata);
    accepted=isa(estimator,'patworks.regression.PLS') && ~isa(estimator,'patworks.classification.PLSDA') || ...
        isa(estimator,'patworks.regression.PCR') || isa(estimator,'patworks.regression.MLR');
    if ~accepted,error('patworks:metrics:LODModel','Use a fitted native PLS, PCR or MLR model, optionally in a Pipeline.');end
    n=size(X,1);q=size(Y,2);p=size(Z,2);
    if n~=size(Y,1) || n<3 || size(estimator.Coef,1)~=q
        error('patworks:metrics:LODCalibration','Supply matching calibration rows and all fitted response columns.');
    end
    prediction=patworks.internal.matrix(predict(model,X,Metadata=options.Metadata));
    [scores,residuals,hasIntercept]=geometry(estimator,Z);
    if ~hasIntercept
        error('patworks:metrics:LODCenteredModel','The detection-limit equations require a centered model with an intercept.');
    end
    % Orthonormal basis U of the centred calibration scores (numerical rank
    % r, the usual max(size)*eps(max singular value) cut) and the leverage
    % h_i = ||U(i,:)||^2 of every calibration sample (without the 1/n).
    centeredScores=double(scores)-mean(double(scores),1);[U,D,~]=svd(centeredScores,'econ');d=diag(D);
    r=sum(d>max(size(centeredScores))*eps(max(d,[],'omitnan')));
    leverage=sum(U(:,1:r).^2,2);
    multiplier=options.Multiplier;
    % k = z_(1-alpha) + z_(1-beta), with z_(1-p) = sqrt(2)*erfcinv(2p) the
    % upper standard normal quantile (k = 3.29 for alpha = beta = 0.05).
    % Forming 1-p first would lose a small p to rounding.
    if isempty(multiplier),multiplier=sqrt(2)*(erfcinv(2*options.Alpha)+erfcinv(2*options.Beta));end
    if ~isscalar(multiplier) || ~isfinite(multiplier) || multiplier<=0
        error('patworks:metrics:LODMultiplier','The specified or probability-derived multiplier must be positive and finite.');
    end
    vx=options.SpectralVariance;vxsource="value";
    if isempty(vx)
        if isa(estimator,'patworks.regression.MLR')
            error('patworks:metrics:LODInstrumentVariance','Supply SpectralVariance for MLR; its predictor fit does not identify instrument noise.');
        end
        E=residuals;vxsource="calibration-residual";
        if ~isempty(options.BlankSpectra)
            [~,blank]=terminal(model,patworks.internal.matrix(options.BlankSpectra),options.BlankMetadata);
            [~,E]=geometry(estimator,blank);vxsource="blank-residual";
        end
        % Legacy: the older convention, the mean column variance of the
        % blank residuals.
        if options.Legacy
            if isempty(options.BlankSpectra),error('patworks:metrics:LODLegacy','Legacy mode requires BlankSpectra and independent YTest/XTest.');end
            vx=mean(var(E,0,1));vxsource="legacy-test-column-variance";
        elseif vxsource=="calibration-residual"
            % The calibration residuals have lost the mean and the r latent
            % variables: (n-1-r)*(p-r) degrees of freedom (Wold 1978).
            residualDegrees=(n-1-r)*(p-r);
            if residualDegrees<=0
                error('patworks:metrics:LODInstrumentVariance', ...
                    'The calibration residuals have no degrees of freedom; supply SpectralVariance or BlankSpectra.');
            end
            vx=sum(E(:).^2)/residualDegrees;
        else,vx=mean(E(:).^2);end % blank residuals: mean over all entries
    end
    if ~isscalar(vx),error('patworks:metrics:LODInstrumentVariance','SpectralVariance must be one scalar in estimator-input squared units.');end
    vy=options.ResponseVariance;vysource="value";
    testPrediction=[];
    if ~isempty(options.XTest)
        testPrediction=predict(model,options.XTest,Metadata=options.TestMetadata);
        if ~isequal(size(testPrediction),size(options.YTest))
            error('patworks:metrics:LODTestResponses','Supply one complete YTest matrix matching XTest.');
        end
    elseif ~isempty(options.YTest)
        error('patworks:metrics:LODTestResponses','YTest requires XTest.');
    end
    if isempty(vy)
        % Legacy: the variance of the test-set prediction errors.
        if options.Legacy
            if isempty(testPrediction),error('patworks:metrics:LODLegacy','Legacy mode requires independent test predictions and references.');end
            vy=var(options.YTest-testPrediction,0,1);vysource="legacy-test-residual";
        elseif ~isempty(options.CVPredictions)
            if ~isequal(size(options.CVPredictions),size(Y)),error('patworks:metrics:LODCVPredictions','CVPredictions must match calibration responses.');end
            vy=mean((Y-options.CVPredictions).^2,1);vysource="cv";
        else
            dof=n-r-double(hasIntercept);
            if dof<=0,error('patworks:metrics:LODResponseVariance','The fit has no residual degrees of freedom; supply ResponseVariance or CVPredictions.');end
            vy=sum((Y-prediction).^2,1)/dof;vysource="calibration-residual";
        end
    end
    if isscalar(vy),vy=repmat(vy,1,q);end
    if ~isvector(vy) || numel(vy)~=q,error('patworks:metrics:LODResponseVariance','ResponseVariance must be scalar or one value per fitted response.');end
    vy=reshape(vy,1,[]);columns=options.Response;
    if isempty(columns),columns=1:q;end
    if ~isvector(columns) || any(columns>q) || numel(unique(columns))~=numel(columns)
        error('patworks:metrics:LODResponseColumns','Response must contain unique fitted response indices.');
    end
    columns=reshape(double(columns),1,[]);count=numel(columns);blank=nan(1,count);
    result=struct('LODMin',blank,'LODMax',blank,'LOQMin',blank,'LOQMax',blank, ...
        'PseudounivariateLOD',blank,'PseudounivariateLOQ',blank,'TestPseudounivariateLOD',blank, ...
        'H0Min',blank,'H0Max',blank,'PseudoH0',blank,'TestPseudoH0',blank,'Sensitivity',blank,'AnalyticalSensitivity',blank, ...
        'SpectralVariance',double(vx),'ResponseVariance',vy(columns), ...
        'PseudoVariance',blank,'PseudoSlope',blank,'Defined',false(1,count),'Reasons',strings(1,count));
    % Allegrini & Olivieri (2014) limits for each response:
    %   LOD = k*sqrt(SEN^-2*var_x*(1 + h0) + h0*var_y),  SEN = 1/||b||,
    % with b the regression vector, var_x the spectral noise variance,
    % var_y the reference-error variance and h0 the leverage of a blank
    % (zero-response) sample, which is not unique for a multivariate model
    % and is bracketed by
    %   h0min = 1/n + ybar^2/||y_c||^2,
    %   h0max = h0min + max_i(h_i - (y_c,i/||y_c||)^2),
    % y_c the centred responses (here the fitted values projected on the
    % score space and their mean: the exact zero-response plane of the
    % model). LOQ = LOQFactor*LOD.
    for index=1:count
        column=columns(index);y=Y(:,column);yh=prediction(:,column);
        location=mean(yh);coordinates=U(:,1:r)'*(yh-location);ynorm=norm(coordinates);
        yc=U(:,1:r)*coordinates;normb=norm(double(estimator.Coef(column,:)));
        % Legacy: the observed responses instead of the fitted plane.
        if options.Legacy,location=mean(y);yc=y-location;ynorm=norm(yc);end
        if ynorm==0 || normb==0
            result.Reasons(index)="constant-response-or-zero-sensitivity";continue
        end
        low=(location/ynorm)^2;
        % Legacy: h0max approximated with the average leverage.
        if options.Legacy,high=low+mean(leverage);else,high=low+max(0,max(leverage-(yc/ynorm).^2));end
        h=[low high]+1/n;
        limits=double(multiplier)*hypot(normb*sqrt(vx)*sqrt(1+h),sqrt(h)*sqrt(vy(column)));
        result.LODMin(index)=limits(1);result.LODMax(index)=limits(2);
        result.LOQMin(index)=options.LOQFactor*limits(1);result.LOQMax(index)=options.LOQFactor*limits(2);
        result.H0Min(index)=low;result.H0Max(index)=high;result.Sensitivity(index)=1/normb;
        result.AnalyticalSensitivity(index)=1/(normb*sqrt(vx));
        [pu,variance,slope,pseudoH0]=pseudo(y,yh,double(multiplier),low,options.Legacy);
        result.PseudounivariateLOD(index)=pu;result.PseudounivariateLOQ(index)=options.LOQFactor*pu;
        result.PseudoVariance(index)=variance;result.PseudoSlope(index)=slope;
        result.PseudoH0(index)=pseudoH0;
        if ~isempty(testPrediction)
            [result.TestPseudounivariateLOD(index),~,~,result.TestPseudoH0(index)]=pseudo(options.YTest(:,column), ...
                testPrediction(:,column),double(multiplier),low,options.Legacy);
        end
        result.Defined(index)=all(isfinite(limits));
        if ~isfinite(pu),result.Reasons(index)="pseudounivariate-slope-or-degrees-undefined";end
    end
    result.NumCalibrationSamples=n;result.NumModelVariables=p;result.GeometryRank=r;
    result.YColumns=columns;result.Response=columns;result.Multiplier=double(multiplier);result.Alpha=double(options.Alpha);
    result.Beta=double(options.Beta);result.LOQFactor=double(options.LOQFactor);result.Legacy=options.Legacy;
    result.Leverage=leverage;result.SpectralVarianceSource=vxsource;result.ResponseVarianceSource=vysource;
    result.SensitivityDomain="estimator-input-after-prefix";
    result.LeverageConvention="exact-fitted-zero-response-plane";
    if options.Legacy,result.LeverageConvention="legacy-observed-response-approximation";end
    result.PseudounivariateConvention="predicted-on-reference";
    if options.Legacy,result.PseudounivariateConvention="legacy-reference-on-predicted";end
    result.Assumptions="Local linear calibration geometry and scalar isotropic spectral noise in the stated estimator-input domain";
    result.Reference="Allegrini and Olivieri (2014), DOI 10.1021/ac501786u";
end
function [estimator,Z]=terminal(model,X,metadata)
    % The final estimator of a (nested) Pipeline and X transformed by the
    % steps before it.
    if ~isobject(model) || ~isscalar(model) || ~isprop(model,'IsFitted') || ~model.IsFitted
        error('patworks:estimator:NotFitted','Supply a fitted native regression model.');
    end
    Z=X;estimator=model;
    while isa(estimator,'patworks.Pipeline')
        steps=estimator.Steps;
        for index=1:numel(steps)-1
            Z=steps{index}.transform(Z,Metadata=metadata);
            metadata=steps{index}.transformMetadata(metadata);
        end
        estimator=steps{end};
    end
end
function [scores,E,hasIntercept]=geometry(model,Z)
    % Calibration geometry: the scores spanning the model (the scaled
    % predictors themselves for MLR), the X residuals E that estimate the
    % instrumental noise (none for MLR, whose predictor fit is exact, so its
    % SpectralVariance must be supplied), and whether the model has an
    % intercept.
    if isa(model,'patworks.regression.PLS')
        scores=model.transform(Z);E=Z-model.inverseTransform(scores);hasIntercept=true;
    elseif isa(model,'patworks.regression.PCR')
        scores=model.transform(Z);E=(Z-model.XMean)-(scores*model.XLoadings').*model.XScale;hasIntercept=model.FitIntercept;
    else
        scores=(Z-model.XMean)./model.XScale;E=zeros(size(Z));hasIntercept=model.FitIntercept;
    end
end
function [lod,variance,slope,h0]=pseudo(y,yh,k,legacyH0,legacy)
    % Pseudounivariate LOD: the classical univariate limit of the line of
    % predicted on reference values, yhat = a + slope*y with residual
    % variance s^2 (n-2 degrees of freedom):
    %   LOD = k/slope*sqrt((1 + 1/n + h0)*s^2),  h0 = ybar^2/sum((y-ybar).^2).
    % Legacy: reference regressed on predicted values, s^2 = var(y - yhat)
    % and h0 = LEGACYH0, the multivariate ybar^2/||y_c||^2 (h0min - 1/n).
    n=numel(y);yc=y-mean(y);pc=yh-mean(yh);denominator=sum(yc.^2);
    if legacy,denominator=sum(pc.^2);end
    lod=NaN;variance=NaN;slope=NaN;h0=NaN;
    if n<=2 || denominator==0,return;end
    if legacy,h0=legacyH0;else,h0=(mean(y)/norm(yc))^2;end
    slope=sum(yc.*pc)/denominator;
    if legacy,variance=var(y-yh);else,variance=sum((pc-slope*yc).^2)/(n-2);end
    if slope>0,lod=k/slope*sqrt((1+h0+1/n)*variance);end
end
