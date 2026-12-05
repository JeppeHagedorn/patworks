function data=regressionInfluence(model,X,Y,options)
    %regressionInfluence - Evaluate calibration-case regression influence
    %   D = regressionInfluence(MODEL,XCAL,YCAL) computes per-response
    %   Cook distances on the supplied original calibration cohort. Native
    %   MLR uses ordinary fixed-design OLS. PCR and continuous PLS condition
    %   on their fitted score basis; their latent factors are not refitted.
    %   A fitted native Pipeline applies its fitted row-preserving prefix.
    %
    %   D = regressionInfluence(...,Components=A) selects cumulative latent
    %   counts in the supplied order. Empty A returns all fitted counts for
    %   PCR/PLS and one full-design path for MLR. CooksDistance, Residuals and
    %   Predictions have samples-by-responses-by-path dimensions; Leverage
    %   is samples-by-path. ComponentCounts identifies each path. MLR uses
    %   ComponentCounts=1 as the full-design sentinel, not a latent count.
    %
    %   D = regressionInfluence(...,Metadata=M,SampleMetadata=S) forwards
    %   fitted-prefix metadata. S fields must have one leading row per
    %   calibration sample. Rows, fitted scores, predictor/response moments
    %   and least-squares prediction consistency are checked where stored.
    %   The caller must supply the original calibration data: those checks
    %   cannot establish identity of data a model does not retain.
    %
    %   D = regressionInfluence(...,Method="refit",NJobs=J) measures actual
    %   leave-one-out prediction changes with fixed model settings and a
    %   refitted prefix. PCR/PLS use a Cook-style fixed-design-rank/full-MSE
    %   normalizer, not an estimate of their adaptive effective degrees of
    %   freedom. Failed deleted fits return NaN plus explicit row status.
    %
    %   Threshold=4/N is a screening heuristic, not a confidence limit.
    %   Perfect-fit responses, nonpositive residual degrees of freedom and
    %   unit-leverage deletions are undefined and reported with NaN/masks.
    %   Robust/weighted fits, classifiers, PCA, mixtures and tensor models
    %   are unsupported. No future-cohort Cook statistic is manufactured.
    %   Base MATLAB is sufficient; no model state or caller RNG is changed.
    %
    %   Definition: Cook (1977), Technometrics 19(1), 15-18,
    %   DOI 10.1080/00401706.1977.10489493. See also the MathWorks
    %   Cook's Distance and LinearModel observation-diagnostics definitions.
    %
    %   See also patworks.outliers.CooksDistance, patworks.regression.MLR,
    %       patworks.regression.PCR, patworks.regression.PLS
    arguments
        model
        X
        Y
        options.Components {mustBeNumeric,mustBeReal,mustBeFinite,mustBeInteger,mustBePositive}=[]
        options.Metadata (1,1) {mustBeA(options.Metadata,'struct')}=struct()
        options.SampleMetadata (1,1) {mustBeA(options.SampleMetadata,'struct')}=struct()
        options.Method {mustBeTextScalar,mustBeMember(options.Method,["conditional","refit"])}="conditional"
        options.NJobs {patworks.internal.mustBeParallelJobs}="auto"
    end
    stream=RandStream.getGlobalStream();state=stream.State;
    randomCleanup=onCleanup(@()restoreRandom(stream,state)); %#ok<NASGU>
    % Diagnostics must not open a pool through a fitted estimator's predict.
    serialCleanup=patworks.internal.serialExecutionScope(1); %#ok<NASGU>
    [data,context]=calibration(model,X,Y,options);
    clear serialCleanup
    if string(options.Method)=="refit"
        data=patworks.inspector.internal.influenceRefit(data,context,options.NJobs);
    end
end

