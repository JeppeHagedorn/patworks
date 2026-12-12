function data=influenceRefit(data,context,nJobs,rows)
    %influenceRefit - Measure explicit deleted-case prediction changes
    %   D = influenceRefit(D,C,J) refits fixed-setting native regression
    %   definitions independently after deleting each calibration row.
    %   D = influenceRefit(D,C,J,ROWS) deletes and refits only ROWS; every
    %   other row is NaN with status "not-requested". Each deleted fit is
    %   independent of the others, so a row's value does not depend on ROWS.
    %
    %   The value is the deletion form of Cook's distance (Cook 1977):
    %       D_i = ||yhat - yhat_(i)||^2 / (p*s^2),  s^2 = SSE/df,
    %   per response, with yhat_(i) the predictions for all n rows of the
    %   model refitted without row i (preprocessing included), p the rank
    %   of the regression design (DesignRank) and df = n - p. For ordinary
    %   least squares without preprocessing it equals the classical
    %   leverage form e_i^2/(p*s^2) * h_i/(1-h_i)^2 (Cook & Weisberg 1982)
    %   computed by regressionInfluence (ExactClassicalCook). For PCR and
    %   PLS, p is the rank of the score design of A components (plus the
    %   intercept), the same normaliser as the fixed-score Cook's distance,
    %   but the refit also re-estimates the scores, so this is a Cook-style
    %   measure of the whole calibration, not the classical identity.
    %   regressionInfluence stores ResidualScale = max|e| and
    %   ScaledResidualEnergy = sum((e/max|e|).^2) = SSE/max|e|^2; both the
    %   numerator and the denominator below are divided by max|e|^2, which
    %   cancels and only keeps squared sums away from overflow and underflow.
    %
    %   References:
    %       Cook, R.D. (1977). Detection of influential observation in linear
    %       regression. Technometrics 19, 15-18.
    %       Cook, R.D., Weisberg, S. (1982). Residuals and Influence in
    %       Regression. Chapman & Hall.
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
    % Denominator = p*(SSE/max|e|^2)/df = p*s^2/max|e|^2 (see the header).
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
            % h_i = 1 to round-off: row i alone determines a direction of
            % the design, so the model without it is not estimable in that
            % direction and D_i is undefined (as in the leverage form),
            % even if the refit itself ran.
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
    % Refit without ROW (prefix steps and model) and return D_i for every
    % component count; failures are recorded, not thrown.
    paths=numel(context.Counts);n=size(context.RawX,1);q=size(context.Y,2);
    result=struct('Distance',NaN(1,q,paths),'Status',repmat("failed",1,paths), ...
        'Identifier',strings(1,paths),'Message',strings(1,paths));
    % A refit may draw random numbers (randomised steps or solvers): the
    % caller's global stream is restored, so results do not depend on
    % the order or worker of the refits.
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
    % D_i = sum((yhat - yhat_(i)).^2)/(p*s^2), both parts scaled by max|e|^2.
    if any(~isfinite(prediction),'all')
        error('patworks:diagnostics:InfluenceNumerics','Deleted-fit predictions must remain finite.');
    end
    difference=reference.Predictions(:,:,path)-prediction;
    scaled=difference./reference.ResidualScale(1,:,path);
    value=sum(scaled.^2,1)./reference.Denominator(1,:,path);
end

function model=terminalTemplate(context)
    % An unfitted copy of the final estimator with the user's settings and
    % the largest requested component count: one refit per deleted row
    % gives every smaller count (predictAllComponents, or the leading PCR
    % scores). NJobs=1 because the deleted fits already run in parallel;
    % PLS has no FitIntercept or NJobs option (it always centres).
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
    % Static Metadata plus SampleMetadata sliced to ROWS.
    metadata=context.Metadata;names=fieldnames(context.SampleMetadata);
    for index=1:numel(names)
        value=context.SampleMetadata.(names{index});subscripts=repmat({':'},1,ndims(value));
        subscripts{1}=rows;metadata.(names{index})=value(subscripts{:});
    end
end

function restoreRandom(stream,state)
    % Reinstate the caller's global stream and its state.
    RandStream.setGlobalStream(stream);stream.State=state;
end
