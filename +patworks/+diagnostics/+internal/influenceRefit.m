function data=influenceRefit(data,context,nJobs,rows)
    %influenceRefit - Measure explicit deleted-case prediction changes
    %   D = influenceRefit(D,C,J) refits fixed-setting native regression
    %   definitions independently after deleting each calibration row.
    %   D = influenceRefit(D,C,J,ROWS) deletes and refits only ROWS; every
    %   other row is NaN with status "not-requested". Each deleted fit is
    %   independent of the others, so a row's value does not depend on ROWS.
    %
    %   See also patworks.diagnostics.regressionInfluence
    n=size(context.RawX,1);paths=numel(context.Counts);q=size(context.Y,2);
    if nargin<4,rows=(1:n).';end
    rows=reshape(rows,[],1);
    names=fieldnames(context.Metadata);
    featureFields=["XAxis","XAxisUnits","FeatureNames","FeatureUnits"];
    for index=1:numel(names)
        value=context.Metadata.(names{index});
        if n>1 && size(value,1)==n && ~ismember(string(names{index}),featureFields)
            error('patworks:diagnostics:InfluenceMetadata', ...
                'Potentially row-aligned Metadata must be moved to SampleMetadata for deletion refits.');
        end
    end
    for index=1:numel(context.Prefix)
        if isprop(context.Prefix{index},'Model') || isprop(context.Prefix{index},'SourceModel')
            error('patworks:diagnostics:InfluenceRefitPrefix', ...
                'A prefix with a previously fitted model dependency needs an explicit fresh-fit definition; it cannot be silently reused during deletion.');
        end
    end
    execution=patworks.internal.parallelPlan(numel(rows),NJobs=nJobs, ...
        WorkEstimate=double(numel(rows))*numel(context.RawX)*max(context.Counts), ...
        TaskName="deleted-case regression influence");
    reference=struct('Predictions',data.ModelPredictions,'ResidualScale',data.ResidualScale, ...
        'Denominator',reshape(data.DesignRank,1,1,[]).*data.ScaledResidualEnergy./reshape(data.ResidualDF,1,1,[]));
    parts=patworks.internal.executeTasks(@(task)deletedFit(rows(task),context,reference),execution);
    distance=NaN(n,q,paths);defined=false(n,q,paths);status=repmat("not-requested",n,paths);
    identifiers=strings(n,paths);messages=strings(n,paths);
    for task=1:numel(rows)
        row=rows(task);part=parts{task};
        for path=1:paths
            status(row,path)=part.Status(path);identifiers(row,path)=part.Identifier(path);messages(row,path)=part.Message(path);
            if part.Status(path)~="ok",continue;end
            if data.HighLeverage(row,path)
                status(row,path)="deleted-design-not-estimable";continue
            end
            value=part.Distance(1,:,path);
            valid=~data.PerfectFit(1,:,path) & data.ResidualDFValid(path) & isfinite(value) & data.ValidComponents(path);
            value(~valid)=NaN;distance(row,:,path)=value;defined(row,:,path)=valid;
        end
    end
    data.CooksDistance=distance;data.Defined=defined;data.Method="refit";
    data.Definition="deleted-case-prediction-influence";
    data.RefitsPreprocessing=~isempty(context.Prefix);data.RefitsLatentBasis=~context.IsMLR;
    data.ExactEndToEndRefit=true;data.ExactClassicalCook=context.IsMLR && isempty(context.Prefix);
    data.RefitStatus=status;data.RefitErrorIdentifier=identifiers;data.RefitMessage=messages;
    data.ComponentFitStrategy="one maximum-component model per deleted row";
    data.PlannedDeletedFits=numel(rows);data.SuccessfulDeletedFits=nnz(cellfun(@(p)all(p.Status=="ok"),parts));
    data.Execution=execution;
end

