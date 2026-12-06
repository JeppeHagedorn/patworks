classdef StreamingRX
    %StreamingRX - Flag unusual pixels in a line-scan image as the lines arrive (RX)
    %   RX = patworks.detection.StreamingRX() creates a detector;
    %   [MAP, RX] = score(RX, LINES) returns, for every pixel, the Mahalanobis
    %   distance of its spectrum to the background seen in the preceding lines
    %   (Reed-Xiaoli, RX), and the updated detector to pass with the next
    %   lines. The background mean and covariance follow the stream as an
    %   exponentially weighted average. Use it to flag anything unusual when no
    %   target spectrum is known; use iterativeTargetDetection for known targets.
    %
    %   Inputs of score:
    %       LINES - height-by-width-by-bands strip (lines are rows), or one
    %               pixels-by-bands line; at least two pixels per line
    %
    %   Options:
    %       NumProjections - spectra are reduced to this many sparse random
    %                        projections before the distance (8; all bands if
    %                        there are fewer)
    %       WarmupLines    - lines used only to learn the background; their
    %                        scores are NaN (10)
    %       Momentum       - weight of each new line in the running mean and
    %                        covariance, in (0,1] (0.1)
    %       UpdateLimit    - pixels above this distance are left out of the
    %                        background update (Inf = use all)
    %       Regularization - added to the covariance diagonal (1e-6, absolute)
    %       Seed           - seed of the random projection (380)
    %
    %   Properties: Mean, Covariance (projected background), Projection,
    %   LinesSeen, and the options above.
    %
    %   Notes:
    %       MAP holds distances, not squared distances. The projection is fixed
    %       at the first call; a different band count later is an error. Create
    %       a new detector for a new acquisition.
    %       Ridge (option and property) is a deprecated alias of Regularization.
    %
    %   Example:
    %       rng(2); lines = randn(30, 40, 20);
    %       lines(20, 10, :) = lines(20, 10, :) + 5;
    %       rx = patworks.detection.StreamingRX(WarmupLines=5, UpdateLimit=6);
    %       [map, rx] = score(rx, lines(1:15, :, :));
    %       [map2, rx] = score(rx, lines(16:end, :, :));
    %       [~, where] = max(map2(:));
    %       [row, column] = ind2sub(size(map2), where);
    %       fprintf("Largest distance at line %d, pixel %d\n", 15 + row, column);
    %
    %   See also patworks.detection.iterativeTargetDetection,
    %   patworks.detection.spectralSimilarity
    properties (SetAccess=private)
        NumProjections
        Momentum
        WarmupLines
        Regularization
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
                opts.Regularization (1,1) double {mustBePositive,mustBeFinite} = 1e-6
                opts.Ridge (1,1) double {mustBePositive,mustBeFinite}   % deprecated alias of Regularization
                opts.Seed (1,1) double {mustBeNonnegative,mustBeInteger}=380
                opts.UpdateLimit (1,1) double {mustBePositive}=Inf
            end
            opts = patworks.internal.deprecatedOption(opts, "Ridge", "Regularization", "patworks.detection.StreamingRX", 1e-6);
            obj.NumProjections=opts.NumProjections; obj.Momentum=opts.Momentum;
            obj.WarmupLines=opts.WarmupLines; obj.Regularization=opts.Regularization; obj.Seed=opts.Seed;
            obj.UpdateLimit=opts.UpdateLimit;
        end
        function [map,obj]=score(obj,cube)
            %score - Distances of the pixels in CUBE; returns the updated detector
            validateattributes(cube,{'numeric'},{'real','finite','nonempty','nonsparse'});
            if ismatrix(cube), cube=reshape(cube,1,size(cube,1),size(cube,2)); end
            if ndims(cube)>3 || size(cube,2)<2, error('patworks:detection:Line','Supply at least two pixels per line.'); end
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
                error('patworks:detection:Bands','Band count changed within the stream.');
            end
            map=nan(height,width);
            for line=1:height
                z=double(reshape(cube(line,:,:),width,p))*obj.Projection;
                if obj.LinesSeen>=obj.WarmupLines
                    factor=chol(obj.Covariance+obj.Regularization*eye(d));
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

    properties (Dependent, Hidden, SetAccess = private)
        Ridge % deprecated: use Regularization
    end

    methods
        function value = get.Ridge(obj)
            value = obj.Regularization;
        end

        function obj = set.Ridge(obj, value)
            % Lets objects saved before the rename load their value.
            obj.Regularization = value;
        end
    end
end
