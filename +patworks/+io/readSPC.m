function result=readSPC(files,options)
    %readSPC - Read Thermo Galactic version 4B spectral files natively
    %   R = readSPC(FILES) reads one filename or a vector of filenames into
    %   R.X (spectra by variables). Every subfile becomes one row. Shared
    %   linear, shared explicit and per-subfile explicit axes are supported;
    %   all stacked axes must be exactly equal. No resampling is performed.
    %
    %   R = readSPC(...,MaxBytes=B) limits cumulative input bytes before
    %   allocation (default 1 GiB). Decoded doubles require additional memory.
    %   The reader supports little-endian 4B, float32 and exponent-scaled
    %   signed int16/int32 data. Older and big-endian variants are rejected.
    %
    %   R = readSPC(...,SortByTime=true) sorts resolved acquisition times
    %   first and keeps unresolved rows last in input order. X, row metadata
    %   and sample IDs move together; R.Rows retains original row indices.
    %
    %   R.Metadata retains header fields and coordinates. R.SampleMetadata
    %   retains subfile index, Z/W positions, scan counts and FileTimestamp.
    %   Timestamp adds Z only for recognized time units; other Z units give
    %   NaT with an explicit TimestampStatus. R.Source includes file SHA256.
    %   Files are read without PLS_Toolbox or DataSet objects.
    %
    %   See also patworks.io.readOPUS, patworks.io.importSpectra
    arguments
        files
        options.SortByTime (1,1) {mustBeA(options.SortByTime,'logical')}=false
        options.MaxBytes (1,1) {mustBeNumeric,mustBeReal,mustBeFinite,mustBePositive}=1073741824
    end
    result=patworks.io.internal.instrumentRead(files,double(options.MaxBytes),@parseSPC,"spc");
    result.Metadata.SortByTime=options.SortByTime;
    if options.SortByTime
        times=result.SampleMetadata.Timestamp;known=find(~isnat(times));
        [~,localOrder]=sort(times(known),'ascend');
        order=[known(localOrder);find(isnat(times))];
        result.X=result.X(order,:);result.Rows=result.Rows(order);
        result.Metadata.SampleIDs=result.Metadata.SampleIDs(order);
        for field=string(fieldnames(result.SampleMetadata))'
            values=result.SampleMetadata.(field);
            result.SampleMetadata.(field)=values(order,:);
        end
    end
end
function part=parseSPC(bytes)
    number=@(offset,count,type)patworks.io.internal.instrumentNumber(bytes,offset,count,type);
    text=@(offset,count)patworks.io.internal.instrumentText(bytes(offset+(1:count)));
    if numel(bytes)<512,error('patworks:io:TruncatedFile','The SPC main header requires 512 bytes.');end
    version=number(1,1,'uint8');
    if version~=75,error('patworks:io:SPCVersion','Only little-endian SPC version 4B is supported (found 0x%02X).',version);end
    flags=number(0,1,'uint8');mainExponent=double(number(3,1,'int8'));
    p=double(number(4,1,'uint32'));n=double(number(24,1,'uint32'));
    multi=bitand(flags,uint8(4))~=0;perAxis=bitand(flags,uint8(64))~=0;
    explicit=bitand(flags,uint8(128))~=0;small=bitand(flags,uint8(1))~=0;
    if n<1 || (~multi && n~=1)
        error('patworks:io:SPCHeader','SPC subfile count must be positive and agree with the multifile flag.');
    end
    if perAxis && (~multi || ~explicit)
        error('patworks:io:SPCHeader','Independent X arrays require both multifile and explicit-X flags.');
    end
    if n>floor((numel(bytes)-512)/32)
        error('patworks:io:TruncatedFile','The declared SPC subfile headers do not fit in the file.');
    end
    cursor=512;axis=[];
    if ~perAxis
        minimumWidth=4;if small && (multi || mainExponent~=-128),minimumWidth=2;end
        if p<1 || p>(numel(bytes)-cursor-32*n)/(minimumWidth*n+4*explicit)
            error('patworks:io:TruncatedFile','The declared SPC point count cannot fit in the input file.');
        end
        if explicit,axis=double(number(cursor,p,'single'));cursor=cursor+4*p;
        else
            limits=[number(8,1,'double'),number(16,1,'double')];
            axis=linspace(limits(1),limits(2),p);
        end
    end
    rows=cell(n,1);headers=cell(n,1);
    for row=1:n
        subStart=cursor;sub=number(cursor,32,'uint8');cursor=cursor+32;
        subNumber=@(offset,count,type)patworks.io.internal.instrumentNumber(sub,offset,count,type);
        exponent=double(subNumber(1,1,'int8'));
        if ~multi,exponent=mainExponent;end
        floatMode=exponent==-128;
        if perAxis
            count=double(subNumber(16,1,'uint32'));
            if count<1,error('patworks:io:SPCHeader','Independent SPC axes require positive subfile point counts.');end
            localAxis=double(number(cursor,count,'single'));cursor=cursor+4*count;
            if row==1,axis=localAxis;p=count;
            elseif ~isequal(axis,localAxis),error('patworks:io:AxisMismatch','SPC subfiles have different X coordinates.');end
        else,count=p;end
        if floatMode,values=double(number(cursor,count,'single'));width=4;
        elseif small,values=double(number(cursor,count,'int16'))*2^(exponent-16);width=2;
        else,values=double(number(cursor,count,'int32'))*2^(exponent-32);width=4;end
        cursor=cursor+width*count;rows{row}=values;
        headers{row}=struct('Flags',subNumber(0,1,'uint8'),'Exponent',exponent, ...
            'Index',double(subNumber(2,1,'uint16')),'Z',double(subNumber(4,1,'single')), ...
            'NextZ',double(subNumber(8,1,'single')),'Noise',double(subNumber(12,1,'single')), ...
            'NumPoints',count,'Scans',double(subNumber(20,1,'uint32')), ...
            'W',double(subNumber(24,1,'single')),'ByteOffset',subStart);
    end
    if any(~isfinite(axis)),error('patworks:io:SPCAxis','SPC coordinates must be finite.');end
    dateCode=number(32,1,'uint32');timestamp=packedDate(dateCode);
    xCode=double(number(28,1,'uint8'));[label,unit]=axisUnits(xCode);
    header=struct('Version',"4B",'Flags',flags,'ExperimentType',number(2,1,'uint8'), ...
        'Exponent',mainExponent,'NumPoints',p,'NumSubfiles',n,'XUnitCode',xCode, ...
        'YUnitCode',number(29,1,'uint8'),'ZUnitCode',number(30,1,'uint8'), ...
        'PackedDate',dateCode,'Resolution',text(36,9),'Instrument',text(45,9), ...
        'Comment',text(88,130),'AxisLabels',text(218,30),'LogOffset',number(248,1,'uint32'), ...
        'Subfiles',[headers{:}]);
    header.LogText=logText(bytes,double(header.LogOffset),cursor);
    sub=[headers{:}];z=[sub.Z]';
    [rowTimes,offsetSeconds,timingStatus]=subfileTimes(timestamp,z,double(header.ZUnitCode));
    sample=struct('SubfileIndex',[sub.Index]','Z',z, ...
        'NextZ',[sub.NextZ]','Noise',[sub.Noise]','Scans',[sub.Scans]','W',[sub.W]', ...
        'Timestamp',rowTimes,'FileTimestamp',repmat(timestamp,n,1), ...
        'ZOffsetSeconds',offsetSeconds,'TimestampStatus',timingStatus, ...
        'TimestampRaw',repmat(dateCode,n,1));
    metadata=struct('XAxis',axis,'AxisLabel',label,'AxisUnit',unit,'AxisProvided',true, ...
        'SourceMetadata',header);
    part=struct('X',vertcat(rows{:}),'Metadata',metadata,'SampleMetadata',sample);
