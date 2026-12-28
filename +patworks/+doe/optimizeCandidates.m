function result=optimizeCandidates(model,candidates,options)
    %optimizeCandidates - Rank candidate settings by predicted desirability
    %   RESULT = patworks.doe.optimizeCandidates(MODEL, CANDIDATES, Bounds=B)
    %   predicts every candidate setting with a fitted ResponseSurfaceModel or
    %   GaussianProcessModel, scores the predictions with desirability and
    %   returns the best rows.
    %   Use it to propose the next settings to try; confirm them with new
    %   experiments.
    %
    %   Inputs:
    %       MODEL      - patworks.doe.ResponseSurfaceModel or
    %                    patworks.doe.GaussianProcessModel
    %       CANDIDATES - table of physical settings inside the factor bounds
    %
    %   Options:
    %       Bounds, Goals, Targets, Weights, Importance - the desirability
    %                       objective (see desirability); Bounds is required
    %       TopK          - number of best rows returned (default 1)
    %       ConstraintFcn - @(runs) logical column of feasible candidates
    %       MaxCandidates - error if CANDIDATES has more rows (default 50000)
    %
    %   Result:
    %       SelectedIndices, PhysicalRuns, Prediction, Desirability,
    %       IndividualDesirability - the TopK best candidates, best first
    %       RankedCandidateIndices, AllScores, FeasibleCandidateIndices
    %       Objective, EvaluatedCount, CandidateCount
    %
    %   Notes:
    %       Only the supplied candidates are searched (no continuous optimum);
    %       ties keep the original row order.
    %
    %   Example:
    %       factors = patworks.doe.FactorSchema(["Temperature","pH"], Bounds=[20 80; 4 8]);
    %       plan = patworks.doe.design(factors, Replicates=2);
    %       runs = plan.PhysicalRuns;
    %       y = 2 + 0.05*runs.Temperature - 0.3*runs.pH + 0.1*sin((1:height(runs)).');
    %       model = patworks.doe.fitResponseSurface(factors, runs, y);
    %       [T, P] = meshgrid(20:10:80, 4:0.5:8);
    %       grid = table(T(:), P(:), VariableNames={'Temperature','pH'});
    %       best = patworks.doe.optimizeCandidates(model, grid, Bounds=[0 5], TopK=3);
    %       best.PhysicalRuns
    %
    %   See also desirability, fitResponseSurface, designSpaceMC
    arguments
        model (1,1) {mustBeA(model,["patworks.doe.ResponseSurfaceModel", ...
            "patworks.doe.GaussianProcessModel"])}
        candidates {mustBeA(candidates,'table')}
        options.Goals = "maximize"
        options.Bounds = []
        options.Targets = []
        options.Weights = []
        options.Importance = []
        options.ConstraintFcn = []
        options.TopK (1,1) {mustBeNumeric,mustBeReal,mustBeFinite,mustBeInteger,mustBePositive} = 1
        options.MaxCandidates (1,1) {mustBeNumeric,mustBeReal,mustBeFinite,mustBeInteger,mustBePositive} = 50000
    end
    if height(candidates)>options.MaxCandidates
        error('patworks:doe:CandidateBudget','Candidate optimization exceeds MaxCandidates before prediction.');
    end
    model.Schema.encode(candidates);
    mask=true(height(candidates),1);
    if ~isempty(options.ConstraintFcn)
        if ~isa(options.ConstraintFcn,'function_handle')
            error('patworks:doe:Constraint','ConstraintFcn must be a function handle.');
        end
        mask=options.ConstraintFcn(candidates);
        if ~islogical(mask) || ~isequal(size(mask),[height(candidates),1])
            error('patworks:doe:Constraint','ConstraintFcn must return one logical column per candidate.');
        end
    end
    original=find(mask); feasible=candidates(mask,:);
    if isempty(feasible)
        error('patworks:doe:NoFeasibleRuns','No feasible candidates remain for optimization.');
    end
    if options.TopK>height(feasible)
        error('patworks:doe:CandidateCount','TopK exceeds the number of feasible candidate settings.');
    end
    prediction=model.predict(feasible);
    [score,objective]=patworks.doe.desirability(prediction, ...
        Goals=options.Goals,Bounds=options.Bounds,Targets=options.Targets, ...
        Weights=options.Weights,Importance=options.Importance);
    [~,ranking]=sortrows([-score,original],[1 2]);
    chosen=ranking(1:double(options.TopK));
    result=struct('SelectedIndices',original(chosen), ...
        'PhysicalRuns',feasible(chosen,:),'Prediction',prediction(chosen,:), ...
        'Desirability',score(chosen),'IndividualDesirability',objective.Individual(chosen,:), ...
        'RankedCandidateIndices',original(ranking),'AllScores',score, ...
        'FeasibleCandidateIndices',original,'Objective',objective, ...
        'EvaluatedCount',height(feasible),'CandidateCount',height(candidates), ...
        'GlobalOptimumCertified',false, ...
        'Scope',"Model predictions over the supplied feasible candidate set");
end
