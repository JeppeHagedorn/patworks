classdef PredictionGateway
    %PredictionGateway - Select one numeric output of a fitted pipeline to explain
    %   G = PredictionGateway(MODEL) retains a fitted value model or an
    %   explicit function accepting raw sample rows. No fitting occurs.
    %   G.predict(X) returns one finite, real numeric response per row.
    %
    %   G = PredictionGateway(...,TargetIndex=K,Metadata=M) selects a
    %   response and forwards static raw-space metadata through MODEL.
    %   Multiple responses require an explicit TargetIndex. Metadata is
    %   fixed context, not inferred or automatically sliced row metadata.
    %
    %   G = PredictionGateway(...,ClassLabel=C) selects an actual class
    %   from the final estimator's Classes and second PREDICT output.
    %   Fitted pipeline prefixes and their metadata are applied first.
    %   Scores retain their model meaning; probabilities are not assumed.
    %   An explicit function can instead supply a preselected numeric score.
    %   Native PLSDA uses its signed binary margin or multiclass negative
    %   centroid distance; ScoreDefinition records the exact convention.
    %
    %   PredictionType="labels" retains original class labels for
    %   classification permutation importance. Continuous explainers reject
    %   this mode; class labels are never silently cast to response scores.
    %
    %   Predictions preserve the caller's exact random stream and state.
    %   The supplied prediction function must itself represent a fitted,
    %   deterministic prediction procedure, without training side effects.
    %
    %   See also permutationImportance, permutationShapley
    properties (SetAccess=private)
        Model
        Metadata
        TargetIndex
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
                options.TargetIndex=[]
                options.ClassLabel=[]
                options.PredictionType {mustBeTextScalar,mustBeMember(options.PredictionType,["numeric","labels"])}="numeric"
            end
            target=options.TargetIndex;
            if ~isempty(target) && ~(isnumeric(target) && isreal(target) && ...
                    isscalar(target) && isfinite(target) && target>=1 && fix(target)==target)
                error('patworks:explain:TargetIndex','TargetIndex must be one positive integer.');
            end
            isFunction=isa(model,'function_handle') && isscalar(model);
            if ~isFunction && ~(isobject(model) && isscalar(model) && ~isa(model,'handle') && ...
                    ismethod(model,'predict') && isprop(model,'IsFitted') && isequal(model.IsFitted,true))
                error('patworks:explain:UnfittedModel','Supply a fitted value model or an explicit prediction function.');
            end
            if ~isFunction, patworks.explain.internal.requireDeterministic(model); end
            obj.Model=model; obj.Metadata=options.Metadata;
            obj.TargetIndex=target; obj.ClassLabel=options.ClassLabel;
            obj.PredictionType=string(options.PredictionType);
            kind="response"; interpretation="numeric model response";
            if obj.PredictionType=="labels"
                if ~isempty(target) || ~isempty(options.ClassLabel)
                    error('patworks:explain:ClassLabel','Label prediction cannot also select TargetIndex or ClassLabel.');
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
                            error('patworks:explain:TargetIndex','ClassLabel and TargetIndex are mutually exclusive.');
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
            interpretation=obj.ScoreDefinition;
            obj.Provenance=struct('ModelClass',string(class(model)), ...
                'FullPipeline',isa(model,'patworks.Pipeline'),'OutputKind',kind, ...
                'TargetIndex',target,'ClassLabel',options.ClassLabel, ...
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
            target=obj.TargetIndex;
            if isempty(target)
                if size(output,2)~=1
                    error('patworks:explain:TargetRequired','Select TargetIndex for a multiple-response prediction.');
                end
                target=1;
            end
            if target>size(output,2)
                error('patworks:explain:TargetIndex','TargetIndex exceeds the prediction width.');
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