end
function [times,offset,status]=subfileTimes(fileTime,z,code)
    times=NaT(size(z));offset=nan(size(z));
    status=repmat("non-temporal-or-unknown-z-unit",size(z));
    switch code
        case 4,factor=1;
        case 5,factor=60;
        case 11,factor=86400;
        case 23,factor=1e-3;
        case 24,factor=1e-6;
        case 25,factor=1e-9;
        case 30,factor=3600;
        otherwise,return
    end
    offset=z*factor;valid=isfinite(offset);
    status(:)="invalid-z-offset";
    if isnat(fileTime),status(valid)="invalid-file-date";return;end
    times(valid)=fileTime+seconds(offset(valid));status(valid)="resolved";
end
function value=packedDate(code)
    year=double(bitshift(code,-20));month=double(bitand(bitshift(code,-16),uint32(15)));
    day=double(bitand(bitshift(code,-11),uint32(31)));hour=double(bitand(bitshift(code,-6),uint32(31)));
    minute=double(bitand(code,uint32(63)));value=NaT;
    if year<1 || month<1 || month>12 || day<1 || day>31 || hour>23 || minute>59,return;end
    candidate=datetime(year,month,day,hour,minute,0);
    if isequal(datevec(candidate),[year month day hour minute 0]),value=candidate;end
end
function value=logText(bytes,offset,dataEnd)
    value="";if offset==0,return;end
    if offset<dataEnd,error('patworks:io:SPCLog','The SPC log overlaps spectral data.');end
    fields=double(patworks.io.internal.instrumentNumber(bytes,offset,5,'uint32'));
    sizeBytes=fields(1);textOffset=fields(3);
    if sizeBytes<64 || textOffset<64 || textOffset>sizeBytes || sizeBytes>numel(bytes)-offset
        error('patworks:io:SPCLog','Invalid SPC log size or text offset.');
    end
    value=patworks.io.internal.instrumentText(bytes(offset+textOffset+1:offset+sizeBytes));
end
function [label,unit]=axisUnits(code)
    switch code
        case 0,label="Coordinate";unit="";
        case 1,label="Wavenumber";unit="cm^-1";
        case 2,label="Wavelength";unit="um";
        case 3,label="Wavelength";unit="nm";
        case 4,label="Time";unit="s";
        case 5,label="Time";unit="min";
        case 6,label="Frequency";unit="Hz";
        case 7,label="Frequency";unit="kHz";
        case 8,label="Frequency";unit="MHz";
        case 9,label="Mass";unit="m/z";
        case 10,label="Shift";unit="ppm";
        case 11,label="Time";unit="days";
        case 12,label="Time";unit="years";
        case 13,label="Raman shift";unit="cm^-1";
        case 14,label="Energy";unit="eV";
        case 16,label="Diode";unit="index";
        case 17,label="Channel";unit="index";
        case 18,label="Angle";unit="deg";
        case 19,label="Temperature";unit="F";
        case 20,label="Temperature";unit="C";
        case 21,label="Temperature";unit="K";
        case 22,label="Point";unit="index";
        case 23,label="Time";unit="ms";
        case 24,label="Time";unit="us";
        case 25,label="Time";unit="ns";
        case 26,label="Frequency";unit="GHz";
        case 27,label="Distance";unit="cm";
        case 28,label="Distance";unit="m";
        case 29,label="Distance";unit="mm";
        case 30,label="Time";unit="hours";
        case 255,label="Coordinate";unit="";
        otherwise,label="SPC X unit "+string(code);unit="code:"+string(code);
    end
end
