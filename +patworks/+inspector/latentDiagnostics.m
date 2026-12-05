function result=latentDiagnostics(model,Xcal,options)
    %latentDiagnostics - Compute cumulative fitted-component Q and T2 paths
    %   D = latentDiagnostics(MODEL,XCAL) uses a fitted native PCA, PLS,
    %   robust PCA/PLS or PCR model and explicit calibration references.
    %   A fitted Pipeline may supply deterministic row-preserving steps.
    %   No step or model is fitted. Default Components selects valid paths.
    %
    %   D = latentDiagnostics(...,Components=A,XTest=XT,XValidation=XV)
    %   retains the distinct positive component indices A in supplied order.
    %   D.Calibration, Test and Validation contain Q, T2 and T2Increment,
    %   with samples in rows and requested components in columns. Absent
    %   external cohorts are empty. Invalid paths have NaN statistics,
    %   ValidComponents=false and explicit InvalidReasons.
    %
    %   Q is the residual sum of squares after the first A fitted factors,
    %   in original estimator-input units, not independent-component Q.
    %   PCA uses raw scores/sample eigenvalues even with Whiten=true.
    %   PLS uses its stored training-score population variances. Robust
    %   models use their fitted robust score metric without recentering.
    %   Uncentered PCR uses fitted zero-origin second moments, explicitly
    %   labelled as a quadratic score distance in Geometry.T2Definition.
    %
    %   T2Increment is the change when adding component A to its preceding
    %   prefix. For correlated scores this is a conditional prefix change,
    %   not the squared standardized raw coordinate of component A.
    %   QLimit and T2Limit are calibration-only linear empirical percentiles
    %   at Confidence (default .95), with no future-coverage guarantee.
    %   QLimitMethod and T2LimitMethod currently support "percentile" only.
    %
    %   Metadata supplies common preprocessing metadata. TestMetadata and
    %   ValidationMetadata overlay it for their cohorts. Explicitly align
    %   row-dependent fields. Transformed calibration metadata is D.Metadata.
    %   Rotated and sparse sequential paths are unsupported; their existing
    %   whole-model diagnostics remain distinct interfaces.
    %
    %   See also modelContributions, plsInnerRelations,
    %       patworks.outliers.HotellingT2, patworks.outliers.QResiduals
    arguments
        model
        Xcal
        options.XTest=[]
        options.XValidation=[]
        options.Components=[]
        options.Metadata (1,1) {mustBeA(options.Metadata,'struct')}=struct()
        options.TestMetadata (1,1) {mustBeA(options.TestMetadata,'struct')}=struct()
        options.ValidationMetadata (1,1) {mustBeA(options.ValidationMetadata,'struct')}=struct()
        options.Confidence (1,1) {mustBeNumeric,mustBeReal,mustBeFinite,mustBeGreaterThan(options.Confidence,0),mustBeLessThan(options.Confidence,1)}=.95
        options.QLimitMethod {mustBeTextScalar,mustBeMember(options.QLimitMethod,"percentile")}="percentile"
        options.T2LimitMethod {mustBeTextScalar,mustBeMember(options.T2LimitMethod,"percentile")}="percentile"
    end
    [estimator,prefix]=extractLatent(model);
    Xcal=patworks.internal.matrix(Xcal);rawWidth=size(Xcal,2);
    [calibration,metadata]=applyLatentPrefix(Xcal,prefix,options.Metadata);
    geometry=patworks.inspector.internal.latentPathGeometry(estimator);
    requested=selectedComponents(options.Components,geometry.NumRequestedComponents);
    fullCalibration=patworks.inspector.internal.latentPathCohort(calibration,geometry);
    count=geometry.NumRequestedComponents;qLimit=NaN(1,count);tLimit=qLimit;
    valid=geometry.ValidComponents;reasons=geometry.InvalidReasons;
    for component=1:count
        if valid(component)
            q=fullCalibration.Q(:,component);t=fullCalibration.T2(:,component);
            if any(~isfinite(q)) || any(~isfinite(t))
                valid(component)=false;reasons(component)="Calibration statistics exceed the finite numeric range.";
            else
                qLimit(component)=patworks.outliers.internal.linearPercentile(q,options.Confidence);
                tLimit(component)=patworks.outliers.internal.linearPercentile(t,options.Confidence);
            end
        end
    end
    if isempty(options.Components),requested=find(valid);end
    fullCalibration=maskInvalid(fullCalibration,valid);
    test=[];validation=[];testMetadata=struct();validationMetadata=struct();
    % Every limit and training quantity above is finalized before query data.
    if ~isempty(options.XTest)
        X=checkedQuery(options.XTest,rawWidth);
        [X,testMetadata]=applyLatentPrefix(X,prefix,overlay(options.Metadata,options.TestMetadata));
        test=maskInvalid(patworks.inspector.internal.latentPathCohort(X,geometry),valid);
        test=selectCohort(test,requested);
    end
    if ~isempty(options.XValidation)
        X=checkedQuery(options.XValidation,rawWidth);
        [X,validationMetadata]=applyLatentPrefix(X,prefix,overlay(options.Metadata,options.ValidationMetadata));
        validation=maskInvalid(patworks.inspector.internal.latentPathCohort(X,geometry),valid);
        validation=selectCohort(validation,requested);
    end
    limits=struct('Method',"calibration-percentile",'Confidence',double(options.Confidence), ...
        'ReferenceSampleCount',size(calibration,1),'Interpolation',"1+(n-1)*probability", ...
        'Interpretation',"Descriptive calibration-reference percentiles; no nominal future-coverage guarantee.");
    result=struct('Components',requested,'ValidComponents',valid(requested), ...
        'InvalidReasons',reasons(requested),'QLimit',qLimit(requested),'T2Limit',tLimit(requested), ...
        'Calibration',selectCohort(fullCalibration,requested),'Test',test,'Validation',validation, ...
        'Kind',geometry.Kind,'ComponentLabel',geometry.ComponentLabel,'Geometry',geometry, ...
        'Limits',limits,'Confidence',double(options.Confidence),'Metadata',metadata, ...
        'TestMetadata',testMetadata,'ValidationMetadata',validationMetadata);
