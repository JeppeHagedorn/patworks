function result=unmixSuccessiveProjection(cube,count,opts)
%unmixSuccessiveProjection - Extract endmember pixels and estimate fractions.
%   R = unmixSuccessiveProjection(CUBE,K) selects linearly independent
%   spectra by maximum orthogonal residual, then solves least squares on
%   the abundance simplex. Mask excludes pixels. Fractions assume linear
%   mixing and representative pure pixels. Residual norms retain data units.
    arguments
        cube {mustBeNumeric,mustBeReal,mustBeNonempty}
        count (1,1) double {mustBeInteger,mustBePositive}
        opts.Mask logical=[]
        opts.MaxIterations (1,1) double {mustBeInteger,mustBePositive}=500
        opts.Tolerance (1,1) double {mustBePositive,mustBeFinite}=1e-8
        opts.TileSize (1,1) double {mustBeInteger,mustBePositive}=8192
    end
    if ndims(cube)~=3, error('patworks:image:Cube','Supply a height-by-width-by-bands cube.'); end
    [h,w,p]=size(cube); X=reshape(cube,[],p); mask=opts.Mask;
    if isempty(mask), mask=true(h,w); end
    if ~isequal(size(mask),[h,w]), error('patworks:image:Mask','Mask must match spatial dimensions.'); end
    valid=find(mask); n=numel(valid);
    if count>min(n,p), error('patworks:image:Rank','Too few pixels or bands for the requested endmembers.'); end
    orth=zeros(p,count); chosen=zeros(count,1); peak=0;
    % Keep the strip working set bounded even during endmember discovery.
    for j=1:count
        best=-Inf;
        for first=1:opts.TileSize:n
            ind=valid(first:min(n,first+opts.TileSize-1)); z=patworks.internal.matrix(X(ind,:));
            if j>1, q=orth(:,1:j-1); z=z-(z*q)*q'; end
            [value,local]=max(vecnorm(z,2,2));
            if value>best, best=value; row=ind(local); direction=z(local,:)'; end
        end
        if j==1, peak=best; end
        if best<=eps(peak)*max(n,p), error('patworks:image:Rank','Insufficient independent endmember spectra.'); end
        orth(:,j)=direction/best; chosen(j)=row;
    end
    % All feasible fractions sum to one. Remove the common endmember
    % spectrum to avoid wasting iterations on a large irrelevant offset.
    E=double(X(chosen,:)); origin=mean(E,1); centered=E-origin;
    gram=centered*centered'; L=norm(gram,2);
    abundance=nan(h*w,count); residual=nan(h*w,1); converged=true; steps=0;
    for first=1:opts.TileSize:n
        ind=valid(first:min(n,first+opts.TileSize-1)); z=double(X(ind,:));
        if count==1
            a=ones(numel(ind),1); k=1; change=0;
        elseif count==2
            direction=E(1,:)-E(2,:);
            fraction=max(0,min(1,(z-E(2,:))*direction'/sum(direction.^2)));
            a=[fraction,1-fraction]; k=1; change=0;
        else
            xy=(z-origin)*centered'; a=ones(numel(ind),count)/count;
            extrapolated=a; momentum=1;
            for k=1:opts.MaxIterations
                next=simplex(extrapolated-(extrapolated*gram-xy)/L);
                change=max(abs(next-a),[],'all');
                t=(1+sqrt(1+4*momentum^2))/2;
                extrapolated=next+((momentum-1)/t)*(next-a); a=next; momentum=t;
                if change<opts.Tolerance, break; end
            end
        end
        steps=max(steps,k); converged=converged && change<opts.Tolerance;
        abundance(ind,:)=a; residual(ind)=vecnorm(z-a*E,2,2);
    end
    result=struct('Endmembers',E,'PixelIndices',chosen,'Abundances',reshape(abundance,h,w,count), ...
        'Residual',reshape(residual,h,w),'Converged',converged,'Iterations',steps);
end
function projected=simplex(x)
    sorted=sort(x,2,'descend'); threshold=(cumsum(sorted,2)-1)./(1:size(x,2));
    last=sum(sorted>threshold,2); row=(1:size(x,1))';
    projected=max(x-threshold(sub2ind(size(x),row,last)),0);
end
