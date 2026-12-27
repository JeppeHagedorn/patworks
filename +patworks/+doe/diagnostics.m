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
    %                            (fixed block effects count as fitted)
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
    %       RelativeStandardError - standard error of every term, in the order
    %                            of TermNames, divided by the run-to-run
    %                            standard deviation
    %       WholePlotDegreesOfFreedom, BlockDegreesOfFreedom,
    %       RunDegreesOfFreedom - what is left to estimate the variance between
    %                            whole plots, between random blocks and between
    %                            runs; NaN for a part the plan does not have.
    %                            fitResponseSurface needs at least 1 of each;
    %                            aim for 3 or more between whole plots
    %       ErrorStructure     - the error structure of the plan (see design)
    %       PotentialTerms     - only for a plan made with PotentialTerms: a
    %                            table that says for every such term what the
    %                            runs can tell about it, see Notes
    %       The average, the maximum, GEfficiency and RelativeStandardError are
    %       NaN when the plan is rank deficient.
    %
    %   Notes:
    %       For a plan with whole plots or BlockEffects (see design) C'*C is
    %       replaced by C'*inv(V)*C, where V holds the assumed variances of the
    %       runs in units of the run-to-run variance; fixed block effects are
    %       taken out first. Leverage is then the variance of the fitted mean at
    %       each run. DEfficiency and GEfficiency cannot reach 1 with whole
    %       plots: the best plan for two two-level factors in 4 whole plots of 2
    %       runs has 0.48 and 0.43. Compare them only between plans with the same
    %       factors, model, number of runs and error structure.
    %
    %       PotentialTerms has these variables. Term. EstimableAlone: the
    %       coefficient can be estimated when this term is added to the stated
    %       model and all other potential terms are zero; the labels of one
    %       category, or the parts of one mixture, are added together.
    %       EstimableTogether: it can be estimated with all potential terms in
    %       the model. LargestAlias: the largest shift that a coefficient of 1
    %       causes in a term of the stated model other than the intercept, when
    %       the potential term is left out, and ShiftedTerm: the name of that
    %       term ("" without a shift). A term with false in both columns cannot
    %       be estimated from these runs at all, and one that is only estimable
    %       alone can be another potential term in disguise. When the stated
    %       model is rank deficient nothing is estimable and LargestAlias is
    %       NaN. A potential term that you add to plan.Terms is part of the
    %       stated model and has no row. All other fields treat the potential
    %       terms as zero.
    %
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
    %       Jones, B. and Goos, P. (2012). I-optimal versus D-optimal split-plot
    %         response surface designs. J. Quality Technology 44, 85-101.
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
