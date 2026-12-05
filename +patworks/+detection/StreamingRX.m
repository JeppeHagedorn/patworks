classdef StreamingRX
    %StreamingRX - Score line-scan images with exponentially moving RX.
    %   [MAP,STATE] = STATE.score(CUBE) accepts height-by-width-by-bands
    %   strips or one pixels-by-bands line. Retain STATE for the next strip.
    %   Scores are Mahalanobis distances to the preceding background.
    %   Warm-up lines return NaN. A fresh object starts a new acquisition.
    properties (SetAccess=private)
        NumProjections
        Momentum
        WarmupLines
        Ridge
        Seed
        UpdateLimit
        Projection = []
        Mean = []
        Covariance = []
        LinesSeen = 0
    end
    methods
        function obj=StreamingRX(opts)
            arguments
                opts.NumProjections (1,1) double {mustBePositive,mustBeInteger}=8
                opts.Momentum (1,1) double {mustBePositive,mustBeLessThanOrEqual(opts.Momentum,1)}=.1
                opts.WarmupLines (1,1) double {mustBePositive,mustBeInteger}=10
                opts.Ridge (1,1) double {mustBePositive,mustBeFinite}=1e-6
                opts.Seed (1,1) double {mustBeNonnegative,mustBeInteger}=380
                opts.UpdateLimit (1,1) double {mustBePositive}=Inf
            end
            obj.NumProjections=opts.NumProjections; obj.Momentum=opts.Momentum;
            obj.WarmupLines=opts.WarmupLines; obj.Ridge=opts.Ridge; obj.Seed=opts.Seed;
            obj.UpdateLimit=opts.UpdateLimit;
        end
        function [map,obj]=score(obj,cube)
            validateattributes(cube,{'numeric'},{'real','finite','nonempty','nonsparse'});
            if ismatrix(cube), cube=reshape(cube,1,size(cube,1),size(cube,2)); end
            if ndims(cube)>3 || size(cube,2)<2, error('patworks:image:Line','Supply at least two pixels per line.'); end
            [height,width,p]=size(cube); d=min(p,obj.NumProjections);
            if isempty(obj.Projection)
                if d==p
                    obj.Projection=speye(p);
                else
                    stream=RandStream('mt19937ar','Seed',obj.Seed); density=1/sqrt(p);
                    r=rand(stream,p,d);
                    projection=double(r<density/2)-double(r>=1-density/2);
                    for j=find(~any(projection,1)), projection(randi(stream,p),j)=1; end
                    obj.Projection=sparse(projection/sqrt(d*density));
                end
            elseif size(obj.Projection,1)~=p
                error('patworks:image:Bands','Band count changed within the stream.');
            end
            map=nan(height,width);
            for line=1:height
                z=double(reshape(cube(line,:,:),width,p))*obj.Projection;
                if obj.LinesSeen>=obj.WarmupLines
                    factor=chol(obj.Covariance+obj.Ridge*eye(d));
                    map(line,:)=vecnorm((z-obj.Mean)/factor,2,2)';
                    % Optionally keep persistent foreground out of the
                    % background. A fully rejected line retains the model.
                    z=z(map(line,:)<=obj.UpdateLimit,:);
                    if size(z,1)<2, obj.LinesSeen=obj.LinesSeen+1; continue; end
                end
                center=mean(z,1); centered=z-center; covLine=centered'*centered/(size(z,1)-1);
                if obj.LinesSeen==0
                    obj.Mean=center; obj.Covariance=covLine;
                else
                    obj.Mean=obj.Mean+obj.Momentum*(center-obj.Mean);
                    obj.Covariance=obj.Covariance+obj.Momentum*(covLine-obj.Covariance);
                end
                obj.LinesSeen=obj.LinesSeen+1;
            end
        end
    end
end
