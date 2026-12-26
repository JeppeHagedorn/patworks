function result=diagnostics(plan,options)
    %diagnostics - Check whether a plan can estimate its model, and how precisely
    %   RESULT = patworks.doe.diagnostics(PLAN) reports the rank, condition
    %   number, aliasing and leverage of the plan's model matrix, and how
    %   precisely the plan predicts over the feasible region. Use it after
    %   design (which stores it in PLAN.Diagnostics) or after you change the
    %   runs, to see whether every model term can be estimated, and to compare
    %   plans for the same factors and model.
    %
    %   Inputs:
    %       PLAN - struct from patworks.doe.design
    %
    %   Options:
    %       PredictionRuns - table of physical settings at which to report the
    %                        scaled prediction variance; the average and the
    %                        maximum are then taken over these settings instead
    %                        of the feasible region (default none)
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
    %       DEfficiency        - det(C'*C)^(1/NumTerms)/NumRuns on the coded
    %                            scale; 1 for an orthogonal two-level plan, 0
    %                            when rank deficient. It depends on the coding
    %                            and is small for mixtures: compare it only
    %                            between plans for the same factors and model
    %       AveragePredictionVariance - PredictionVariance averaged over the
    %                            region (the I-criterion); lower is better
    %       MaxPredictionVariance - largest value found over a grid or sample
    %                            of the region and the plan's runs, so a lower
    %                            bound of the true maximum
    %       GEfficiency        - NumTerms/(NumRuns*MaxPredictionVariance), so
    %                            an upper bound of the true G-efficiency
    %       PredictionRegion   - Source and NumPoints of the region, MomentRank
    %                            (independent terms it covers), CheckSource
    %                            and NumCheckPoints of the maximum
    %       The average, the maximum and GEfficiency are NaN when the plan is rank
    %       deficient.
    %
    %   Notes:
    %       The feasible region is the declared bounds, cut by the ConstraintFcn
    %       of the plan, with every setting equally likely. Candidate Levels of
    %       a continuous factor do not restrict it. PredictionRegion.Source is
    %       "analytic" when the average is exact, "sampled" when bounded
    %       mixtures or a constraint need a sample (up to 20000 points, the
    %       same on every call), and "prediction-runs" for listed settings. A
    %       region that cannot be sampled is replaced by the feasible points of
    %       the candidate grid ("candidate-grid"), the candidates of the plan
    %       ("candidates") or the plan's own runs ("plan-runs").
    %       ConstraintFcn is called on tables of at most 20000 rows, fewer than
    %       260000 rows in all; PredictionRuns avoids those calls. A plan
    %       without a stored Region is treated as unconstrained.
    %
    %   References:
    %       Kiefer, J. and Wolfowitz, J. (1960). The equivalence of two
    %         extremum problems. Canadian J. Math. 12, 363-366.
    %       Hardin, R.H. and Sloane, N.J.A. (1993). A new approach to the
    %         construction of optimal designs. J. Stat. Planning and Inference
    %         37, 339-369.
    %       Atkinson, A.C., Donev, A.N. and Tobias, R.D. (2007). Optimum
    %         Experimental Designs, with SAS. Oxford University Press.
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
    % plan.Region holds predictionRegion options, so that this call and the
    % one inside design describe the same region.
    definition=struct('PredictionRuns',options.PredictionRuns);
    if isfield(plan,'Region')
        definition=plan.Region;
        if ~isempty(options.PredictionRuns)
            definition.PredictionRuns=options.PredictionRuns;
        end
    end
    [~,modelInfo]=patworks.doe.modelMatrix(plan.Schema,plan.PhysicalRuns, ...
        Model=plan.Model,Terms=plan.Terms);
    settings=namedargs2cell(definition);
    region=patworks.doe.internal.predictionRegion(plan.Schema,modelInfo,settings{:});
    result=patworks.doe.internal.planDiagnostics(plan,region);
end
