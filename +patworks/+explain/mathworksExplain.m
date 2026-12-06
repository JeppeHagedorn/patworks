function result=mathworksExplain(model,X,background,options)
    %mathworksExplain - Explain a prediction with MATLAB's shapley or lime explainers
    %   R = patworks.explain.mathworksExplain(MODEL, X, BACKGROUND) calls the
    %   MathWorks shapley explainer (Statistics and Machine Learning Toolbox)
    %   with the complete fitted model as the prediction function, BACKGROUND
    %   as reference data and X as query points. Method="lime" fits a local
    %   linear surrogate for one query row instead. Use it to compare with
    %   MATLAB's own SHAP or LIME; use permutationShapley for grouped spectra
    %   and without the toolbox.
    %
    %   Inputs:
    %       MODEL      - fitted model or Pipeline, or a PredictionGateway
    %       X          - query rows (at most 16; exactly 1 for "lime")
    %       BACKGROUND - reference rows (at most 64); at most 32 columns
    %
    %   Options:
    %       Method                 - "shapley" (default; interventional) or
    %                                "lime" (linear surrogate)
    %       MaxNumSubsets          - shapley: predictor subsets, at most 1024 (128)
    %       NumSyntheticData       - lime: synthetic samples, at most 5000 (500)
    %       NumImportantPredictors - lime: predictors in the surrogate
    %                                ([] = min(10, columns))
    %       Seed                   - seed of a temporary global stream, restored
    %                                afterwards (2300)
    %       Response, ClassLabel, Metadata - choose the output and pass
    %                                metadata, as in PredictionGateway
    %       MaxEvaluations         - limit on predicted rows; the provider may
    %                                stop partway when reached (100000)
    %       VariableGroups         - not supported; must be empty
    %
    %   Result (struct):
    %       Explainer              - the MathWorks shapley or lime object
    %                                (ShapleyValues, SimpleModel, ...)
    %       Prediction             - model prediction of the query rows
    %       SurrogateAbsoluteError - lime: |surrogate - model| at the query
    %       Backend, Method, Algorithm, Seed, Work, Provenance
    %
    %   Notes:
    %       Errors with patworks:explain:MissingMathWorks when the toolbox or
    %       the MathWorks provider is unavailable or shadowed; check first
    %       with mathworksAvailable. Guide: docs/EXPLAINABILITY.md.
    %       TargetIndex= is a deprecated alias of Response= (warns once per session).
    %       Groups= is a deprecated alias of VariableGroups= (warns once per session).
    %
    %   Example:
    %       % Requires: Statistics
    %       rng(4); X = randn(60, 5); y = X*[1; 2; 0; 0; -1] + 0.1*randn(60, 1);
    %       model = fit(patworks.regression.PLS(NumComponents=3), X, y);
    %       R = patworks.explain.mathworksExplain(model, X(1:2, :), X(11:50, :));
    %       disp(R.Explainer.ShapleyValues)
    %
    %   See also patworks.explain.mathworksAvailable,
    %   patworks.explain.permutationShapley, patworks.explain.PredictionGateway
    arguments
        model
        X {mustBeNumeric,mustBeReal,mustBeFinite,mustBeNonempty}
        background {mustBeNumeric,mustBeReal,mustBeFinite,mustBeNonempty}
        options.Method {mustBeTextScalar,mustBeMember(options.Method,["shapley","lime"])}="shapley"
        options.VariableGroups = []
        options.Groups   % deprecated alias of VariableGroups
        options.MaxNumSubsets (1,1) {mustBeNumeric,mustBeReal,mustBeFinite,mustBeInteger,mustBePositive}=128
        options.NumSyntheticData (1,1) {mustBeNumeric,mustBeReal,mustBeFinite,mustBeInteger,mustBePositive}=500
        options.NumImportantPredictors=[]
        options.Seed (1,1) {mustBeNumeric,mustBeReal,mustBeFinite,mustBeInteger,mustBeNonnegative,mustBeLessThanOrEqual(options.Seed,4294967295)}=2300
        options.Metadata (1,1) {mustBeA(options.Metadata,'struct')}=struct()
        options.Response = []
        options.TargetIndex   % deprecated alias of Response
        options.ClassLabel=[]
        options.MaxEvaluations=100000
    end
    options = patworks.internal.deprecatedOption(options, "Groups", "VariableGroups", "patworks.explain.mathworksExplain", []);
    options = patworks.internal.deprecatedOption(options, "TargetIndex", "Response", "patworks.explain.mathworksExplain", []);
    if ~isempty(options.VariableGroups)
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
    gateway=patworks.explain.internal.gateway(model,options.Metadata,options.Response,options.ClassLabel);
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