function result=deletedFit(row,context,reference)
    paths=numel(context.Counts);n=size(context.RawX,1);q=size(context.Y,2);
    result=struct('Distance',NaN(1,q,paths),'Status',repmat("failed",1,paths), ...
        'Identifier',strings(1,paths),'Message',strings(1,paths));
    stream=RandStream.getGlobalStream();state=stream.State;
    randomCleanup=onCleanup(@()restoreRandom(stream,state)); %#ok<NASGU>
    serialCleanup=patworks.internal.serialExecutionScope(1); %#ok<NASGU>
    try
        keep=(1:n)'~=row;trainingMetadata=metadataFor(context,find(keep));
        predictionMetadata=metadataFor(context,(1:n)');
        terminal=terminalTemplate(context);
        X=context.RawX(keep,:);query=context.RawX;
        for index=1:numel(context.Prefix)
            step=context.Prefix{index};
            [X,step]=step.fitTransform(X,context.Y(keep,:),Metadata=trainingMetadata);
            query=step.transform(query,Metadata=predictionMetadata);
            trainingMetadata=step.transformMetadata(trainingMetadata);
            predictionMetadata=step.transformMetadata(predictionMetadata);
            if size(X,1)~=nnz(keep) || size(query,1)~=n
                error('patworks:diagnostics:InfluenceRows','Deleted fits require row-preserving preprocessing.');
            end
        end
        fitted=terminal.fit(X,context.Y(keep,:),Metadata=trainingMetadata);
        if context.IsMLR
            prediction=fitted.predict(query,Metadata=predictionMetadata);
            result.Distance(1,:,1)=predictionChange(prediction,reference,1);result.Status(1)="ok";
        elseif context.IsPCR
            scores=fitted.transform(query,Metadata=predictionMetadata);
            for path=1:paths
                a=context.Counts(path);
                prediction=scores(:,1:a)*fitted.ScoreCoefficients(1:a,:)+fitted.YMean;
                result.Distance(1,:,path)=predictionChange(prediction,reference,path);
                result.Status(path)="ok";
            end
        else
            prediction=fitted.predictAllComponents(query,Metadata=predictionMetadata);
            for path=1:paths
                a=context.Counts(path);
                if a>fitted.MaxStableComponents
                    result.Status(path)="unstable-deleted-components";
                else
                    result.Distance(1,:,path)=predictionChange(reshape(prediction(a,:,:),n,q),reference,path);
                    result.Status(path)="ok";
                end
            end
        end
    catch problem
        result.Status(:)="failed";result.Identifier(:)=string(problem.identifier);result.Message(:)=string(problem.message);
        result.Distance(:)=NaN;
    end
end

function value=predictionChange(prediction,reference,path)
    if any(~isfinite(prediction),'all')
        error('patworks:diagnostics:InfluenceNumerics','Deleted-fit predictions must remain finite.');
    end
    difference=reference.Predictions(:,:,path)-prediction;
    scaled=difference./reference.ResidualScale(1,:,path);
    value=sum(scaled.^2,1)./reference.Denominator(1,:,path);
end

function model=terminalTemplate(context)
    original=context.Estimator;
    if context.IsMLR
        model=patworks.regression.MLR(FitIntercept=original.FitIntercept,Scale=original.Scale,NJobs=1);
    elseif context.IsPCR
        model=patworks.regression.PCR(NumComponents=max(context.Counts), ...
            FitIntercept=original.FitIntercept,Scale=original.Scale,NJobs=1);
    else
        model=patworks.regression.PLS(NumComponents=max(context.Counts), ...
            Scale=original.Scale,Algorithm=original.Algorithm,DType=original.DType);
    end
end

function metadata=metadataFor(context,rows)
    metadata=context.Metadata;names=fieldnames(context.SampleMetadata);
    for index=1:numel(names)
        value=context.SampleMetadata.(names{index});subscripts=repmat({':'},1,ndims(value));
        subscripts{1}=rows;metadata.(names{index})=value(subscripts{:});
    end
end

function restoreRandom(stream,state)
    RandStream.setGlobalStream(stream);stream.State=state;
end
