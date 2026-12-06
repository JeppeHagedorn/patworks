function distances=embeddingSquaredDistances(A,B)
    %embeddingSquaredDistances - Evaluate blocked distances with repair
    %   D = embeddingSquaredDistances(A,B) uses a BLAS Gram product for
    %   the ordinary case. Pairs within a conservative roundoff bound are
    %   recomputed from direct coordinate differences in bounded batches.
    %   This retains small local distances between widely separated groups.
    %
    %   Nonrepresentable squared distances reject with EmbeddingScale.
    %   The caller bounds the A-by-B block, including temporary buffers.
    %
    %   See also embeddingNeighbors, tsneAffinities
    sums=sum(A.^2,2)+sum(B.^2,2).';
    distances=sums-2*(A*B.');
    uncertain=distances<=16*size(A,2)*eps(sums) | ~isfinite(distances);
    [rows,columns]=find(uncertain);
    batch=max(1,floor(65536/max(1,size(A,2))));
    for first=1:batch:numel(rows)
        selected=first:min(numel(rows),first+batch-1);
        delta=A(rows(selected),:)-B(columns(selected),:);
        entries=sub2ind(size(distances),rows(selected),columns(selected));
        distances(entries)=sum(delta.^2,2);
    end
    if any(~isfinite(distances),'all')
        error('patworks:decomposition:EmbeddingScale', ...
            'Squared Euclidean distances exceed numeric range; rescale predictors.');
    end
    distances=max(distances,0);
end
