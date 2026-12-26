function A=aliasMatrix(plan,options)
    %aliasMatrix - Show how omitted terms bias the estimated model terms
    %   A = patworks.doe.aliasMatrix(PLAN, Omitted=M) returns the alias matrix
    %   of a plan: if the response also depends on terms that the stated model
    %   leaves out, each estimated coefficient is shifted by its row of A
    %   times the omitted coefficients. Use it to choose between screening
    %   plans, or to see which interactions could explain an active effect.
    %
    %   Inputs:
    %       PLAN - struct from patworks.doe.design
    %
    %   Options:
    %       Omitted - terms that may exist but are not in the stated model:
    %                 "interactions" (default; two-factor products),
    %                 "quadratic" (products and squares) or "purequadratic"
    %                 (squares). Terms of the plan's own model are left out
    %
    %   Result:
    %       A - table with one row per term of the plan (row names) and one
    %           variable per omitted term, named as in modelMatrix. 0 means
    %           that the omitted term does not disturb the estimate; 1 or -1
    %           between two-level terms means that they are fully aliased.
    %           Without omitted terms the table has no variables. Names longer
    %           than MATLAB allows for a table variable are shortened;
    %           VariableDescriptions has them in full
    %
    %   Notes:
    %       With X1 the columns of the stated model and X2 those of the omitted
    %       terms, both on the coded scale, A = X1\X2. Categorical factors use
    %       effect coding (see modelMatrix), so a balanced plan shows zeros
    %       whichever label comes first. Explicit Terms that hold a product or
    %       some indicators of a category without the lower-order terms describe
    %       another model in effect coding than the one fitResponseSurface
    %       fits; all columns then use treatment coding, as the fit does.
    %       Entries below 1e-12 are set to 0. The plan must be able to estimate
    %       its own model (error otherwise).
    %
    %   References:
    %       Box, G.E.P. and Wilson, K.B. (1951). On the experimental attainment
    %         of optimum conditions. J. R. Stat. Soc. B 13, 1-45.
    %
    %   Example:
    %       factors = patworks.doe.FactorSchema(["Temperature","pH","Time"], Bounds=[20 80; 4 8; 1 5]);
    %       plan = patworks.doe.design(factors, Family="fractional-factorial", Generators="a b ab");
    %       A = patworks.doe.aliasMatrix(plan)
    %
    %   See also design, diagnostics, modelMatrix
    arguments
        plan (1,1) struct
        options.Omitted {mustBeTextScalar,mustBeMember(options.Omitted, ...
            ["interactions","quadratic","purequadratic"])} = "interactions"
    end
    [stated,info]=patworks.doe.modelMatrix(plan.Schema,plan.PhysicalRuns, ...
        Model=plan.Model,Terms=plan.Terms,CategoryCoding="treatment");
    if ~hasFullColumnRank(stated)
        error('patworks:doe:RankDeficient', ...
            'The plan cannot estimate its stated model; the alias matrix is not defined.');
    end
    % Effect coding gives nicer numbers but may only replace the coding of the
    % fit when both describe the same model.
    coding="treatment";
    effect=patworks.doe.modelMatrix(plan.Schema,plan.PhysicalRuns, ...
        Model=plan.Model,Terms=plan.Terms,CategoryCoding="effect");
    [u,~]=qr(stated,"econ");
    outside=effect-u*(u.'*effect);
    if hasFullColumnRank(effect) && norm(outside,"fro")<=1e-8*norm(effect,"fro")
        coding="effect";
        stated=effect;
    end
    [wider,widerInfo]=patworks.doe.modelMatrix(plan.Schema,plan.PhysicalRuns, ...
        Model=options.Omitted,CategoryCoding=coding);
    omitted=~ismember(widerInfo.Terms,info.Terms,'rows');
    [u,r]=qr(stated,"econ");
    values=r\(u.'*wider(:,omitted));
    values(abs(values)<1e-12)=0;
    A=array2table(values,RowNames=cellstr(info.TermNames));
    if any(omitted)
        names=widerInfo.TermNames(omitted);
        A.Properties.VariableNames=cellstr( ...
            matlab.lang.makeUniqueStrings(names,{},namelengthmax));
        A.Properties.VariableDescriptions=cellstr(names);
    end
end

function full=hasFullColumnRank(matrix)
    singular=svd(matrix);
    full=sum(singular>max(size(matrix))*eps(max([singular;1])))==size(matrix,2);
end
