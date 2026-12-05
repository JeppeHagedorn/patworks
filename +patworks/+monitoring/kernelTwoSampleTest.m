function result = kernelTwoSampleTest(reference,incoming,options)
    %kernelTwoSampleTest - Compare two spectral distributions with MMD
    %   R = patworks.monitoring.kernelTwoSampleTest(X,Y) computes the
    %   off-diagonal estimate of squared maximum mean discrepancy (MMD)
    %   with a Gaussian kernel. Rows are independent experimental units.
    %   Both matrices must use the same preprocessing and feature order.
    %   R.MMD2 may be negative. Larger values suggest greater drift.
    %
    %   ReferenceSpecimenIDs and NewSpecimenIDs aggregate replicate scans
    %   to one mean spectrum per specimen. Supply both sets of IDs and
    %   keep the two specimen populations disjoint. The estimator needs
    %   at least two independent units per population.
    %
    %   Bandwidth=S uses Gaussian bandwidth S in Euclidean input units.
    %   By default, the bandwidth is the pooled median pair distance. If
    %   that median is zero, the median positive distance is used. Identical
    %   pooled spectra give MMD2=0 for every permutation.
    %
    %   NumPermutations=B requests the upper-tail randomization p-value
    %   when units are exchangeable across populations under the null.
    %   The default zero returns a descriptive statistic and empty PValue.
    %   Seed controls a private stream. MaxKernelBytes bounds estimated
    %   pairwise working storage and the null statistics (default 256 MiB).
    %
    %   See also patworks.monitoring.BatchMonitor,
    %       patworks.metrics.spectralDistance
    arguments
        reference
        incoming
        options.ReferenceSpecimenIDs = []
        options.NewSpecimenIDs = []
        options.Bandwidth double {mustBeReal,mustBeFinite,mustBePositive} = []
        options.NumPermutations (1,1) double {mustBeFinite,mustBeNonnegative,mustBeInteger} = 0
        options.Seed (1,1) double {mustBeFinite,mustBeNonnegative,mustBeInteger,mustBeLessThanOrEqual(options.Seed,4294967295)} = 2300
        options.MaxKernelBytes (1,1) double {mustBeFinite,mustBeInteger,mustBePositive} = 256*1024^2
    end
    reference = patworks.internal.matrix(reference);
    incoming = patworks.internal.matrix(incoming);
    if size(reference,2)~=size(incoming,2)
        error('patworks:monitoring:KernelWidth','Both matrices must contain the same features.');
    end
    if ~isempty(options.Bandwidth) && ~isscalar(options.Bandwidth)
        error('patworks:monitoring:KernelBandwidth','Supply one positive kernel bandwidth.');
    end
    useIDs = ~isempty(options.ReferenceSpecimenIDs);
    if useIDs~=~isempty(options.NewSpecimenIDs)
        error('patworks:monitoring:KernelSpecimens','Supply specimen identifiers for both populations.');
    end
    referenceScans = size(reference,1);
    newScans = size(incoming,1);
    [reference,refIDs,refCounts] = unitMeans(reference,options.ReferenceSpecimenIDs);
    [incoming,newIDs,newCounts] = unitMeans(incoming,options.NewSpecimenIDs);
    unit = "row";
    if useIDs
        unit = "specimen";
        if ~isempty(intersect(refIDs,newIDs))
            error('patworks:monitoring:KernelSpecimens','A specimen occurs in both populations.');
        end
    end
    n = size(reference,1);
    m = size(incoming,1);
    if min(n,m)<2
        error('patworks:monitoring:KernelUnits','At least two units in each population are required.');
    end
    X = [reference;incoming];
    N = n+m;
    B = options.NumPermutations;
    constant = all(X==X(1,:),'all');
    bytes = 8*B;
    if ~constant, bytes=bytes+24*N^2; end
    if bytes>options.MaxKernelBytes
        error('patworks:monitoring:KernelMemory', ...
            'Estimated pairwise working storage is %.1f MiB. Use fewer independent units or increase MaxKernelBytes.',bytes/1024^2);
    end
    bandwidth = options.Bandwidth;
    method = "specified";
    if constant
        if isempty(bandwidth), bandwidth=0; method="constant spectra"; end
        statistic = 0;
        null = zeros(B,1);
    else
        [Dmat,distances] = pairDistances(X);
        if isempty(bandwidth)
            bandwidth = median(distances);
            method = "pooled median";
            if bandwidth==0
                bandwidth = median(distances(distances>0));
                method = "pooled positive median";
            end
        end
        K = exp(-0.5*(Dmat/bandwidth).^2);
        K(1:N+1:end) = 0;
        clear Dmat distances
        % A zero diagonal excludes self-pairs. The off-diagonal total and
        % row sums give both within-group sums from one principal submatrix.
        rowSums = sum(K,2);
        total = sum(rowSums);
        small = min(m,n);
        selected = 1:n;
        if m<n, selected=n+(1:m); end
        statistic = mmd(K,rowSums,total,selected);
        stream = RandStream('mt19937ar','Seed',options.Seed);
        null = zeros(B,1);
        for b=1:B
            indices = sort(randperm(stream,N,small));
            null(b) = mmd(K,rowSums,total,indices);
        end
    end
    p = [];
    extreme = [];
    if B>0
        % Count numerical ties conservatively at the error scale of the
        % bounded Gaussian-kernel sums. Each entry is in [0,1].
        extreme = nnz(null>=statistic-8*N*eps);
        p = (1+extreme)/(B+1);
    end
    result = struct('MMD2',statistic,'PValue',p,'ExtremeCount',extreme, ...
        'Kernel',"Gaussian",'Bandwidth',bandwidth,'BandwidthMethod',method, ...
        'BandwidthUnits',"Euclidean distance in input feature units", ...
        'Unit',unit,'ReferenceUnits',n,'NewUnits',m,'ReferenceScans',referenceScans, ...
        'NewScans',newScans,'ReferenceSpecimenIDs',refIDs,'NewSpecimenIDs',newIDs, ...
        'ReferenceScanCounts',refCounts,'NewScanCounts',newCounts, ...
        'NullStatistics',null,'NumPermutations',B,'Seed',options.Seed, ...
        'EstimatedPairwiseBytes',bytes);
