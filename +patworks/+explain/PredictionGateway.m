classdef PredictionGateway
    %PredictionGateway - Choose the one model output (response or class score) to explain
    %   G = patworks.explain.PredictionGateway(MODEL) wraps a fitted model or
    %   pipeline (or a prediction function of raw spectra) so that
    %   predict(G,X) returns one finite number per row: the response, or the
    %   score of one class. Nothing is fitted. Pass G to permutationImportance,
    %   permutationShapley, partialDependence, accumulatedLocalEffects or
    %   mathworksExplain. Use it when the model has several responses or is a
    %   classifier, or to fix Metadata once; for a single-response regression
    %   you can pass the model to those functions directly.
    %
    %   Inputs:
    %       MODEL - fitted value model or full Pipeline (explain the complete
    %               pipeline, not only its last step), or @(Xraw) function
    %               returning one numeric column per row
    %
    %   Options:
    %       Response       - response column to explain; required when the
    %                        model predicts several responses ([])
    %       ClassLabel     - class whose score to explain; required for a
    %                        classifier unless PredictionType="labels" ([])
    %       Metadata       - fixed metadata passed to the model, e.g. XAxis
    %                        for axis-aware preprocessing (struct())
    %       PredictionType - "numeric" (default) or "labels" (class labels,
    %                        for permutationImportance with accuracy only)
    %
    %   Properties: Model, Response, ClassLabel, PredictionType,
    %   ScoreDefinition (what the explained number means), NumFeaturesIn,
    %   Provenance, Metadata.
    %
    %   Notes:
    %       Class scores keep the model's meaning and are not probabilities
    %       (see ScoreDefinition):
    %         PLSDA - its signed binary margin, or the negative distance to
    %                 the class centroid
    %         SIMCA - the negative reduced distance to the class model,
    %                 -sqrt((Q/Qlim)^2 + (T2/T2lim)^2): Q and T² of that
    %                 class's PCA over their limits, the distance of its
    %                 Rule="combined" and NearestClass. 0 at the class
    %                 centre; at least -sqrt(2) inside the combined limit.
    %         KNN   - the weighted vote share of the class among the
    %                 NumNeighbors nearest calibration rows (predictProba)
    %         SVMDA - the scores of its predict
    %       predict leaves the global random stream unchanged.
    %       Guide: docs/EXPLAINABILITY.md.
    %
    %   Example:
    %       d = patworks.datasets.load("beer");
    %       model = fit(patworks.regression.PLS(NumComponents=4), d.role("calibration"));
    %       gateway = patworks.explain.PredictionGateway(model, Metadata=struct("XAxis", d.Axis, "XAxisUnits", d.AxisUnits));
    %       yhat = predict(gateway, d.role("test").X);
    %       disp(gateway.ScoreDefinition), disp(yhat(1:3).')
    %
    %   See also patworks.explain.permutationImportance,
    %   patworks.explain.permutationShapley, patworks.explain.partialDependence
    properties (SetAccess=private)
        Model
        Metadata
        Response
        ClassLabel
        PredictionType="numeric"
        ScoreDefinition="numeric model response"
        NumFeaturesIn=0
        Provenance
    end
    properties (Access=private)
        ClassIndex=[]
        ClassCount=0
    end
    methods
        function obj=PredictionGateway(model,options)
            arguments
                model
                options.Metadata (1,1) {mustBeA(options.Metadata,'struct')}=struct()
                options.Response = []
                options.ClassLabel=[]
                options.PredictionType {mustBeTextScalar,mustBeMember(options.PredictionType,["numeric","labels"])}="numeric"
            end
            target=options.Response;
            if ~isempty(target) && ~(isnumeric(target) && isreal(target) && ...
                    isscalar(target) && isfinite(target) && target>=1 && fix(target)==target)
                error('patworks:explain:TargetIndex','Response must be one positive integer.');
            end
            isFunction=isa(model,'function_handle') && isscalar(model);
            if ~isFunction && ~(isobject(model) && isscalar(model) && ~isa(model,'handle') && ...
                    ismethod(model,'predict') && isprop(model,'IsFitted') && isequal(model.IsFitted,true))
                error('patworks:explain:UnfittedModel','Supply a fitted value model or an explicit prediction function.');
            end
            if ~isFunction, patworks.explain.internal.requireDeterministic(model); end
            obj.Model=model; obj.Metadata=options.Metadata;
            obj.Response=target; obj.ClassLabel=options.ClassLabel;
            obj.PredictionType=string(options.PredictionType);
            kind="response"; interpretation="numeric model response";
            if obj.PredictionType=="labels"
                if ~isempty(target) || ~isempty(options.ClassLabel)
                    error('patworks:explain:ClassLabel','Label prediction cannot also select Response or ClassLabel.');
                end
                kind="class-label"; interpretation="original predicted class labels";
            end
            if ~isFunction
                if isprop(model,'NumFeaturesIn'), obj.NumFeaturesIn=model.NumFeaturesIn; end
                final=model;
                while isa(final,'patworks.Pipeline'), final=final.Steps{end}; end
                if isprop(final,'Classes') && ~isempty(final.Classes)
                    if obj.PredictionType=="labels"
                        obj.ClassCount=numel(final.Classes);
                    elseif isempty(options.ClassLabel)
                        error('patworks:explain:ClassRequired','Select ClassLabel explicitly to explain a class score.');
                    else
                        if ~isempty(target)
                            error('patworks:explain:TargetIndex','ClassLabel and Response are mutually exclusive.');
                        end
                        obj.ClassCount=numel(final.Classes);
                        obj.ClassIndex=selectedClass(options.ClassLabel,final.Classes);
                        kind="class-score";
                        interpretation="unmodified model class score; not assumed calibrated probability";
                    end
                elseif obj.PredictionType=="labels"
                    error('patworks:explain:ClassificationRequired','Label mode requires a fitted classifier or explicit label function.');
                elseif ~isempty(options.ClassLabel)
                    error('patworks:explain:ClassLabel','The supplied model has no fitted Classes.');
                end
            elseif ~isempty(options.ClassLabel)
                error('patworks:explain:ClassLabel','A function must already return its chosen numeric score; omit ClassLabel.');
            end
            obj.ScoreDefinition=interpretation;
            if kind=="class-score" && isa(final,'patworks.classification.PLSDA')
                if obj.ClassCount==2
                    obj.ScoreDefinition="PLSDA binary decision margin multiplied by "+ ...
                        string(2*obj.ClassIndex-3)+"; positive favors selected class; not a probability";
                else
                    obj.ScoreDefinition="PLSDA negative centroid distance for selected class; not a probability";
                end
            end
            if kind=="class-score" && isa(final,'patworks.classification.SIMCA')
                obj.ScoreDefinition="SIMCA negative reduced distance -sqrt((Q/Qlim)^2+(T2/T2lim)^2) "+ ...
                    "to the selected class model; at least -sqrt(2) inside the combined limit; not a probability";
            elseif kind=="class-score" && isa(final,'patworks.classification.KNN')
                obj.ScoreDefinition="k-NN weighted vote share of the selected class among the "+ ...
                    "nearest calibration rows (predictProba); not a calibrated probability";
            end
            interpretation=obj.ScoreDefinition;
            obj.Provenance=struct('ModelClass',string(class(model)), ...
                'FullPipeline',isa(model,'patworks.Pipeline'),'OutputKind',kind, ...
                'Response',target,'TargetIndex',target,'ClassLabel',options.ClassLabel, ...
                'Interpretation',interpretation,'ScoreDefinition',obj.ScoreDefinition, ...
                'MetadataFields',string(fieldnames(options.Metadata)));
        end
        function prediction=predict(obj,X)
            %PREDICT - Evaluate retained raw-space data without fitting
            X=patworks.internal.matrix(X);
            if obj.NumFeaturesIn>0 && size(X,2)~=obj.NumFeaturesIn
                error('patworks:explain:FeatureWidth','Raw predictor width differs from the fitted model.');
            end
            stream=RandStream.getGlobalStream(); state=stream.State;
            cleanup=onCleanup(@() restoreStream(stream,state)); %#ok<NASGU>
            if isa(obj.Model,'function_handle')
                output=obj.Model(X);
            elseif isempty(obj.ClassIndex)
                output=obj.Model.predict(X,Metadata=obj.Metadata);
            else
                [final,processed,metadata]=finalInput(obj.Model,X,obj.Metadata);
                if isa(final,'patworks.classification.PLSDA')
                    scores=final.decisionFunction(processed,Metadata=metadata);
                elseif isa(final,'patworks.classification.SIMCA')
                    info=final.diagnostics(processed);
                    scores=-hypot(info.ReducedQ,info.ReducedT2);
                elseif isa(final,'patworks.classification.KNN')
                    scores=final.predictProba(processed,Metadata=metadata);
                else
                    try
                        [~,scores]=final.predict(processed,Metadata=metadata);
                    catch exception
                        if ismember(string(exception.identifier),["MATLAB:TooManyOutputs","MATLAB:maxlhs"])
                            error('patworks:explain:ClassScoresUnavailable','This classifier exposes no supported continuous score interface; supply an explicit scalar-score function.');
                        end
                        rethrow(exception)
                    end
                end
                validateOutput(scores,size(X,1));
                if isa(final,'patworks.classification.PLSDA') && obj.ClassCount==2 && size(scores,2)==1
                    output=(2*obj.ClassIndex-3)*scores;
                elseif size(scores,2)~=obj.ClassCount
                    error('patworks:explain:Prediction','Class scores must have one column per fitted class.');
                else
                    output=scores(:,obj.ClassIndex);
                end
            end
            if obj.PredictionType=="labels"
                validateLabels(output,size(X,1)); prediction=output; return
            end
            validateOutput(output,size(X,1));
            target=obj.Response;
            if isempty(target)
                if size(output,2)~=1
                    error('patworks:explain:TargetRequired','Select Response for a multiple-response prediction.');
                end
                target=1;
            end
            if target>size(output,2)
                error('patworks:explain:TargetIndex','Response exceeds the prediction width.');
            end
            prediction=double(output(:,target));
        end
    end
end
function validateLabels(value,n)
    valid=isnumeric(value) || islogical(value) || isstring(value) || iscellstr(value) || iscategorical(value);
    if ~valid || ~ismatrix(value) || size(value,1)~=n || size(value,2)~=1 || any(ismissing(value)) || ...
            isnumeric(value) && (~isreal(value) || any(~isfinite(value)))
        error('patworks:explain:Prediction','Label predictions must contain one finite/nonmissing original-type class label per row.');
    end
end
function validateOutput(output,n)
    if ~isnumeric(output) || ~isreal(output) || ~ismatrix(output) || ...
            size(output,1)~=n || size(output,2)<1 || any(~isfinite(output),'all')
        error('patworks:explain:Prediction','Predictions must be finite real numeric N-by-targets values.');
    end
end
function index=selectedClass(label,classes)
    try
        if isstring(classes) || iscellstr(classes), label=string(label); classes=string(classes); end
        [found,index]=ismember(label,classes);
    catch
        found=false; index=[];
    end
    if ~isscalar(found) || ~found || ~isscalar(index)
        error('patworks:explain:ClassLabel','ClassLabel must identify one actual fitted class.');
    end
end
function [model,X,metadata]=finalInput(model,X,metadata)
    while isa(model,'patworks.Pipeline')
        for index=1:numel(model.Steps)-1
            step=model.Steps{index}; X=step.transform(X,Metadata=metadata);
            metadata=step.transformMetadata(metadata);
        end
        model=model.Steps{end};
    end
end
function restoreStream(stream,state)
    RandStream.setGlobalStream(stream); stream.State=state;
end
