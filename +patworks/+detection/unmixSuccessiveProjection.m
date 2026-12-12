function result=unmixSuccessiveProjection(cube,count,opts)
    %unmixSuccessiveProjection - Find pure pixels in an image and each pixel's fractions
    %   R = patworks.detection.unmixSuccessiveProjection(CUBE, K) picks K
    %   endmember pixels by the successive projection algorithm (each new pick
    %   is the pixel farthest from the span of those already chosen), then
    %   estimates for every pixel the fractions of the K endmembers
    %   (nonnegative, summing to one). Use it when the image contains pure
    %   pixels of each material but you have no reference library; use
    %   iterativeTargetDetection when you do.
    %
    %   Inputs:
    %       CUBE - height-by-width-by-bands image
    %       K    - number of endmembers
    %
    %   Options:
    %       Mask          - height-by-width logical mask of pixels to use
    %                       ([] = all); other pixels get NaN
    %       MaxIterations - iterations of the fraction solver, K >= 3 (500)
    %       Tolerance     - convergence tolerance of the fractions (1e-8)
    %       TileSize      - pixels processed at a time, to bound memory (8192)
    %
    %   Result (struct):
    %       Endmembers   - K-by-bands spectra of the chosen pixels
    %       PixelIndices - linear indices of those pixels
    %       Abundances   - height-by-width-by-K fractions
    %       Residual     - height-by-width norm of the misfit (data units)
    %       Converged, Iterations - solver status
    %
    %   Notes:
    %       Assumes linear mixing and at least one pure pixel per material;
    %       noisy or saturated pixels are easily picked as endmembers.
    %
    %   References:
    %       Gillis, N. and Vavasis, S.A. (2014). Fast and robust recursive
    %         algorithms for separable nonnegative matrix factorization. IEEE
    %         Trans. Pattern Anal. Mach. Intell. 36, 698-714 (successive
    %         projection).
    %       Heinz, D.C. and Chang, C.-I. (2001). Fully constrained least squares
    %         linear spectral mixture analysis method for material quantification
    %         in hyperspectral imagery. IEEE Trans. Geosci. Remote Sens. 39,
    %         529-545.
    %       The fractions solve the same fully constrained least squares problem
    %       by accelerated projected gradient, not by Heinz and Chang's
    %       active-set method.
    %
    %   Example:
    %       rng(3); x = linspace(0, 1, 40);
    %       E = [exp(-((x - 0.2)/0.1).^2); exp(-((x - 0.5)/0.1).^2); exp(-((x - 0.8)/0.1).^2)];
    %       A = rand(400, 3); A = A./sum(A, 2); A(1:3, :) = eye(3);
    %       cube = reshape(A*E, 20, 20, 40);
    %       R = patworks.detection.unmixSuccessiveProjection(cube, 3);
    %       disp(sort(R.PixelIndices).'), disp(max(R.Residual, [], "all"))
    %
    %   See also patworks.detection.iterativeTargetDetection,
    %   patworks.decomposition.MCR
    arguments
        cube {mustBeNumeric,mustBeReal,mustBeNonempty}
        count (1,1) double {mustBeInteger,mustBePositive}
        opts.Mask logical=[]
        opts.MaxIterations (1,1) double {mustBeInteger,mustBePositive}=500
        opts.Tolerance (1,1) double {mustBePositive,mustBeFinite}=1e-8
        opts.TileSize (1,1) double {mustBeInteger,mustBePositive}=8192
    end
    if ndims(cube)~=3, error('patworks:detection:Cube','Supply a height-by-width-by-bands cube.'); end
    [h,w,p]=size(cube); X=reshape(cube,[],p); mask=opts.Mask;
    if isempty(mask), mask=true(h,w); end
    if ~isequal(size(mask),[h,w]), error('patworks:detection:Mask','Mask must match spatial dimensions.'); end
    valid=find(mask); n=numel(valid);
    if count>min(n,p), error('patworks:detection:Rank','Too few pixels or bands for the requested endmembers.'); end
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
        if best<=eps(peak)*max(n,p), error('patworks:detection:Rank','Insufficient independent endmember spectra.'); end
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
