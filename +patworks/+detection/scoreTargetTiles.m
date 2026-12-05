function out=scoreTargetTiles(model,cube,opts)
%scoreTargetTiles - Score a calibrated ITD model in bounded image strips.
%   R = scoreTargetTiles(M,CUBE,TileHeight=32) returns spatial maps.
%   Sink=@(rows,tile)writeTile(rows,tile) delivers strips progressively
%   and returns an empty structure. The model stays fixed across strips.
    arguments
        model (1,1) struct
        cube {mustBeNumeric,mustBeReal,mustBeNonempty}
        opts.TileHeight (1,1) double {mustBePositive,mustBeInteger}=32
        opts.Mask logical=[]
        opts.XAxis=[]
        opts.XAxisUnits (1,1) string=""
        opts.Sink=[]
    end
    if ndims(cube)~=3, error('patworks:image:Cube','Supply a height-by-width-by-bands cube.'); end
    [h,w,~]=size(cube);
    if ~isempty(opts.Mask) && ~isequal(size(opts.Mask),[h w]), error('patworks:image:Mask','Mask must match image dimensions.'); end
    if ~isempty(opts.Sink) && ~isa(opts.Sink,'function_handle'), error('patworks:image:Sink','Supply a tile callback.'); end
    out=struct();
    for first=1:opts.TileHeight:h
        rows=first:min(h,first+opts.TileHeight-1); mask=[];
        if ~isempty(opts.Mask), mask=opts.Mask(rows,:); end
        r=patworks.detection.applyTargetDetection(model,cube(rows,:,:),Mask=mask,XAxis=opts.XAxis,XAxisUnits=opts.XAxisUnits);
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