function [data,context]=calibration(model,X,Y,options)
    X=patworks.internal.matrix(X);rawX=X;n=size(X,1);
    if ~isscalar(model) || ~isprop(model,'IsFitted') || ~model.IsFitted
        error('patworks:NotFitted','Supply a fitted native regression value or pipeline.');
    end
    steps=flatten(model);estimator=steps{end};prefix=steps(1:end-1);
    kind=string(class(estimator));
    supported=["patworks.regression.MLR","patworks.regression.PCR","patworks.regression.PLS"];
    if ~ismember(kind,supported)
        error('patworks:inspector:InfluenceUnsupported', ...
            'Cook influence requires native MLR, PCR or continuous PLS. Robust/weighted, tensor, mixture and classification fits require separate influence definitions.');
    end
    validatePrefix(prefix);
    if isempty(Y),error('patworks:outliers:MissingResponses','Calibration response values Y are required.');end
    Y=patworks.regression.internal.responseMatrix(Y,n,estimator.NumTargets);
    metadata=mergeMetadata(options.Metadata,options.SampleMetadata,n);
    for index=1:numel(prefix)
        X=prefix{index}.transform(X,Metadata=metadata);
        metadata=prefix{index}.transformMetadata(metadata);
        X=patworks.internal.matrix(X);
        if size(X,1)~=n,error('patworks:inspector:InfluenceRows','Preprocessing must preserve calibration rows and their order.');end
    end
    if size(X,2)~=estimator.NumFeaturesIn,error('patworks:FeatureMismatch','The prepared calibration width differs from the fitted estimator.');end
    isMLR=kind==supported(1);isPCR=kind==supported(2);
    precision=eps;
    if isprop(estimator,'DType') && estimator.DType=="single",precision=double(eps(single(1)));end
    if isMLR || isPCR
        samples=estimator.NumSamples;intercept=estimator.FitIntercept;
    else
        samples=size(estimator.XScores,1);intercept=true;
    end
    if n~=samples,calibrationError('Supply every original calibration sample in its original order.');end
    if intercept
        checkAgreement(mean(X,1),double(estimator.XMean),precision,n,'Predictor centering differs from calibration.');
        checkAgreement(mean(Y,1),double(estimator.YMean),precision,n,'Response centering differs from calibration.');
    end
    if isMLR
        if ~isempty(options.Components) && (~isscalar(options.Components) || options.Components~=1)
            error('patworks:inspector:InfluenceComponents','MLR supports the single full-design path Components=1.');
        end
        counts=1;features=(X-estimator.XMean)./estimator.XScale;
        modelPredictions=reshape(double(estimator.predict(X)),n,size(Y,2),1);
        componentLabel="full design";
    else
        features=double(estimator.transform(X));
        checkAgreement(features,double(estimator.XScores),precision,n,'Scores differ from the fitted calibration cohort.');
        maximum=size(features,2);counts=options.Components;
        if isempty(counts),counts=1:maximum;end
        if ~isvector(counts) || any(counts>maximum) || numel(unique(counts))~=numel(counts)
            error('patworks:inspector:InfluenceComponents','Components must contain distinct fitted positive component counts.');
        end
        counts=double(reshape(counts,1,[]));modelPredictions=zeros(n,size(Y,2),numel(counts));
        if isPCR
            for path=1:numel(counts)
                modelPredictions(:,:,path)=features(:,1:counts(path))*estimator.ScoreCoefficients(1:counts(path),:)+estimator.YMean;
            end
            componentLabel="PC";
        else
            predictions=double(estimator.predictAllComponents(X));
            for path=1:numel(counts),modelPredictions(:,:,path)=reshape(predictions(counts(path),:,:),n,size(Y,2));end
            componentLabel="LV";
        end
    end
    paths=numel(counts);q=size(Y,2);cook=NaN(n,q,paths);predicted=zeros(n,q,paths);
    residual=zeros(n,q,paths);h=zeros(n,paths);ranks=zeros(1,paths);df=zeros(1,paths);
    variance=NaN(1,q,paths);logVariance=variance;residualScale=variance;scaledEnergy=variance;
    perfect=false(1,q,paths);high=false(n,paths);defined=false(n,q,paths);
    consistency=zeros(1,q,paths);validComponents=true(1,paths);
    for path=1:paths
        basis=features;
        if ~isMLR,basis=basis(:,1:counts(path));end
        [U,rankDesign]=designBasis(basis,intercept,~isMLR,precision);
        responseCenter=zeros(1,q);
        if intercept,responseCenter=mean(Y,1);end
        centered=Y-responseCenter;fitCentered=U*(U'*centered);
        predicted(:,:,path)=fitCentered+responseCenter;
        residual(:,:,path)=centered-fitCentered;
        checkAgreement(modelPredictions(:,:,path),predicted(:,:,path),precision,n, ...
            'Supplied responses/design are inconsistent with the fitted least-squares projection.');
        consistency(1,:,path)=max(abs(modelPredictions(:,:,path)-predicted(:,:,path)),[],1);
        h(:,path)=min(1,max(0,sum(U.^2,2)+double(intercept)/n));
        ranks(path)=rankDesign;df(path)=n-rankDesign;
        if ~isMLR && ~isPCR,validComponents(path)=counts(path)<=estimator.MaxStableComponents;end
        high(:,path)=1-h(:,path)<=64*eps*max(n,rankDesign);
        rs=max(abs(residual(:,:,path)),[],1);safeScale=rs;safeScale(safeScale==0)=1;
        scaledResidual=residual(:,:,path)./safeScale;energy=sum(scaledResidual.^2,1);
        residualScale(1,:,path)=rs;scaledEnergy(1,:,path)=energy;
        numericalScale=max(abs(Y),[],1);
        perfect(1,:,path)=rs.*sqrt(energy)<=32*eps(numericalScale)*sqrt(n);
        if df(path)>0 && rankDesign>0
            logVariance(1,:,path)=2*log(rs)+log(energy/df(path));
            variance(1,:,path)=exp(logVariance(1,:,path));
            values=(scaledResidual.^2./(rankDesign*energy/df(path))).* ...
                (h(:,path)./(1-h(:,path)).^2);
            valid=~high(:,path) & ~perfect(1,:,path) & isfinite(values) & validComponents(path);
            values(~valid)=NaN;cook(:,:,path)=values;defined(:,:,path)=valid;
        end
    end
    definition="conditional-fixed-score-basis";
    if isMLR,definition="ordinary-least-squares-fixed-design";end
    data=struct('CooksDistance',cook,'Leverage',h,'Residuals',residual,'Predictions',predicted, ...
        'ModelPredictions',modelPredictions,'ErrorVariance',variance,'LogErrorVariance',logVariance, ...
        'ResidualScale',residualScale,'ScaledResidualEnergy',scaledEnergy,'DesignRank',ranks, ...
        'ResidualDF',df,'ResidualDFValid',df>0,'PerfectFit',perfect,'HighLeverage',high, ...
        'Defined',defined,'ValidComponents',validComponents,'ComponentCounts',counts,'ComponentLabel',componentLabel, ...
        'Threshold',4/n,'ThresholdMethod',"4/n screening heuristic",'ThresholdIsConfidenceLimit',false, ...
        'Definition',definition,'Method',"conditional",'FitIntercept',logical(intercept), ...
        'RefitsPreprocessing',false,'RefitsLatentBasis',false, ...
        'ExactEndToEndRefit',isMLR && isempty(prefix),'ExactClassicalCook',isMLR,'CalibrationOnly',true, ...
        'RowIndices',(1:n)','NumSamples',n,'NumResponses',q,'ModelMetadata',metadata, ...
        'PredictionAgreement',consistency,'RefitStatus',strings(n,paths), ...
        'Normalizer',"conditional design rank times full-calibration residual MSE", ...
        'Reference',"Cook (1977), DOI 10.1080/00401706.1977.10489493", ...
        'Execution',struct('Method',"serial",'Backend',"thin-svd-fixed-design",'Concurrency',1));
    context=struct('Model',model,'Estimator',estimator,'Prefix',{prefix},'RawX',rawX,'Y',Y, ...
        'Metadata',options.Metadata,'SampleMetadata',options.SampleMetadata,'Counts',counts, ...
        'IsMLR',isMLR,'IsPCR',isPCR,'Precision',precision);
end

function steps=flatten(model)
    if isa(model,'patworks.Pipeline')
        steps={};
        for index=1:numel(model.Steps),steps=[steps,flatten(model.Steps{index})];end %#ok<AGROW>
    else
        steps={model};
    end
end

function validatePrefix(prefix)
    for index=1:numel(prefix)
        step=prefix{index};name=string(class(step));
        if ~isa(step,'patworks.Transformer') || isa(step,'handle') || ...
                startsWith(name,"patworks.augmentation.")
            error('patworks:inspector:InfluencePrefix','A deterministic row-preserving fitted transformer prefix is required.');
        end
    end
end

function metadata=mergeMetadata(metadata,sample,n)
    names=fieldnames(sample);
    for index=1:numel(names)
        value=sample.(names{index});
        if size(value,1)~=n,error('patworks:inspector:InfluenceMetadata','SampleMetadata fields must have one leading calibration row.');end
        if isfield(metadata,names{index}),error('patworks:inspector:InfluenceMetadata','Static and sample metadata field names must be distinct.');end
        metadata.(names{index})=value;
    end
end

function [U,rankDesign]=designBasis(features,intercept,normalizeColumns,precision)
    n=size(features,1);
    if intercept,features=features-mean(features,1);end
    scale=max(abs(features),[],1);scale(scale==0)=1;
    if normalizeColumns,features=features./scale;
    else,features=features/max(scale);end
    [left,S,~]=svd(features,'econ');singular=diag(S);
    active=false(size(singular));
    if ~isempty(singular) && singular(1)>0
        active=singular>max(size(features))*precision*singular(1);
    end
    U=left(:,active);rankDesign=nnz(active)+double(intercept);
    if intercept && ~isempty(U),U=U-mean(U,1);[U,~]=qr(U,0);end
    if isempty(U),U=zeros(n,0);end
end

function checkAgreement(actual,expected,precision,n,message)
    if ~isequal(size(actual),size(expected)),calibrationError(message);end
    magnitude=max(abs(expected),[],1);magnitude=max(magnitude,realmin);
    tolerance=128*precision*max(n,1).*magnitude+16*eps(magnitude);
    if any(abs(double(actual)-double(expected))>tolerance,'all'),calibrationError(message);end
end

function calibrationError(message)
    error('patworks:inspector:InfluenceCalibrationOnly','%s',message);
end

function restoreRandom(stream,state)
    RandStream.setGlobalStream(stream);stream.State=state;
end
