function result=latentDiagnostics(model,Xcal,options)
    %latentDiagnostics - Q and T² of every sample for 1, 2, ..., A model components
    %   D = patworks.diagnostics.latentDiagnostics(MODEL, XCAL) returns, for
    %   each calibration sample, Q and T² computed with the first 1, 2, ..., A
    %   fitted components of MODEL (no refitting), plus percentile limits
    %   from the calibration set. Add XTest or XValidation to get the same
    %   paths for other sets. Use it to see how distances change with the
    %   number of LVs: a sample whose Q stays high as components are added
    %   holds variation no component captures. Use patworks.plot.outlierMap
    %   for one fitted LV count.
    %
    %   Inputs:
    %       MODEL - fitted PCA, PLS, PCR, RobustPCA or RobustPLS, or a fitted
    %               Pipeline ending in one (rotated and sparse models are not
    %               supported)
    %       XCAL  - calibration spectra in raw units (sets the limits); NaN
    %               only for a Pipeline whose first step (after a
    %               FeatureSchema) is a FittedImputer, which fills them
    %
    %   Options:
    %       XTest, XValidation  - other spectra to evaluate ([] = none)
    %       Components          - component counts to return ([] = all valid)
    %       Confidence          - percentile of the calibration values used as
    %                             QLimit and T2Limit (0.95)
    %       QLimitMethod, T2LimitMethod - "percentile" (the only method)
    %       Metadata            - metadata for the fitted preprocessing
    %       TestMetadata, ValidationMetadata - overlaid on Metadata for XTest
    %                             and XValidation (struct())
    %
    %   Result (struct):
    %       Calibration, Test, Validation - structs with Q, T2 and T2Increment,
    %                    samples by requested counts (Test/Validation empty if
    %                    not given)
    %       Components, ValidComponents, InvalidReasons - the counts returned
    %       QLimit, T2Limit - calibration percentiles per count
    %       Kind, ComponentLabel, Geometry, Limits, Confidence, Metadata
    %
    %   Notes:
    %       Q is in model-input units after A components. T2Increment is the
    %       change from adding component A; for correlated scores it is not
    %       the squared standardized score of component A. The limits are
    %       descriptive percentiles, not F or Jackson-Mudholkar limits.
    %       Guide: docs/DIAGNOSTICS.md.
    %       Formerly patworks.inspector.latentDiagnostics; that name still works.
    %
    %   Example:
    %       d = patworks.datasets.load("beer");
    %       cal = d.role("calibration");
    %       model = fit(patworks.regression.PLS(NumComponents=6), cal);
    %       D = patworks.diagnostics.latentDiagnostics(model, cal.X, XTest=d.role("test").X);
    %       disp(table(D.Components(:), median(D.Test.Q).', D.QLimit(:), VariableNames=["NumComponents" "MedianTestQ" "QLimit"]))
    %
    %   See also patworks.diagnostics.modelContributions, patworks.plot.outlierMap,
    %   patworks.outliers.QResiduals, patworks.inspector.PLSInspector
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
    gaps=leadingImputer(prefix);
    Xcal=rawMatrix(Xcal,gaps);rawWidth=size(Xcal,2);
    [calibration,metadata]=applyLatentPrefix(Xcal,prefix,options.Metadata);
    geometry=patworks.diagnostics.internal.latentPathGeometry(estimator);
    requested=selectedComponents(options.Components,geometry.NumRequestedComponents);
    fullCalibration=patworks.diagnostics.internal.latentPathCohort(calibration,geometry);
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
        X=checkedQuery(options.XTest,rawWidth,gaps);
        [X,testMetadata]=applyLatentPrefix(X,prefix,overlay(options.Metadata,options.TestMetadata));
        test=maskInvalid(patworks.diagnostics.internal.latentPathCohort(X,geometry),valid);
        test=selectCohort(test,requested);
    end
    if ~isempty(options.XValidation)
        X=checkedQuery(options.XValidation,rawWidth,gaps);
        [X,validationMetadata]=applyLatentPrefix(X,prefix,overlay(options.Metadata,options.ValidationMetadata));
        validation=maskInvalid(patworks.diagnostics.internal.latentPathCohort(X,geometry),valid);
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
        error('patworks:diagnostics:InvalidModel','Supply one fitted native latent model or pipeline.');
    end
    while isa(estimator,'patworks.Pipeline')
        if ~estimator.IsFitted,error('patworks:estimator:NotFitted','Fit the pipeline first.');end
        prefix=[prefix,estimator.Steps(1:end-1)]; %#ok<AGROW>
        estimator=estimator.Steps{end};
    end
    if isa(estimator,'patworks.decomposition.RotatedPCA') || ...
            isa(estimator,'patworks.decomposition.RotatedPredictor') || isa(estimator,'patworks.decomposition.SparsePCA')
        error('patworks:diagnostics:LatentPrefixUnsupported', ...
            'Rotated and sparse sequential component paths are not implemented. Use their whole-model diagnostics.');
    end
    if ~(isa(estimator,'patworks.decomposition.PCA') || isa(estimator,'patworks.regression.PLS') || ...
            isa(estimator,'patworks.decomposition.RobustPCA') || isa(estimator,'patworks.regression.RobustPLS') || ...
            isa(estimator,'patworks.regression.PCR'))
        error('patworks:diagnostics:InvalidModel','Use native PCA, continuous PLS, robust PCA/PLS or PCR.');
    end
    if isa(estimator,'patworks.classification.PLSDA')
        error('patworks:diagnostics:InvalidModel','This diagnostic requires a continuous latent model.');
    end
    if ~estimator.IsFitted,error('patworks:estimator:NotFitted','Fit and retain the latent model first.');end
end
function [X,metadata]=applyLatentPrefix(X,prefix,metadata)
    for index=1:numel(prefix)
        step=prefix{index};
        if isa(step,'patworks.Pipeline')
            [X,metadata]=applyLatentPrefix(X,step.Steps,metadata);
            continue
        end
        if startsWith(string(class(step)),"patworks.augmentation.")
            error('patworks:diagnostics:StochasticPrefix','Diagnostic preprocessing must be deterministic; training augmenters are unsupported.');
        end
        n=size(X,1);transformed=step.transform(X,Metadata=metadata);
        if size(transformed,1)~=n
            error('patworks:diagnostics:SampleCountChanged','Diagnostic preprocessing must preserve sample rows and order.');
        end
        if isa(step,'patworks.io.FeatureSchema')
            % Identity check and reorder: NaN (allowed only before a
            % leading FittedImputer, see rawMatrix) reach the imputer.
            X=patworks.preprocessing.internal.missingMatrix(transformed);
        else
            X=patworks.internal.matrix(transformed);
        end
        metadata=step.transformMetadata(metadata);
    end
end
function tf=leadingImputer(prefix)
    % NaN may enter only when the fitted prefix starts, after any
    % FeatureSchema, with a FittedImputer: it fills them before the model.
    k=1;
    while k<=numel(prefix) && isa(prefix{k},'patworks.io.FeatureSchema'),k=k+1;end
    tf=k<=numel(prefix) && isa(prefix{k},'patworks.preprocessing.FittedImputer');
end
function X=rawMatrix(X,gaps)
    if gaps
        X=patworks.preprocessing.internal.missingMatrix(X);
    else
        X=patworks.internal.matrix(X);
    end
end
function X=checkedQuery(X,width,gaps)
    X=rawMatrix(X,gaps);
    if size(X,2)~=width,error('patworks:estimator:FeatureMismatch','All cohorts need the calibration input width.');end
end
function requested=selectedComponents(requested,count)
    if isempty(requested),requested=1:count;return;end
    if ~isnumeric(requested) || ~isreal(requested) || ~isvector(requested) || ...
            any(~isfinite(requested)) || any(requested<1 | requested>count | fix(requested)~=requested) || ...
            numel(unique(requested))~=numel(requested)
        error('patworks:diagnostics:InvalidComponent','Components must be distinct fitted-path indices in the configured range.');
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
