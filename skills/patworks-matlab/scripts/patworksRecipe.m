function result=patworksRecipe(name)
    %patworksRecipe - Run a small, inspectable PATworks usage recipe
    %   RESULT = patworksRecipe(NAME) executes "basic", "nested",
    %   "contributions", "glsw", "uncertainty", "schema" or "svm".
    %   Priority names are "explain", "doe", "monitoring", "stability",
    %   "multiinterval" and "multiway". "cvdesign" fits and validates a
    %   class-stratified grouped venetian plan. All use generated data.
    %   Spectral inputs have sample rows and wavelength columns. DoE uses
    %   named physical factor tables; tensors declare their sample mode.
    %   Recipes create no figures, files, network requests or path changes.
    %
    %   RESULT retains Inputs, TrainingRows, CalibrationRows, TestRows and
    %   Evaluation. Prediction recipes retain a RawPredictFcn from the calibrated model;
    %   standalone monitoring/tensor routes leave that field empty.
    %   The nested recipe returns full-partition OOF predictions plus a
    %   separate final refit; it has no independent external test rows.
    %   The SVM recipe returns Status="skipped" when Statistics is absent.
    %   Capabilities describes the requested recipe, not toolbox-wide
    %   availability. DoE surfaces, batch monitors and tensor models use
    %   their explicit Model/Monitor fields rather than a numeric Pipeline.
    %
    %   Add this scripts folder explicitly when using the portable skill.
    %   The PATworks package root must already be available to MATLAB.
    %
    %   See also patworks.Pipeline, patworks.modelSelection.nestedValidate
    arguments
        name {mustBeTextScalar}
    end
    name=string(name);
    names=["basic","nested","contributions","glsw","uncertainty","schema", ...
        "svm","explain","doe","monitoring","stability","multiinterval","multiway","cvdesign","montecarlo","triage"];
    if ~any(name==names)
        error('patworks:skill:UnknownRecipe', ...
            ['Choose basic, nested, contributions, glsw, uncertainty, schema, svm, ' ...
             'explain, doe, monitoring, stability, multiinterval, multiway, cvdesign, montecarlo or triage.']);
    end
    stream=RandStream('mt19937ar','Seed',740);
    X=randn(stream,48,24)+sin((1:48).'*(1:24)/31);
    y=1.4*X(:,3)-.6*X(:,7)+.05*randn(stream,48,1);
    metadata=struct('XAxis',linspace(1100,2300,24),'XAxisUnits',"nm");
    inputs=struct('X',X,'y',y,'Metadata',metadata);
    capabilities=struct('Native',true,'RequiresStatistics',false, ...
        'SHAP',false,'LIME',false,'GeneralDOE',false,'UnitConversion',false, ...
        'RecipeScoped',true);
    result=struct('Name',name,'Status',"passed",'Reason',"", ...
        'Capabilities',capabilities,'Inputs',inputs, ...
        'TrainingRows',(1:36).','CalibrationRows',zeros(0,1), ...
        'TestRows',(37:48).','Pipeline',[],'Prediction',[], ...
        'Evaluation',struct(),'RawPredictFcn',[]);
    switch name
        case "basic"
            template=patworks.Pipeline({ ...
                patworks.preprocessing.SNV(), ...
                patworks.preprocessing.MeanCenter(), ...
                patworks.regression.PLS(NumComponents=3,Scale=false)});
            result=fitHoldout(result,template);
        case "nested"
            result=nestedRecipe(result);
        case "cvdesign"
            train=result.TrainingRows;
            groups=repelem((1:12)',3);
            classes=repelem(["A";"B";"C"],12);
            splits=patworks.modelSelection.makeSplits(numel(train),Method="venetian", ...
                NumFolds=3,Labels=classes,Groups=groups);
            template=patworks.Pipeline({patworks.preprocessing.VastScaler(Center="median",Scaling="iqr"), ...
                patworks.regression.PLS(NumComponents=2,Scale=false)});
            result.CV=patworks.modelSelection.crossValidate(template,X(train,:),y(train,:), ...
                Splits=splits,Groups=groups,Scoring="rmse",Aggregation="pooled",NJobs=1);
            result.TrainingGroups=groups;
            result.TrainingClasses=classes;
            result=fitHoldout(result,template);
        case "contributions"
            result=contributionsRecipe(result);
        case "glsw"
            result=glswRecipe(result,stream);
        case "uncertainty"
            result=uncertaintyRecipe(result);
        case "schema"
            result=schemaRecipe(result);
        case "svm"
            result=svmRecipe(result);
        case "explain"
            result=explainRecipe(result);
        case "doe"
            result=doeRecipe(result);
        case "monitoring"
            result=monitoringRecipe(result);
        case "stability"
            result=stabilityRecipe(result);
        case "multiinterval"
            result=multiintervalRecipe(result);
        case "multiway"
            result=multiwayRecipe(result);
        case "montecarlo"
            result=montecarloRecipe(result);
        case "triage"
            result=triageRecipe(result);
    end
end

function result=explainRecipe(result)
    %explainRecipe - Explain one complete calibrated raw-spectrum predictor
    template=patworks.Pipeline({patworks.preprocessing.StandardScaler(), ...
        patworks.regression.PLS(NumComponents=3,Scale=false)});
    result=fitHoldout(result,template);
    metadata=result.Inputs.Metadata; X=result.Inputs.X; y=result.Inputs.y;
    gateway=patworks.explain.PredictionGateway(result.Pipeline, ...
        Response=1,Metadata=metadata);
    groups={1:6,7:12,13:18,19:24};
    names=["band A","band B","band C","band D"];
    background=result.TrainingRows(1:8); query=result.TestRows(1:2);
    local=patworks.explain.permutationShapley(gateway,X(query,:), ...
        X(background,:),VariableGroups=groups,VariableGroupNames=names, ...
        NumPermutations=8,Seed=744,MaxEvaluations=2000);
    importance=patworks.explain.permutationImportance(gateway, ...
        X(result.TestRows,:),y(result.TestRows,:),VariableGroups=groups, ...
        VariableGroupNames=names,NumRepeats=3,Scoring="rmse",Seed=745,MaxEvaluations=2000);
    result.Gateway=gateway;
    result.Explanations=struct('Local',local,'Permutation',importance);
    result.BackgroundRows=background; result.QueryRows=query;
    result.Capabilities.SHAP=true;
    result.Reason="Grouped empirical interventional Shapley and held-out predictor permutation; no conditional, causal or confidence claim.";
end

function result=doeRecipe(result)
    %doeRecipe - Plan native experiments and fit known interaction truth
    schema=patworks.doe.FactorSchema(["Temperature","pH"], ...
        Bounds=[20 80;4 8],Units=["degC",""]);
    plan=patworks.doe.design(schema,Family="full-factorial", ...
        Replicates=2,Model="interactions",Seed=746);
    future=table([35;50;65],[5;6;7],VariableNames={'Temperature','pH'});
    runs=[plan.PhysicalRuns;future]; codes=schema.encode(runs); z=codes{:,:};
    y=2+3*z(:,1)-4*z(:,2)+5*z(:,1).*z(:,2);
    training=(1:height(plan.PhysicalRuns)).'; test=(height(plan.PhysicalRuns)+1:height(runs)).';
    model=patworks.doe.fitResponseSurface(schema,runs(training,:), ...
        y(training,:),Model="interactions");
    [prediction,lower,upper,details]=model.predict(runs(test,:),Interval="prediction");
    result.Inputs=struct('X',z,'y',y,'Runs',runs, ...
        'Metadata',struct('FactorNames',schema.Names,'FactorUnits',schema.Units, ...
        'InputSpace',"physical-factor-table for Model.predict; X contains inspection codes"));
    result.TrainingRows=training; result.TestRows=test;
    result.Plan=plan; result.Model=model; result.Pipeline=[];
    result.Prediction=prediction;
    result.RawPredictFcn=@(physicalRuns) model.predict(physicalRuns);
    result.Capabilities.GeneralDOE=true;
    result.Evaluation=struct('RMSE',patworks.metrics.rmse(y(test),prediction), ...
        'Lower',lower,'Upper',upper,'IntervalInfo',details, ...
        'Scope',"Known generated interaction truth at new physical runs; OLS assumptions are explicit");
    result.Reason="Native factorial/OLS needs no Statistics; RawPredictFcn accepts physical factor tables, not spectral matrices. No run sheet is exported.";
end

function result=monitoringRecipe(result)
    %monitoringRecipe - Compare a generated future batch without refitting
    X=result.Inputs.X; X(result.TestRows,:)=X(result.TestRows,:)+3;
    metadata=result.Inputs.Metadata;
    template=patworks.monitoring.BatchMonitor(NumComponents=3,NumBins=5, ...
        Preprocessing=patworks.preprocessing.MeanCenter());
    monitor=template.fit(X(result.TrainingRows,:),Metadata=metadata);
    before=monitor.ReferenceMean;
    replay=monitor.compare(X(result.TrainingRows,:),Metadata=metadata);
    future=monitor.compare(X(result.TestRows,:),Metadata=metadata);
    result.Inputs.X=X; result.Inputs.y=[];
    result.Monitor=monitor; result.Pipeline=[]; result.RawPredictFcn=[];
    result.Prediction=[];
    result.Evaluation=struct('ReferenceReplay',replay,'Future',future, ...
        'ReferenceMeanBefore',before, ...
        'Scope',"Descriptive fixed-reference comparison; no future alarm-rate guarantee or automatic correction");
    result.Reason="Use Monitor.compare for future spectra; this unsupervised workflow exposes no analyte prediction handle.";
end

function result=stabilityRecipe(result)
    %stabilityRecipe - Resample whole training groups and refit separately
    X=result.Inputs.X; y=result.Inputs.y; metadata=result.Inputs.Metadata;
    groups=repelem((1:16).',3); training=result.TrainingRows;
    sample=struct('OriginalRow',training,'Batch',groups(training));
    result.Inputs.Groups=groups; result.Inputs.SampleMetadata= ...
        struct('OriginalRow',(1:size(X,1)).','Batch',groups);
    result.Stability=patworks.modelSelection.selectionStability( ...
        @stabilitySelector,X(training,:),y(training,:),Groups=groups(training), ...
        NumResamples=4,SampleFraction=.75,Threshold=.75,Seed=747, ...
        Metadata=metadata,SampleMetadata=sample);
    splits=patworks.modelSelection.makeSplits(numel(training), ...
        Method="group",Groups=groups(training),NumFolds=3,Seed=748);
    context=struct('Metadata',metadata,'SampleMetadata',sample,'SampleWeights',[]);
    selected=intervalSearch(X(training,:),y(training,:),splits,context);
    result=searchHoldout(result,selected);
    result.Reason="Empirical training-group selection frequencies; the separate final search is evaluated on untouched groups. Stability is not a p-value.";
end

function selected=stabilitySelector(X,y,context)
    %stabilitySelector - Keep all selection learning inside each subsample
    splits=patworks.modelSelection.makeSplits(size(X,1), ...
        Method="group",Groups=context.Groups,NumFolds=3,Seed=749);
    selected=patworks.modelSelection.intervalPLSSearch(X,y,Width=8, ...
        Components=1:2,Splits=splits,ErrorAction="error",Refit=false, ...
        PreprocessingFactory=@(~) patworks.preprocessing.MeanCenter(), ...
        ModelOptions=struct('Scale',false),Metadata=context.Metadata, ...
        SampleMetadata=context.SampleMetadata,SampleWeights=context.SampleWeights);
end

function result=multiintervalRecipe(result)
    %multiintervalRecipe - Search disjoint windows on development rows only
    X=result.Inputs.X; rows=(1:size(X,1)).';
    y=4*X(:,3)-3*X(:,19)+.02*sin(rows);
    result.Inputs.y=y;
    groups=repelem((1:16).',3); training=result.TrainingRows;
    sample=struct('OriginalRow',training,'Batch',groups(training));
    result.Inputs.Groups=groups;
    result.Inputs.SampleMetadata=struct('OriginalRow',rows,'Batch',groups);
    splits=patworks.modelSelection.makeSplits(numel(training), ...
        Method="group",Groups=groups(training),NumFolds=3,Seed=750);
    selected=patworks.modelSelection.multiIntervalPLSSearch( ...
        X(training,:),y(training,:),Width=8,Components=1:3,Splits=splits, ...
        Strategy="exhaustive",MaxIntervals=2,MaxCandidates=6,Seed=751, ...
        ErrorAction="error",Refit=true, ...
        PreprocessingFactory=@(~) patworks.preprocessing.MeanCenter(), ...
        ModelOptions=struct('Scale',false),Metadata=result.Inputs.Metadata, ...
        SampleMetadata=sample);
    result=searchHoldout(result,selected);
    result.Reason="Exhaustive only over six declared one/two-window subsets; final selection CV is distinct from the untouched-group holdout error.";
end

function result=searchHoldout(result,selected)
    %searchHoldout - Apply an already refitted search winner to held-out rows
    fitted=selected.BestEstimator; metadata=result.Inputs.Metadata;
    prediction=fitted.predict(result.Inputs.X(result.TestRows,:),Metadata=metadata);
    result.Search=selected; result.Pipeline=fitted; result.Prediction=prediction;
    result.RawPredictFcn=@(Xnew) fitted.predict(Xnew,Metadata=metadata);
    result.Evaluation=struct('RMSE',patworks.metrics.rmse( ...
        result.Inputs.y(result.TestRows,:),prediction), ...
        'SelectionCV',selected.BestScore, ...
        'Scope',"Search fitted only development rows; separate untouched generated holdout");
end

function result=multiwayRecipe(result)
    %multiwayRecipe - Project unseen complete batches onto fitted CP factors
    time=[1;-2;3;.5]; spectrum=[2;1;-1;3;.25]; amplitude=(-4:4).';
    tensor=reshape(time,[],1,1).*reshape(spectrum,1,[],1).*reshape(amplitude,1,1,[]);
    training=(1:6).'; test=(7:9).';
    model=patworks.multiway.PARAFAC(NumComponents=1,SampleMode=3,Center=false).fit( ...
        tensor(:,:,training));
    before=model.Factors; scores=model.transform(tensor(:,:,test));
    reconstruction=model.inverseTransform(scores);
    diagnostic=model.diagnostics(tensor(:,:,test));
    metadata=struct('SampleMode',3,'ModeNames',["time","wavelength","batch"], ...
        'TimeAxis',(1:4).','XAxis',1000:100:1400,'XAxisUnits',"nm");
    result.Inputs=struct('X',[],'y',[],'Tensor',tensor,'Metadata',metadata, ...
        'TimeFactor',time,'SpectralFactor',spectrum,'SampleAmplitudes',amplitude);
    result.TrainingRows=training; result.TestRows=test;
    result.Model=model; result.Pipeline=[]; result.Prediction=[]; result.RawPredictFcn=[];
    result.Scores=scores; result.Reconstruction=reconstruction;
    result.RawTransformFcn=@(XnewTensor) model.transform(XnewTensor);
    result.Evaluation=struct('FactorsBefore',{before}, ...
        'ReconstructionRMSE',sqrt(mean((reconstruction-tensor(:,:,test)).^2,'all')), ...
        'QResiduals',diagnostic.QResiduals,'Converged',model.Converged, ...
        'TerminationReason',model.TerminationReason, ...
        'Scope',"Standalone unsupervised CP complete-batch reconstruction; not analyte prediction");
    result.Reason="SampleMode=3 splits batch identities before fitting. Use Model.transform/inverseTransform on tensors; no ordinary numeric Pipeline is created.";
end

function result=montecarloRecipe(result)
    %montecarloRecipe - Bayesian simplex mixture unmixing & spectral perturbation propagation
    template=patworks.Pipeline({ ...
        patworks.preprocessing.SNV(), ...
        patworks.regression.PLS(NumComponents=2,Scale=false)});
    result=fitHoldout(result,template);
    X=result.Inputs.X; metadata=result.Inputs.Metadata;
    result.UncertaintyPropagation=patworks.validation.propagateSpectralUncertainty( ...
        result.Pipeline,X(result.TestRows(1:4),:),XAxis=metadata.XAxis, ...
        NoiseSD=0.01,ShiftSD=1.5,NumSimulations=150,Seed=760);
    grid=linspace(-1,1,24);
    pure=[exp(-((grid+0.4)/0.25).^2); exp(-((grid-0.3)/0.25).^2)];
    mix=[0.65 0.35; 0.25 0.75]*pure;
    result.BayesianCLS=patworks.regression.bayesianCLS(mix,pure, ...
        Constraint="simplex",NumDraws=300,NumWarmup=150,NumChains=2,Seed=761,NJobs=1);
    result.BootstrapJaB=patworks.modelSelection.bootstrapPLS(template, ...
        X(result.TrainingRows,:),result.Inputs.y(result.TrainingRows,:), ...
        NumBootstraps=60,Method="percentile",QueryX=X(result.TestRows(1:4),:), ...
        Metadata=metadata,RandomState=762,NJobs=1);
    result.Reason="Propagates instrument shift/noise through the full Pipeline, unmixes closed simplex fractions on O(K^2) sufficient statistics, and computes simultaneous sup-t and QueryX Jackknife+-after-Bootstrap bounds.";
end

function result=triageRecipe(result)
    %triageRecipe - Direct-Scores inner relations, MCCV outlier map & JSON-ready workflow audit
    template=patworks.Pipeline({ ...
        patworks.preprocessing.MeanCenter(), ...
        patworks.regression.PLS(NumComponents=2,Scale=false,Algorithm="dspls")});
    result=fitHoldout(result,template);
    Xtr=result.Inputs.X(result.TrainingRows,:); ytr=result.Inputs.y(result.TrainingRows,:);
    Xte=result.Inputs.X(result.TestRows,:); yte=result.Inputs.y(result.TestRows,:);
    result.InnerRelations=patworks.inspector.plsInnerRelations( ...
        result.Pipeline,Xtr,ytr,YScoreMode="direct-scores");
    result.MCCV=patworks.outliers.mccvOutlierMap(2,Xtr,ytr,NumIterations=80,Seed=770,NJobs=1);
    [result.WorkflowSummary,result.WorkflowJSON]=patworks.inspector.summarizeWorkflow( ...
        result.Pipeline,Xtr,ytr,XTest=Xte,YTest=yte,Metadata=result.Inputs.Metadata);
    result.Reason="Combines Direct-Scores orthonormal inner relations, MCCV Mean-SD outlier screening, and one-call JSON-ready workflow auditing.";
end

function result=fitHoldout(result,template)
    %fitHoldout - Fit calibration rows and apply one fitted pipeline
    X=result.Inputs.X; y=result.Inputs.y; metadata=result.Inputs.Metadata;
    fitted=template.fit(X(result.TrainingRows,:),y(result.TrainingRows,:),Metadata=metadata);
    prediction=fitted.predict(X(result.TestRows,:),Metadata=metadata);
    result.Pipeline=fitted;
    result.Prediction=prediction;
    result.RawPredictFcn=@(Xnew) fitted.predict(Xnew,Metadata=metadata);
    result.Evaluation=struct('RMSE',patworks.metrics.rmse(y(result.TestRows,:),prediction), ...
        'Scope',"Independent generated holdout; fixed illustrative settings");
end

function result=nestedRecipe(result)
    %nestedRecipe - Evaluate all interval choices inside grouped outer folds
    X=result.Inputs.X(1:36,:); y=result.Inputs.y(1:36,:);
    groups=repelem((1:12).',3);
    sample=struct('OriginalRow',(1:36).','Batch',groups);
    metadata=result.Inputs.Metadata;
    outer=patworks.modelSelection.makeSplits(36, ...
        Method="group",Groups=groups,NumFolds=3,Seed=741);
    evaluation=patworks.modelSelection.nestedValidate(@intervalSearch,X,y, ...
        Splits=outer,Groups=groups,NumInnerFolds=3,Seed=742, ...
        Metadata=metadata,SampleMetadata=sample);
    % A final calibration refit is separate from its honest outer estimate.
    context=struct('Metadata',metadata,'SampleMetadata',sample,'SampleWeights',[]);
    selected=intervalSearch(X,y,outer,context);
    fitted=selected.BestEstimator;
    result.Inputs.X=X; result.Inputs.y=y; result.Inputs.Groups=groups;
    result.Inputs.SampleMetadata=sample;
    result.TestRows=zeros(0,1);
    result.Pipeline=fitted;
    result.Search=selected;
    result.Prediction=evaluation.OutOfFoldPredictions;
    result.Evaluation=evaluation;
    result.RawPredictFcn=@(Xnew) fitted.predict(Xnew,Metadata=metadata);
    result.Reason="Prediction contains outer OOF values; Pipeline is a separate all-calibration refit.";
end

function selected=intervalSearch(X,y,splits,context)
    %intervalSearch - Forward local splits and only their training metadata
    selected=patworks.modelSelection.intervalPLSSearch(X,y, ...
        Width=8,Components=1:2,Splits=splits,ErrorAction="error", ...
        PreprocessingFactory=@(~) patworks.preprocessing.MeanCenter(), ...
        ModelOptions=struct('Scale',false),Metadata=context.Metadata, ...
        SampleMetadata=context.SampleMetadata,SampleWeights=context.SampleWeights);
    selected.SeenOriginalRows=context.SampleMetadata.OriginalRow;
end

function result=contributionsRecipe(result)
    %contributionsRecipe - Preserve wavelengths and compare native distances
    features=[1 3 5 7 9 11 13 15];
    template=patworks.Pipeline({ ...
        patworks.preprocessing.IndexSelector(Features=features), ...
        patworks.regression.PLS(NumComponents=3,Scale=true)});
    result=fitHoldout(result,template);
    X=result.Inputs.X; y=result.Inputs.y; fitted=result.Pipeline;
    metadata=result.Inputs.Metadata; Xtest=X(result.TestRows,:);
    result.Contributions=patworks.inspector.modelContributions( ...
        fitted,Xtest,Metadata=metadata);
    q=fit(patworks.outliers.QResiduals(fitted,Method="percentile"), ...
        X(result.TrainingRows,:),y(result.TrainingRows,:),Metadata=metadata);
    t2=fit(patworks.outliers.HotellingT2(fitted), ...
        X(result.TrainingRows,:),y(result.TrainingRows,:),Metadata=metadata);
    estimator=fitted.Steps{end};
    modelInput=Xtest(:,features);
    result.SelectedIndices=features;
    result.Evaluation.QResiduals=q.predictResiduals(Xtest,Metadata=metadata);
    result.Evaluation.HotellingT2=t2.predictResiduals(Xtest,Metadata=metadata);
    result.Evaluation.ReconstructionResidual=modelInput- ...
        estimator.inverseTransform(estimator.transform(modelInput));
    result.Reason="Native Q/T2 diagnostic attributions use stated units; these are not SHAP or causal effects.";
end

function result=glswRecipe(result,stream)
    %glswRecipe - Fit a compact filter from separate nuisance standards
    nuisance=randn(stream,12,2)*randn(stream,2,24);
    metadata=result.Inputs.Metadata;
    fitMetadata=metadata; fitMetadata.XExternal=nuisance;
    filter=fit(patworks.preprocessing.GLSW( ...
        Alpha=.2,NumComponents=2),result.Inputs.X(result.TrainingRows,:), ...
        Metadata=fitMetadata);
    template=patworks.Pipeline({ ...
        patworks.preprocessing.GLSW(Alpha=.2,NumComponents=2), ...
        patworks.regression.PLS(NumComponents=3,Scale=false)});
    % The external nuisance block is fixed calibration information, not
    % row metadata to be sliced with the analytical sample matrix.
    fitted=template.fit(result.Inputs.X(result.TrainingRows,:), ...
        result.Inputs.y(result.TrainingRows,:),Metadata=fitMetadata);
    Xtest=result.Inputs.X(result.TestRows,:);
    result.Inputs.Nuisance=nuisance;
    result.Inputs.FitMetadata=fitMetadata;
    result.Filter=filter;
    result.FilteredTest=filter.transform(Xtest);
    result.Pipeline=fitted;
    result.Prediction=fitted.predict(Xtest,Metadata=metadata);
    result.RawPredictFcn=@(Xnew) fitted.predict(Xnew,Metadata=metadata);
    result.Evaluation=struct('RMSE',patworks.metrics.rmse( ...
        result.Inputs.y(result.TestRows,:),result.Prediction), ...
        'LowRankApplication',Xtest+((Xtest*filter.Basis).* ...
        (filter.Attenuations.'-1))*filter.Basis.');
end

function result=uncertaintyRecipe(result)
    %uncertaintyRecipe - Keep the complete learned prefix inside calibration
    training=(1:24).'; calibration=(25:36).'; test=(37:48).';
    point=patworks.Pipeline({ ...
        patworks.preprocessing.MeanCenter(), ...
        patworks.regression.PLS(NumComponents=3,Scale=false)});
    wrapper=patworks.regression.SplitConformalRegressor(point,Coverage=.8);
    X=result.Inputs.X; y=result.Inputs.y; metadata=result.Inputs.Metadata;
    fitted=wrapper.fitCalibration(X(training,:),y(training,:), ...
        X(calibration,:),y(calibration,:), ...
        Metadata=metadata,CalibrationMetadata=metadata);
    [lower,upper,prediction,info]=fitted.predictInterval(X(test,:),Metadata=metadata);
    result.TrainingRows=training;
    result.CalibrationRows=calibration;
    result.TestRows=test;
    result.Pipeline=fitted;
    result.Prediction=prediction;
    result.RawPredictFcn=@(Xnew) fitted.predict(Xnew,Metadata=metadata);
    result.Evaluation=struct('Lower',lower,'Upper',upper,'IntervalInfo',info, ...
        'ObservedCoverage',mean(y(test,:)>=lower & y(test,:)<=upper), ...
        'TestCount',numel(test),'Scope',"Marginal row-exchangeable split conformal; observed coverage is not a proof");
end

function result=schemaRecipe(result)
    %schemaRecipe - Align a known permutation using explicit column identity
    metadata=result.Inputs.Metadata;
    metadata.FeatureNames="channel_"+string(1:24);
    metadata.FeatureUnits=repmat("absorbance",1,24);
    result.Inputs.Metadata=metadata;
    template=patworks.Pipeline({ ...
        patworks.io.FeatureSchema(Alignment="reorder"), ...
        patworks.regression.PLS(NumComponents=3,Scale=false)});
    result=fitHoldout(result,template);
    ordered=result.Prediction;
    order=24:-1:1;
    incoming=metadata;
    incoming.FeatureNames=metadata.FeatureNames(order);
    incoming.XAxis=metadata.XAxis(order);
    incoming.FeatureUnits=metadata.FeatureUnits(order);
    permuted=result.Inputs.X(result.TestRows,order);
    fitted=result.Pipeline;
    result.Inputs.Permutation=order;
    result.Inputs.PermutedTest=permuted;
    result.Inputs.PredictionMetadata=incoming;
    result.Prediction=fitted.predict(permuted,Metadata=incoming);
    result.RawPredictFcn=@(Xnew) fitted.predict(Xnew,Metadata=incoming);
    result.Evaluation.OrderedPrediction=ordered;
    result.Reason="RawPredictFcn expects the demonstrated incoming feature order and identities; no interpolation or unit conversion.";
end

function result=svmRecipe(result)
    %svmRecipe - Gate the optional engine and expose only prediction
    result.Capabilities.Native=false;
    result.Capabilities.RequiresStatistics=true;
    [available,reason]=patworks.compose.MatlabEstimator.isAvailable();
    if ~available
        result.Status="skipped"; result.Reason=reason;
        return
    end
    stream=RandStream.getGlobalStream(); state=stream.State;
    cleanup=onCleanup(@() restoreStream(stream,state)); %#ok<NASGU>
    estimator=patworks.compose.MatlabEstimator(Task="regression", ...
        Method="svm",ModelOptions=struct('KernelFunction','linear','Standardize',true),Seed=743);
    template=patworks.Pipeline({ ...
        patworks.preprocessing.SNV(),estimator});
    result=fitHoldout(result,template);
    result.Reason="Calibrated raw-spectrum predictor for external explainers; this recipe implements neither SHAP nor LIME, and scores are not feature explanations.";
end

function restoreStream(stream,state)
    %restoreStream - Restore the exact caller stream after an optional engine
    RandStream.setGlobalStream(stream);
    stream.State=state;
end
