function values=quantiles(X,probabilities)
    %QUANTILES - Interpolate the empirical sorted sample without Statistics
    X=sort(X(:));
    if numel(X)==1
        values=repmat(X,size(probabilities));
    else
        values=interp1((1:numel(X)).',X,1+(numel(X)-1)*probabilities,'linear');
    end
end
