function result=diagnostics(plan,options)
    %diagnostics - Check whether a plan can estimate its model, and how precisely
    %   RESULT = patworks.doe.diagnostics(PLAN) reports the rank, condition
    %   number, aliasing and leverage of the plan's model matrix. Use it after
    %   design (which stores it in PLAN.Diagnostics) or after you change the
    %   runs, to see whether every model term can be estimated.
    %
    %   Inputs:
    %       PLAN - struct from patworks.doe.design
    %
    %   Options:
    %       PredictionRuns - table of physical settings at which to report the
    %                        scaled prediction variance (default none)
    %
    %   Result:
    %       Rank, NumTerms, NumRuns, ResidualDegreesOfFreedom, IsFullRank
    %       ConditionNumber, SingularValues, LogDetInformation
    %       AliasDirections    - null-space directions (coefficient changes
    %                            the runs cannot distinguish)
    %       NormalizedTermGram - term-by-term correlation-like matrix
    %       Leverage           - per run
    %       PredictionVariance - c*inv(C'*C)*c' at PredictionRuns, without the
    %                            residual variance (NaN when rank deficient)
    %       TermNames, DroppedMixtureFactors
    %
    %   Example:
    %       factors = patworks.doe.FactorSchema(["Temperature","pH"], Bounds=[20 80; 4 8]);
    %       plan = patworks.doe.design(factors, Replicates=2);
    %       info = patworks.doe.diagnostics(plan, PredictionRuns=plan.PhysicalRuns(1:3,:));
    %       disp(info.ConditionNumber)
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