end

function [X,ids,counts] = unitMeans(X,labels)
    if isempty(labels)
        ids = strings(0,1);
        counts = ones(size(X,1),1);
        return
    end
    labels = patworks.internal.rowIdentifierStrings(labels,size(X,1),"specimen IDs", ...
        'patworks:monitoring:KernelSpecimens');
    [ids,~,group] = unique(labels,'stable');
    counts = accumarray(group,1);
    members = accumarray(group,(1:numel(group))',[],@(r){r});
    means = zeros(numel(ids),size(X,2));
    for i=1:numel(ids)
        means(i,:) = mean(X(members{i},:),1);
    end
    X = means;
end

function [Dmat,distances] = pairDistances(X)
    % Compute symmetric pairwise Euclidean distances via centered BLAS Gram
    % matrix with scale protection and exact refinement for near-ties.
    N = size(X,1);
    Xc = X - mean(X,1);
    maxAbs = max(abs(Xc),[],'all');
    if maxAbs == 0
        Dmat = zeros(N);
        distances = zeros(N*(N-1)/2,1);
        return
    end
    Xs = Xc / maxAbs;
    sqNorms = sum(Xs.^2,2);
    if any(~isfinite(sqNorms))
        error('patworks:monitoring:KernelScale','Pairwise distances exceed numeric range. Rescale the spectra.');
    end
    D2 = max(0, sqNorms + sqNorms.' - 2*(Xs*Xs.'));
    D2(1:N+1:end) = 0;
    % Refine pairs vulnerable to floating-point cancellation so near-zero or
    % identical spectra retain exact Euclidean distances.
    normBound = sqNorms + sqNorms.';
    cancelMask = triu(D2 <= 1e-11*normBound, 1);
    Dmat = maxAbs * sqrt(D2);
    if any(cancelMask,'all')
        [rIdx,cIdx] = find(cancelMask);
        exactVals = vecnorm(Xs(rIdx,:) - Xs(cIdx,:), 2, 2) * maxAbs;
        lin1 = sub2ind([N N], rIdx, cIdx);
        lin2 = sub2ind([N N], cIdx, rIdx);
        Dmat(lin1) = exactVals;
        Dmat(lin2) = exactVals;
    end
    lowerMask = tril(true(N),-1);
    distances = Dmat(lowerMask);
    if any(~isfinite(distances))
        error('patworks:monitoring:KernelScale','Pairwise distances exceed numeric range. Rescale the spectra.');
    end
end

function statistic = mmd(K,rowSums,total,selected)
    n = numel(selected);
    m = size(K,1)-n;
    within = sum(K(selected,selected),'all');
    across = sum(rowSums(selected))-within;
    other = total-within-2*across;
    statistic = within/(n*(n-1)) + other/(m*(m-1)) - 2*across/(n*m);
end
