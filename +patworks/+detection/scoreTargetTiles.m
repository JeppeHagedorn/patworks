function out=scoreTargetTiles(model,cube,opts)
    %scoreTargetTiles - Score a large spectral image strip by strip with a fitted detector
    %   R = patworks.detection.scoreTargetTiles(MODEL, CUBE) applies a fitted
    %   target detector (applyTargetDetection) to horizontal strips of CUBE
    %   and returns the results as height-by-width maps. With Sink=F it hands
    %   each strip to F instead and keeps nothing in memory. Use it when the
    %   image is too large to score at once; the model is the same for every
    %   strip, so the result equals applyTargetDetection on the whole image.
    %
    %   Inputs:
    %       MODEL - the Model field of an iterativeTargetDetection result (or
    %               the complete result)
    %       CUBE  - height-by-width-by-bands image on the same bands as the fit
    %
    %   Options:
    %       TileHeight        - image rows per strip (32)
    %       Sink              - @(rows, tile) callback receiving the row
    %                           indices and a struct of strip maps; R is then
    %                           an empty struct ([] = collect all maps in R)
    %       Mask              - height-by-width logical mask of pixels to score
    %       Axis, AxisUnits   - band coordinates and units checked against the
    %                           model (as in applyTargetDetection)
    %
    %   Result (struct, without Sink): height-by-width(-by-targets) maps
    %   PixelClass, Classifications, Contributions, Scores, QResiduals,
    %   ClutterMask, plus TargetNames and QLimit.
    %
    %   Notes:
    %       XAxis= and XAxisUnits= are deprecated aliases of Axis= and
    %       AxisUnits= (warn once per session).
    %
    %   Example:
    %       rng(0); x = linspace(0, 1, 60);
    %       target = exp(-((x - 0.4)/0.05).^2);
    %       cube = reshape(1 + 0.3*x, 1, 1, []) .* (0.8 + 0.4*rand(40, 20)) + 0.002*randn(40, 20, 60);
    %       cube(5:8, 5:8, :) = cube(5:8, 5:8, :) + 0.3*reshape(target, 1, 1, []);
    %       fitted = patworks.detection.iterativeTargetDetection(cube, target);
    %       R = patworks.detection.scoreTargetTiles(fitted.Model, cube, TileHeight=10);
    %       disp(size(R.Scores)), disp(nnz(R.PixelClass == "detected"))
    %
    %   See also patworks.detection.applyTargetDetection,
    %   patworks.detection.iterativeTargetDetection
    arguments
        model (1,1) struct
        cube {mustBeNumeric,mustBeReal,mustBeNonempty}
        opts.TileHeight (1,1) double {mustBePositive,mustBeInteger}=32
        opts.Mask logical=[]
        opts.Axis=[]
        opts.XAxis   % deprecated alias of Axis
        opts.AxisUnits (1,1) string=""
        opts.XAxisUnits (1,1) string   % deprecated alias of AxisUnits
        opts.Sink=[]
    end
    opts = patworks.internal.deprecatedOption(opts, "XAxis", "Axis", "patworks.detection.scoreTargetTiles", []);
    opts = patworks.internal.deprecatedOption(opts, "XAxisUnits", "AxisUnits", "patworks.detection.scoreTargetTiles", "");
    if ndims(cube)~=3, error('patworks:detection:Cube','Supply a height-by-width-by-bands cube.'); end
    [h,w,~]=size(cube);
    if ~isempty(opts.Mask) && ~isequal(size(opts.Mask),[h w]), error('patworks:detection:Mask','Mask must match image dimensions.'); end
    if ~isempty(opts.Sink) && ~isa(opts.Sink,'function_handle'), error('patworks:detection:Sink','Supply a tile callback.'); end
    out=struct();
    for first=1:opts.TileHeight:h
        rows=first:min(h,first+opts.TileHeight-1); mask=[];
        if ~isempty(opts.Mask), mask=opts.Mask(rows,:); end
        r=patworks.detection.applyTargetDetection(model,cube(rows,:,:),Mask=mask,Axis=opts.Axis,AxisUnits=opts.AxisUnits);
        fields=["PixelClass","Classifications","Contributions","Scores","QResiduals","ClutterMask"];
        tile=struct();
        for name=fields
            data=r.(name); dim=size(data,2);
            tile.(name)=reshape(data,numel(rows),w,dim);
            if isempty(opts.Sink)
                if first==1, out.(name)=repmat(data(1,1),h,w,dim); end
                out.(name)(rows,:,:)=tile.(name);
            end
        end
        if ~isempty(opts.Sink), opts.Sink(rows,tile); end
    end
    if isempty(opts.Sink), out.TargetNames=r.TargetNames; out.QLimit=r.QLimit; end
end
