function [overall,info]=desirability(prediction,options)
    %desirability - Combine several responses into one 0-1 desirability score
    %   [SCORE, INFO] = patworks.doe.desirability(Y, Bounds=B, Goals=G) maps
    %   each response column of Y to [0, 1] (1 = fully desirable) and combines
    %   them by a weighted geometric mean. Use it to trade off responses, for
    %   example yield against impurity; optimizeCandidates calls it for you.
    %
    %   Inputs:
    %       Y - predicted responses, one row per setting, one column per
    %           response
    %
    %   Options:
    %       Bounds     - required: one [low high] row per response, in
    %                    response units
    %       Goals      - "maximize" (default), "minimize" or "target", scalar
    %                    or one per response
    %       Targets    - target value per response (used for "target" goals;
    %                    strictly inside the bounds)
    %       Weights    - exponent shaping each response's curve (default 1)
    %       Importance - relative weight in the geometric mean (default 1)
    %
    %   Result:
    %       SCORE - overall desirability per row (0 if any response is 0)
    %       INFO  - Individual (per-response desirabilities), Goals, Bounds,
    %               Targets, Weights, Importance
    %
    %   Notes:
    %       A score is a declared utility, not a probability. Values within
    %       32*eps of 0 or 1 are snapped to the endpoint.
    %
    %   References:
    %       Derringer, G. and Suich, R. (1980). Simultaneous optimization of
    %         several response variables. J. Qual. Technol. 12, 214-219.
    %       Derringer, G. (1994). A balancing act: optimizing a product's
    %         properties. Quality Progress 27(6), 51-58 (importance-weighted
    %         geometric mean).
    %
    %   Example:
    %       y = [70 4; 90 8; 50 2];   % yield (%) and impurity (%)
    %       score = patworks.doe.desirability(y, Goals=["maximize","minimize"], Bounds=[40 100; 0 10])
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
