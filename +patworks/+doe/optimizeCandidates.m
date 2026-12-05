function result=optimizeCandidates(model,candidates,options)
    %optimizeCandidates - Rank feasible candidates by predicted response utility
    %   RESULT = optimizeCandidates(MODEL,CANDIDATES,Bounds=B) evaluates a
    %   fitted native ResponseSurfaceModel on a bounded physical candidate
    %   table. The best row maximizes a declared desirability objective.
    %
    %   RESULT = optimizeCandidates(...,Goals=G,Targets=T,Weights=W,Importance=I)
    %   declares the multiresponse utility passed to DESIRABILITY. The model
    %   uses the calibration coefficients to predict utility for each candidate.
    %
    %   RESULT = optimizeCandidates(...,ConstraintFcn=F,TopK=K,MaxCandidates=N)
    %   filters candidates, returns K ranked rows and enforces a work cap
    %   before prediction. Equal scores use original candidate row order.
    %   This finite-candidate search gives no global continuous optimum or
    %   confidence guarantee; verify proposed settings with new experiments.
    %
    %   See also desirability, ResponseSurfaceModel, design
    arguments
        model (1,1) patworks.doe.ResponseSurfaceModel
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
