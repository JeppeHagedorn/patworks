function values = leverage(X, estimator)
    %LEVERAGE - Compute batch-local score-space leverage without an N-by-N hat
    scores = double(estimator.transform(X));
    gram = scores.'*scores;
    if isempty(gram) || rcond(gram) == 0
        error('patworks:outliers:SingularScores', ...
            'The current batch score Gram matrix is singular.');
    end
    values = sum((scores/gram).*scores,2);
end
