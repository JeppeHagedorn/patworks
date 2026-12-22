function distances = centroidDistances(scores, centroids)
    %centroidDistances - Euclidean distance of every score row to every centroid
    %   D = centroidDistances(T,C) returns the n-by-K distances between the
    %   rows of T (n-by-A) and of C (K-by-A) in the unwhitened score space
    %   (see "Decision rule" in patworks.classification.PLSDA). The rows are
    %   subtracted before squaring: |t|^2 + |c|^2 - 2*t*c' cancels when two
    %   centroids are close together but far from the origin.
    delta = scores - permute(centroids, [3, 2, 1]);      % n-by-A-by-K
    distances = reshape(sqrt(sum(delta.^2, 2)), size(scores, 1), size(centroids, 1));
end
