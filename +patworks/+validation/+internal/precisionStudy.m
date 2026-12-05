function [components,precision,notes] = precisionStudy(data,factors,condition,options)
    % Within-level pair contrasts remove fixed material means. Their
    % expected squared differences identify sums of random-effect variances.
    eligible = isfinite(data.Result) & ~ismissing(data.Level);
    for factor = factors
        eligible = eligible & ~ismissing(data.(factor));
    end
    omitted = nnz(~eligible);
    data = data(eligible,:);
    sources = ["Scan",factors];
    p = numel(sources);
    notes = strings(0,1);
    if omitted>0
        notes(end+1,1) = condition+": "+omitted+" validation rows omitted from precision (missing result, material level or factor ID).";
    end
    id = zeros(height(data),p-1);
    for j = 1:p-1
        id(:,j) = findgroups(data.(factors(j)));
    end
    level = findgroups(data.Level);
    design = contrastDesign(id,level);
    estimate = fitVariances(design,data.Result);
    nGroups = [height(data),arrayfun(@(j)numel(unique(id(:,j))),1:p-1)];
    varying = nGroups>1;
    perScan = zeros(1,p); perScan(1) = 1/options.ScansPerResult;
    sameDay = perScan + double(sources=="Preparation");
    withinLab = sameDay + ismember(sources,["Day","Analyst","Instrument"]).*varying;
    acrossLabs = withinLab + double(sources=="Lab");
    targets = [eye(p);perScan;sameDay;withinLab;acrossLabs];
    % An estimable contrast lies in the row space of the design, even
    % when individual columns (for example day and analyst) are aliased.
    projector = pinv(design.A)*design.A;
    estimable = vecnorm(targets-targets*projector,2,2)<1e-8;
    hasPrep = ismember("Preparation",factors);
    hasPrepVariation = any(sources=="Preparation" & varying);
    hasWithin = any(ismember(sources,["Day","Analyst","Instrument"]) & varying);
    hasLabs = any(sources=="Lab" & varying);
    supported = [hasPrep;hasPrepVariation;hasPrepVariation && hasWithin;hasPrepVariation && hasLabs];
    estimable(p+1:end) = estimable(p+1:end) & supported;
    values = targets*estimate;
    values(~estimable) = NaN;
    aliased = sources(~estimable(1:p)' & varying);
    if ~isempty(aliased)
        notes(end+1,1) = condition + ": " + strjoin(aliased,", ") + ...
            " cannot be separated. Repeat preparations/scans or cross the affected factors on common material.";
    end
    bounds = nan(size(targets,1),2);
    if options.NumSimulations>0 && any(isfinite(values) & values>0)
        % Parametric bootstrap conditional on the observed study layout.
        stream = RandStream('mt19937ar','Seed',options.Seed);
        simulations = zeros(size(targets,1),options.NumSimulations);
        for b = 1:options.NumSimulations
            y = sqrt(estimate(1))*randn(stream,height(data),1);
            for j = 1:p-1
                effects = sqrt(estimate(j+1))*randn(stream,nGroups(j+1),1);
                y = y + effects(id(:,j));
            end
            simulations(:,b) = targets*fitVariances(design,y);
        end
        tail = (1-options.Confidence)/2;
        bounds = quantile(simulations,[tail,1-tail],2);
        bounds(~estimable | values<=0,:) = NaN;
    end
    components = table(repmat(condition,p,1),sources',nGroups',values(1:p), ...
        sqrt(values(1:p)),sqrt(bounds(1:p,1)),sqrt(bounds(1:p,2)), ...
        VariableNames=["Condition","Source","Groups","Variance","SD","Lower","Upper"]);
    scope = ["scan";"repeatability";"intermediate";"reproducibility"];
    reason = repmat("Estimated from independent random effects at a common material level.",4,1);
    reason(~estimable(p+1:end)) = "Required contrasts are confounded or lack independent replicates.";
    if ~hasPrep, reason(1:4) = "Supply Preparation IDs to separate rescans from fresh preparations."; end
    if ~hasWithin, reason(3) = "Vary day, analyst or instrument within a laboratory."; end
    if ~hasLabs, reason(4) = "Measure common materials in multiple independently identified laboratories."; end
    precision = table(repmat(condition,4,1),scope,repmat(options.ScansPerResult,4,1), ...
        sqrt(values(p+1:end)),sqrt(bounds(p+1:end,1)),sqrt(bounds(p+1:end,2)),reason, ...
        VariableNames=["Condition","Scope","ScansPerResult","SD","Lower","Upper","Reason"]);
end

function design = contrastDesign(id,level)
    % Grouping by subsets counts all pairs in O(2^f * n) storage/time
    % apart from grouping sorts. No scan-by-scan distance matrix is built.
    [n,f] = size(id);
    masks = (0:2^f-1)';
    same = false(numel(masks),f);
    for j = 1:f, same(:,j) = bitget(masks,j)>0; end
    groups = cell(numel(masks),1);
    sizes = cell(numel(masks),1);
    pairs = zeros(numel(masks),1);
    for k = 1:numel(masks)
        if n==0, continue; end
        [~,~,g] = unique([level,id(:,same(k,:))],'rows');
        counts = accumarray(g,1);
        pairs(k) = sum(counts.*(counts-1)/2);
        groups{k} = g;
        sizes{k} = counts;
    end
    % Subset inversion turns "at least these IDs agree" into exact
    % equality patterns. The same transform applies to squared differences.
    inversion = eye(numel(masks));
    for j = 1:f
        rows = find(~same(:,j));
        inversion(rows,:) = inversion(rows,:)-inversion(rows+2^(j-1),:);
    end
    exact = inversion*pairs;
    used = exact>0;
    A = [ones(nnz(used),1),double(~same(used,:))];
    weight = sqrt(exact(used));
    design = struct('A',A,'WeightedA',A.*weight,'Groups',{groups}, ...
        'Sizes',{sizes},'Transform',inversion(used,:)./(2*weight));
end

function v = fitVariances(design,y)
    p = size(design.A,2);
    if isempty(design.A), v = zeros(p,1); return; end
    distance = zeros(numel(design.Groups),1);
    for k = 1:numel(distance)
        g = design.Groups{k};
        n = design.Sizes{k};
        center = accumarray(g,y)./n;
        distance(k) = sum(n(g).*(y-center(g)).^2);
    end
    target = design.Transform*distance;
    v = lsqnonneg(design.WeightedA,target,optimset('Display','off'));
end
