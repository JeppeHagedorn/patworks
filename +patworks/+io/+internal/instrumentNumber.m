function value=instrumentNumber(bytes,offset,count,type)
    %instrumentNumber - Decode bounded little-endian numeric fields
    switch type
        case {'uint8','int8'},width=1;
        case {'uint16','int16'},width=2;
        case {'uint32','int32','single'},width=4;
        case {'uint64','int64','double'},width=8;
        otherwise,error('patworks:io:InternalType','Unsupported internal numeric type.');
    end
    offset=double(offset);count=double(count);
    if ~isscalar(offset) || ~isscalar(count) || ~isfinite(offset) || ~isfinite(count) || ...
            offset<0 || count<0 || fix(offset)~=offset || fix(count)~=count || ...
            count>(numel(bytes)-offset)/width
        error('patworks:io:TruncatedFile','A numeric field extends beyond the input file or block.');
    end
    value=typecast(reshape(bytes(offset+(1:count*width)),1,[]),type);
    [~,~,endian]=computer;
    if endian=='B' && width>1,value=swapbytes(value);end
end
