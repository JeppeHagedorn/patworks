function [overall,info]=desirability(prediction,options)
    %DESIRABILITY - Score explicitly bounded multiresponse objectives
    %   SCORE = DESIRABILITY(Y,Bounds=B) maps each predicted response to
    %   [0,1] with one lower/upper bound row per response, then combines
    %   responses by their geometric mean. The default goal is maximize.
    %
    %   SCORE = DESIRABILITY(...,Goals=G,Targets=T,Weights=W,Importance=I)
    %   uses maximize, minimize or target goals. Target goals use triangular
    %   desirability with a target strictly inside the bounds. Positive W
    %   controls each response's shape; positive I weights the geometric
    %   aggregation. Unit-specific bounds and tradeoffs must be justified.
    %   Normalized values within 32*eps of an endpoint are snapped there
    %   before shaping to avoid amplifying response-roundoff near zero.
    %
    %   [SCORE,INFO] = DESIRABILITY(...) also returns individual response
    %   desirabilities and the complete objective declaration. A score is
    %   a declared utility, not a probability or measured response.
    %
    %   See also optimizeCandidates, fitResponseSurface
    arguments
        prediction {mustBeNumeric,mustBeReal,mustBeFinite,mustBeNonempty}
        options.Goals = "maximize"
        options.Bounds = []
        options.Targets = []
        options.Weights = []
        options.Importance = []
    end
    if ~ismatrix(prediction)
        error('patworks:doe:DesirabilitySettings','Predictions must have sample rows and response columns.');
    end
    q=size(prediction,2); goals=options.Goals; bounds=options.Bounds;
    if ~(ischar(goals) || isstring(goals) || iscellstr(goals))
        error('patworks:doe:DesirabilitySettings','Goals must be text labels.');
    end
    goals=reshape(string(goals),1,[]);
    if isscalar(goals), goals=repmat(goals,1,q); end
    if numel(goals)~=q || any(ismissing(goals)) || ...
            any(~ismember(goals,["maximize","minimize","target"])) || ...
            ~isnumeric(bounds) || ~isreal(bounds) || ~isequal(size(bounds),[q,2]) || ...
            any(~isfinite(bounds),'all') || any(bounds(:,1)>=bounds(:,2))
        error('patworks:doe:DesirabilitySettings','Declare supported goals and finite increasing bounds per response.');
    end
    weights=positiveValues(options.Weights,q);
    importance=positiveValues(options.Importance,q);
    targets=options.Targets;
    if isempty(targets), targets=NaN(1,q); end
    if ~isnumeric(targets) || ~isreal(targets) || ~isvector(targets) || numel(targets)~=q
        error('patworks:doe:DesirabilitySettings','Targets require one numeric value per response.');
    end
    targets=reshape(double(targets),1,[]);
    targetGoals=goals=="target";
    selectedTargets=reshape(targets(targetGoals),[],1);
    selectedBounds=bounds(targetGoals,:);
    if any(~isfinite(selectedTargets) | selectedTargets<=selectedBounds(:,1) | ...
            selectedTargets>=selectedBounds(:,2))
        error('patworks:doe:DesirabilitySettings','Every target must lie strictly inside its response bounds.');
    end
    individual=zeros(size(prediction));
    for response=1:q
        value=double(prediction(:,response)); low=bounds(response,1); high=bounds(response,2);
        switch goals(response)
            case "maximize"
                fraction=(value-low)/(high-low);
            case "minimize"
                fraction=(high-value)/(high-low);
            case "target"
                target=targets(response);
                fraction=min((value-low)/(target-low),(high-value)/(high-target));
        end
        fraction=max(0,min(1,fraction));
        fraction(fraction<=32*eps)=0;
        fraction(1-fraction<=32*eps)=1;
        individual(:,response)=fraction.^weights(response);
    end
    scaled=importance/max(importance);
    normalized=max(scaled/sum(scaled),realmin);
    normalized=normalized/sum(normalized);
    overall=exp(log(individual)*normalized.');
    info=struct('Individual',individual,'Goals',goals,'Bounds',double(bounds), ...
        'Targets',targets,'Weights',weights,'Importance',importance, ...
        'Meaning',"Declared bounded utility of predictions; not a probability or validation metric");
end

function values=positiveValues(values,count)
    if isempty(values), values=ones(1,count); end
    if ~isnumeric(values) || ~isreal(values) || ~isvector(values) || ...
            any(~isfinite(values) | values<=0)
        error('patworks:doe:DesirabilitySettings','Weights and importance must be finite positive numeric values.');
    end
    values=reshape(double(values),1,[]);
    if isscalar(values), values=repmat(values,1,count); end
    if numel(values)~=count
        error('patworks:doe:DesirabilitySettings','Supply a scalar or one positive value per response.');
    end
end
