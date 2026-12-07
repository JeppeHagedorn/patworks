function [value,details] = trustworthiness(X,map,options)
    %trustworthiness - How well a low-dimensional map keeps the true neighbours
    %   T = patworks.metrics.trustworthiness(X, MAP) scores a map (UMAP,
    %   t-SNE, PCA scores, ...) of the rows of X without labels. MAP is the
    %   n-by-d matrix of map coordinates or a fitted UMAP or TSNE. For every
    %   sample, the k nearest neighbours in the map are compared with its
    %   neighbours in X (Euclidean distance). A map neighbour that is far down
    %   the sample's list in X is a false neighbour and costs its rank beyond
    %   k. T is 1 when every map neighbour is a true neighbour and about 0.5
    %   for a random map. Use it to choose NumNeighbors or Perplexity and to
    %   compare preprocessing before an embedding.
    %
    %   [T, DETAILS] = trustworthiness(...) also returns DETAILS.Continuity,
    %   the mirror score: true neighbours in X that the map put far apart
    %   (torn neighbourhoods, e.g. a group split into islands). A map can be
    %   trustworthy and still tear groups, so read both.
    %
    %   X is the data the map was made from: a numeric matrix or SpectralData
    %   (rows = samples). With a fitted UMAP or TSNE, X is centred and (with
    %   Standardize=true) scaled exactly as the map was, so pass the same
    %   rows used to fit it. A map made after preprocessing (a Pipeline) is
    %   scored against the preprocessed spectra.
    %
    %   Options:
    %       NumNeighbors - neighbourhood size k, a scalar or vector of
    %                      integers with 1 <= k < n/2 (default 5); a vector
    %                      gives one score per k
    %
    %   Notes:
    %       Venna and Kaski's definition: with U(i) the map neighbours of i
    %       that are not among its k nearest in X and r(i,j) the rank of j
    %       among the neighbours of i in X,
    %       T = 1 - 2/(n k (2n - 3k - 1)) * sum_i sum_{j in U(i)} (r(i,j) - k).
    %       Continuity swaps the roles of X and the map. Higher is better.
    %       Computes all n-by-n distances (about 24 n^2 bytes), so it suits
    %       up to a few thousand samples.
    %
    %   References:
    %       Venna J, Kaski S (2001). Neighborhood preservation in nonlinear
    %       projection methods: an experimental study. ICANN 2001, Lecture
    %       Notes in Computer Science 2130, 485-491.
    %       Venna J, Kaski S (2006). Local multidimensional scaling. Neural
    %       Networks 19, 889-899.
    %
    %   Example:
    %       corn = patworks.datasets.load("corn");
    %       umap = fit(patworks.decomposition.UMAP(NumNeighbors=15, Seed=7, NJobs=1), corn);
    %       [t, details] = patworks.metrics.trustworthiness(corn, umap, NumNeighbors=[5 10 20]);
    %       disp([t; details.Continuity])
    %
    %   See also patworks.decomposition.UMAP, patworks.decomposition.TSNE,
    %       patworks.plot.embedding
    arguments
        X
        map
        options.NumNeighbors (1,:) double {mustBeNonempty,mustBeFinite,mustBeInteger,mustBePositive} = 5
    end
    if isa(X,'patworks.SpectralData')
        X = X.X;
    end
    X = patworks.internal.matrix(X);
    if isobject(map) && isprop(map,'Embedding')
        if isempty(map.Embedding)
            error('patworks:metrics:TrustworthinessUnfitted','Fit the map before scoring it.');
        end
        if size(X,2)~=numel(map.Mean)
            error('patworks:metrics:TrustworthinessWidth', ...
                'X has %d variables; the map was fitted on %d.',size(X,2),numel(map.Mean));
        end
        X = (X - map.Mean) ./ map.Scale;
        map = map.Embedding;
    end
    map = patworks.internal.matrix(map);
    n = size(X,1);
    if size(map,1)~=n
        error('patworks:metrics:TrustworthinessRows', ...
            'X has %d rows and the map %d; they must describe the same samples.',n,size(map,1));
    end
    k = options.NumNeighbors;
    if any(k >= n/2)
        error('patworks:metrics:TrustworthinessNeighbors', ...
            'NumNeighbors must be smaller than half the number of samples (%d).',n);
    end

    [orderX,rankX] = neighbourRanks(X);
    [orderMap,rankMap] = neighbourRanks(map);
    value = zeros(size(k));
    continuity = zeros(size(k));
    rows = (1:n).';
    for m = 1:numel(k)
        km = k(m);
        scale = 2/(n*km*(2*n - 3*km - 1));
        % Ranks in X of each sample's map neighbours: beyond km are false neighbours.
        falseRanks = rankX(sub2ind([n n],repmat(rows,1,km),orderMap(:,1:km)));
        value(m) = 1 - scale*sum(max(falseRanks - km,0),'all');
        % Ranks in the map of each sample's true neighbours: beyond km are torn apart.
        tornRanks = rankMap(sub2ind([n n],repmat(rows,1,km),orderX(:,1:km)));
        continuity(m) = 1 - scale*sum(max(tornRanks - km,0),'all');
    end
    details = struct('NumNeighbors',k,'Continuity',continuity,'NumSamples',n);
end

function [order,ranks] = neighbourRanks(Z)
    % ORDER(i,:) lists the other samples from nearest to farthest (self last);
    % RANKS(i,j) is the position of j in that list (1 = nearest).
    n = size(Z,1);
    squared = sum(Z.^2,2);
    D = max(squared + squared.' - 2*(Z*Z.'),0);
    D(1:n+1:end) = Inf;
    [~,order] = sort(D,2);
    ranks = zeros(n);
    ranks(sub2ind([n n],repmat((1:n).',1,n),order)) = repmat(1:n,n,1);
end
