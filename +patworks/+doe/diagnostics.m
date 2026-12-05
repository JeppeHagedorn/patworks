function result=diagnostics(plan,options)
    %diagnostics - Assess model rank, aliasing and design precision
    %   RESULT = diagnostics(PLAN) assesses the plan's explicit model
    %   matrix. AliasDirections spans unidentifiable coefficient changes.
    %
    %   RESULT = diagnostics(...,PredictionRuns=RUNS) also returns scaled
    %   prediction variance c*inv(C'*C)*c' for physical RUNS. It excludes
    %   residual variance. Rank-deficient designs return NaN prediction
    %   variances rather than silently interpreting a generalized inverse.
    %
    %   See also design, modelMatrix, fitResponseSurface
    arguments
        plan (1,1) struct
        options.PredictionRuns {mustBeA(options.PredictionRuns,'table')} = table()
    end
    [matrix,terms]=patworks.doe.modelMatrix(plan.Schema,plan.PhysicalRuns, ...
        Model=plan.Model,Terms=plan.Terms);
    values=svd(matrix); q=size(matrix,2);
    tolerance=max(size(matrix))*eps(max([values;1]));
    modelRank=sum(values>tolerance);
    aliases=null(matrix,tolerance);
    fullRank=modelRank==q;
    variance=[]; leverage=NaN(size(matrix,1),1); logDet=-Inf;
    condition=Inf;
    if fullRank
        condition=values(1)/values(q);
        [~,r]=qr(matrix,0);
        leverage=sum((matrix/r).^2,2);
        logDet=2*sum(log(abs(diag(r))));
        if ~isempty(options.PredictionRuns)
            predicted=patworks.doe.modelMatrix(plan.Schema,options.PredictionRuns, ...
                Model=plan.Model,Terms=terms.Terms);
            variance=sum((predicted/r).^2,2);
        end
    elseif ~isempty(options.PredictionRuns)
        plan.Schema.encode(options.PredictionRuns);
        variance=NaN(height(options.PredictionRuns),1);
    end
    norms=sqrt(sum(matrix.^2,1));
    normalized=matrix./max(norms,eps);
    result=struct('Rank',modelRank,'NumTerms',q,'NumRuns',size(matrix,1), ...
        'ResidualDegreesOfFreedom',size(matrix,1)-modelRank, ...
        'IsFullRank',fullRank,'ConditionNumber',condition, ...
        'SingularValues',values,'AliasDirections',aliases, ...
        'NormalizedTermGram',normalized.'*normalized, ...
        'PredictionVariance',variance,'Leverage',leverage, ...
        'LogDetInformation',logDet,'TermNames',terms.TermNames, ...
        'DroppedMixtureFactors',terms.DroppedMixtureFactors, ...
        'Scope',"Conditional on the stated model; blocks and correlated errors are not fitted effects");
end
