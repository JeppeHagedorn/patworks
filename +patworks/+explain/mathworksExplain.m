function result=mathworksExplain(model,X,background,options)
    %mathworksExplain - Bridge predictResponse raw-pipeline predictions to MATLAB XAI
    %   R = mathworksExplain(MODEL,X,BACKGROUND,Method="shapley") calls
    %   the verified installed MathWorks SHAPLEY provider with a numeric
    %   full-pipeline prediction function and explicit background/query data.
    %   R.Explainer retains its public Shapley table, Intercept and method.
    %
    %   R = mathworksExplain(...,Method="lime") explains one query row
    %   with the verified MathWorks LIME provider. Its public SimpleModel
    %   and observed SurrogateAbsoluteError remain explicit. Fitting an
    %   explanatory surrogate never refits the predictive model.
    %
    %   These optional bridges require Statistics and Machine Learning
    %   Toolbox. They preserve provider conventions and accept no Groups;
    %   use permutationShapley for a native empirical grouped game.
    %   TargetIndex/ClassLabel choose one numeric output, including model
    %   class scores without assuming calibrated probabilities.
    %
    %   MaxEvaluations enforces a hard predicted-row budget at every
    %   callback. Provider calls can exhaust it partway through execution.
    %   Seed controls a temporary global stream restored on success/error.
    %   Inputs are limited to 32 columns, 64 reference rows and 16 query
    %   rows; LIME accepts one query. No pool, path or files are changed.
    %
    %   See also mathworksAvailable, PredictionGateway, permutationShapley
    arguments
        model
        X {mustBeNumeric,mustBeReal,mustBeFinite,mustBeNonempty}
        background {mustBeNumeric,mustBeReal,mustBeFinite,mustBeNonempty}
        options.Method {mustBeTextScalar,mustBeMember(options.Method,["shapley","lime"])}="shapley"
        options.Groups=[]
        options.MaxNumSubsets (1,1) {mustBeNumeric,mustBeReal,mustBeFinite,mustBeInteger,mustBePositive}=128
        options.NumSyntheticData (1,1) {mustBeNumeric,mustBeReal,mustBeFinite,mustBeInteger,mustBePositive}=500
        options.NumImportantPredictors=[]
        options.Seed (1,1) {mustBeNumeric,mustBeReal,mustBeFinite,mustBeInteger,mustBeNonnegative,mustBeLessThanOrEqual(options.Seed,4294967295)}=2300
        options.Metadata (1,1) {mustBeA(options.Metadata,'struct')}=struct()
        options.TargetIndex=[]
        options.ClassLabel=[]
        options.MaxEvaluations=100000
    end
    if ~isempty(options.Groups)
        error('patworks:explain:UnsupportedGroups','MathWorks bridges do not implement grouped games; use native permutationShapley.');
    end
    X=patworks.internal.matrix(X); background=patworks.internal.matrix(background);
    if size(X,2)~=size(background,2)
        error('patworks:explain:FeatureWidth','Query and background widths must agree.');
    end
    if size(X,1)>16 || size(background,1)>64 || size(X,2)>32 || ...
            options.MaxNumSubsets>1024 || options.NumSyntheticData>5000
        error('patworks:explain:Limits','Optional bridge limits are 16 queries, 64 references, 32 columns, 1024 subsets and 5000 synthetic rows.');
    end
    if string(options.Method)=="lime" && size(X,1)~=1
        error('patworks:explain:LimeQuery','LIME explains exactly one query row per call.');
    end
    k=options.NumImportantPredictors;
    if isempty(k), k=min(10,size(X,2)); end
    if ~isnumeric(k) || ~isreal(k) || ~isscalar(k) || ~isfinite(k) || k<1 || k>size(X,2) || fix(k)~=k
        error('patworks:explain:Feature','NumImportantPredictors must be between one and the raw column count.');
    end
    k=double(k);
    subsetCount=double(options.MaxNumSubsets); syntheticCount=double(options.NumSyntheticData);
    [available,reason]=patworks.explain.mathworksAvailable(options.Method);
    if ~available, error('patworks:explain:MissingMathWorks','%s',reason); end
    provider=str2func(char(options.Method)); binding=functions(provider);
    expected=which(char(options.Method));
    verified=isfield(binding,'file') && ~isempty(binding.file) && ...
        strcmpi(strrep(binding.file,'\','/'),strrep(expected,'\','/'));
    if isfield(binding,'file') && isempty(binding.file)
        description=meta.class.fromName(char(options.Method));
        declaration=['(?m)^classdef[^\r\n]*\s' char(options.Method) '(?:\s|<|$)'];
        required=["BlackboxModel","BlackboxFitted","X"];
        verified=isfield(binding,'function') && strcmp(binding.function,char(options.Method)) && ...
            ~isempty(description) && strcmp(description.Name,char(options.Method)) && ...
            all(ismember(required,string({description.PropertyList.Name}))) && ...
            ~isempty(regexp(fileread(expected),declaration,'once'));
    end
    if ~verified
        error('patworks:explain:ProviderConflict','The bound explainer differs from the verified MathWorks provider.');
    end
    gateway=patworks.explain.internal.gateway(model,options.Metadata,options.TargetIndex,options.ClassLabel);
    patworks.explain.internal.continuous(gateway);
    evaluator=patworks.explain.internal.Evaluator(gateway,options.MaxEvaluations);
    predictResponse=@(data) evaluator.predict(data);
    original=RandStream.getGlobalStream(); state=original.State;
    cleanup=onCleanup(@() restoreStream(original,state)); %#ok<NASGU>
    RandStream.setGlobalStream(RandStream('mt19937ar','Seed',double(options.Seed)));
    if string(options.Method)=="shapley"
        explainer=provider(predictResponse,background,'QueryPoints',X, ...
            'Method','interventional','MaxNumSubsets',subsetCount,'UseParallel',false);
        algorithm=string(explainer.Method); fidelity=[];
    else
        explainer=provider(predictResponse,background,'Type','regression','QueryPoint',X, ...
            'NumImportantPredictors',k,'NumSyntheticData',syntheticCount, ...
            'SimpleModelType','linear');
        algorithm="LIME-linear-surrogate";
        fidelity=abs(explainer.SimpleModelFitted-explainer.BlackboxFitted);
    end
    provenance=gateway.Provenance;
    provenance.Provider="MATLAB/toolbox/stats/responsible/"+string(options.Method);
    provenance.ProviderRelease=string(version('-release'));
    result=struct('Backend',"MathWorks",'Method',string(options.Method), ...
        'Algorithm',algorithm,'Explainer',explainer,'Prediction',explainer.BlackboxFitted, ...
        'SurrogateAbsoluteError',fidelity,'Work',evaluator.work(),'Provenance',provenance, ...
        'Seed',double(options.Seed));
end
function restoreStream(stream,state)
    RandStream.setGlobalStream(stream); stream.State=state;
end