end

function [estimator,prefix]=extractLatent(model)
    prefix={};estimator=model;
    if ~isscalar(model)
        error('patworks:inspector:InvalidModel','Supply one fitted native latent model or pipeline.');
    end
    while isa(estimator,'patworks.Pipeline')
        if ~estimator.IsFitted,error('patworks:NotFitted','Fit the pipeline first.');end
        prefix=[prefix,estimator.Steps(1:end-1)]; %#ok<AGROW>
        estimator=estimator.Steps{end};
    end
    if isa(estimator,'patworks.decomposition.RotatedPCA') || ...
            isa(estimator,'patworks.decomposition.RotatedPredictor') || isa(estimator,'patworks.decomposition.SparsePCA')
        error('patworks:inspector:LatentPrefixUnsupported', ...
            'Rotated and sparse sequential component paths are not implemented. Use their whole-model diagnostics.');
    end
    if ~(isa(estimator,'patworks.decomposition.PCA') || isa(estimator,'patworks.regression.PLS') || ...
            isa(estimator,'patworks.decomposition.RobustPCA') || isa(estimator,'patworks.regression.RobustPLS') || ...
            isa(estimator,'patworks.regression.PCR'))
        error('patworks:inspector:InvalidModel','Use native PCA, continuous PLS, robust PCA/PLS or PCR.');
    end
    if isa(estimator,'patworks.classification.PLSDA')
        error('patworks:inspector:InvalidModel','This diagnostic requires a continuous latent model.');
    end
    if ~estimator.IsFitted,error('patworks:NotFitted','Fit and retain the latent model first.');end
end
function [X,metadata]=applyLatentPrefix(X,prefix,metadata)
    for index=1:numel(prefix)
        step=prefix{index};
        if isa(step,'patworks.Pipeline')
            [X,metadata]=applyLatentPrefix(X,step.Steps,metadata);
            continue
        end
        if startsWith(string(class(step)),"patworks.augmentation.")
            error('patworks:inspector:StochasticPrefix','Diagnostic preprocessing must be deterministic; training augmenters are unsupported.');
        end
        n=size(X,1);transformed=step.transform(X,Metadata=metadata);
        if size(transformed,1)~=n
            error('patworks:inspector:SampleCountChanged','Diagnostic preprocessing must preserve sample rows and order.');
        end
        X=patworks.internal.matrix(transformed);
        metadata=step.transformMetadata(metadata);
    end
end
function X=checkedQuery(X,width)
    X=patworks.internal.matrix(X);
    if size(X,2)~=width,error('patworks:FeatureMismatch','All cohorts need the calibration input width.');end
end
function requested=selectedComponents(requested,count)
    if isempty(requested),requested=1:count;return;end
    if ~isnumeric(requested) || ~isreal(requested) || ~isvector(requested) || ...
            any(~isfinite(requested)) || any(requested<1 | requested>count | fix(requested)~=requested) || ...
            numel(unique(requested))~=numel(requested)
        error('patworks:inspector:InvalidComponent','Components must be distinct fitted-path indices in the configured range.');
    end
    requested=reshape(double(requested),1,[]);
end
function result=overlay(result,extra)
    names=fieldnames(extra);
    for index=1:numel(names),result.(names{index})=extra.(names{index});end
end
function cohort=maskInvalid(cohort,valid)
    fields={'Q','T2','T2Increment','Scores'};
    for index=1:numel(fields),cohort.(fields{index})(:,~valid)=NaN;end
    cohort.DefinedQ=isfinite(cohort.Q);cohort.DefinedT2=isfinite(cohort.T2);
end
function cohort=selectCohort(cohort,components)
    fields={'Q','T2','T2Increment','Scores','DefinedQ','DefinedT2'};
    for index=1:numel(fields),cohort.(fields{index})=cohort.(fields{index})(:,components);end
end
