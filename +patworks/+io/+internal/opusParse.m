function part=opusParse(bytes,requested,channel)
    %opusParse - Decode bounded OPUS directories, parameters and 1-D data
    %   PART = opusParse(BYTES,REQUESTED,CHANNEL) decodes one Bruker OPUS
    %   file held in memory and returns one one-dimensional data block.
    %
    %   Inputs:
    %       BYTES     - uint8 column, the whole file
    %       REQUESTED - block name to return ("a", "t", "scsm", "a_2", ...;
    %                   see dataName), or "" for the priority choice below
    %       CHANNEL   - "any", "sample" or "reference": the role allowed for
    %                   single-channel ("sc") and interferogram ("ig") blocks;
    %                   it does not restrict other block families
    %
    %   Output PART (struct):
    %       X              - 1-by-NPT double, stored values times CSF
    %       Metadata       - XAxis (linspace(FXV,LXV,NPT)), AxisLabel,
    %                        AxisUnit, AxisProvided, SourceMetadata (header
    %                        fields, the decoded directory and the parameter
    %                        sections), Parameters (of the chosen data-status
    %                        block), AvailableBlocks, Blocks (one registry
    %                        entry per supported data block), UnsupportedBlocks
    %       SampleMetadata - Block, Timestamp (NaT when undecodable), DateRaw,
    %                        TimeRaw, DirectoryIndex, StatusIndex
    %       BlockKey       - name of the returned block
    %
    %   File layout (all little-endian; offsets are ZERO-BASED byte offsets,
    %   as instrumentNumber takes them, so byte k is BYTES(k+1)):
    %       0-3   magic number 0x0A0AFEFE, stored as bytes 0A 0A FE FE
    %       4     format version, float64
    %       12    directory offset, uint32
    %       16    maximum number of directory entries, uint32
    %       20    number of directory entries in use, uint32
    %   The directory is a run of entries of three uint32 values:
    %       type (bit field, decodeType), length in 4-byte words, offset of
    %       the block in bytes. An all-zero length and offset is an empty slot.
    %
    %   Block type fields (decodeType; Duran, brukeropus constants page):
    %       codes(1) bits 0-1   complex/real component (0, 3 = real, supported)
    %       codes(2) bits 2-3   channel role (0 none, 1 sample, 2 reference)
    %       codes(3) bits 4-9   block class (0 data, 1 data-status parameters,
    %                           >1 other parameter sections: instrument,
    %                           acquisition, optics, sample, ...)
    %       codes(4) bits 10-16 data type (13 directory; 1-12, 14-19, 22 the
    %                           1-D spectrum kinds of dataName; >= 32
    %                           multichannel)
    %       codes(5) bits 17-18 derivative order (0 supported)
    %       codes(6) bits 19-21 extended type (0 plain, 2 series, 4 compact,
    %                           5 excluded/auxiliary)
    %       bit 30              0 marks a modified (processed) block
    %
    %   Data blocks hold NPT values of type DPF (1 float32, 2 int32) scaled
    %   by CSF; NPT, DPF, CSF, FXV, LXV come from the paired data-status
    %   block. Parameter records: see parameters().
    %
    %   Channel selection: CHANNEL filters only the "sc"/"ig" families by
    %   role. With REQUESTED = "" the first family in the priority list
    %   (processed spectra first, raw single channels and interferograms
    %   last) with an eligible block is taken, and within it the last
    %   eligible block, so a processed a_2 wins over a.
    %
    %   Unsupported (error): series (codes(6) = 2) and compact
    %   (codes(6) = 4) data, DPF other than 1 or 2, parameter types other
    %   than 0-4. Listed in Metadata.UnsupportedBlocks and never returned:
    %   complex components, derivatives, qualified auxiliary and
    %   multichannel blocks. Only one 1-D block is decoded per call.
    %
    %   Reference: Duran J. brukeropus documentation (file/parse,
    %   file/constants, file/data), https://joshduran.github.io/brukeropus/;
    %   independent implementation from that description, scope in
    %   docs/DATA.md ("OPUS").
    number=@(offset,count,type)patworks.io.internal.instrumentNumber(bytes,offset,count,type);
    % Fixed 24-byte header: magic, version (float64 at 4), directory
    % offset (uint32 at 12), maximum and used entry counts (16, 20).
    if numel(bytes)<24,error('patworks:io:TruncatedFile','An OPUS header requires 24 bytes.');end
    if ~isequal(bytes(1:4)',uint8([10 10 254 254]))
        error('patworks:io:OPUSSignature','The file does not have the Bruker OPUS signature.');
    end
    version=number(4,1,'double');directoryOffset=double(number(12,1,'uint32'));
    maxEntries=double(number(16,1,'uint32'));n=double(number(20,1,'uint32'));
    if ~isfinite(version) || directoryOffset<24 || n<1 || n>maxEntries
        error('patworks:io:OPUSHeader','Invalid OPUS version, directory location or entry count.');
    end
    % Directory: n rows of [type, length in 4-byte words, byte offset].
    raw=reshape(number(directoryOffset,3*n,'uint32'),3,[])';
    prototype=struct('DirectoryIndex',0,'Type',uint32(0),'TypeCodes',zeros(1,6), ...
        'ByteOffset',0,'Bytes',0,'IsModified',false,'Parameters',struct(), ...
        'UnsupportedReason',"", ...
        'ParameterRecords',struct('Name',{},'Type',{},'Words',{},'Value',{}));
    directory=repmat(prototype,n,1);dataIndices=zeros(n,1);statusIndices=zeros(n,1);
    dataCount=0;statusCount=0;sections=cell(n,1);sectionCount=0;
    for index=1:n
        type=raw(index,1);offset=double(raw(index,3));sizeBytes=4*double(raw(index,2));
        if sizeBytes==0 && offset==0,continue;end   % unused directory slot
        if offset<24 || sizeBytes>numel(bytes)-offset
            error('patworks:io:TruncatedFile','An OPUS directory entry points outside the file.');
        end
        codes=decodeType(type);directory(index).DirectoryIndex=index;
        directory(index).Type=type;directory(index).TypeCodes=codes;
        directory(index).ByteOffset=offset;directory(index).Bytes=sizeBytes;
        % Bit 30 clear marks a modified (processed) block.
        directory(index).IsModified=bitand(type,uint32(2^30))==0;
        % Class 0 is data; data type 13 is the directory block itself.
        isData=codes(3)==0 && ~ismember(codes(4),[0 13]);
        isDirectory=codes(3)==0 && codes(4)==13;
        if ~isDirectory && offset<directoryOffset+12*n && offset+sizeBytes>directoryOffset
            error('patworks:io:OPUSDirectory','An OPUS payload overlaps the active block directory.');
        end
        % Extended types 2 (series) and 4 (compact) need other decoders.
        if isData && codes(6)==2
            error('patworks:io:OPUSSeries','OPUS series require a separate multidimensional decoder and are unsupported.');
        elseif isData && codes(6)==4
            error('patworks:io:OPUSCompact','Compact OPUS data blocks are unsupported.');
        end
        % Parameter blocks: class 1 is the data-status block of a data
        % block, classes >1 are general sections (kept for timestamps);
        % [0 0 0 0 0 1] is a parameter block stored with class 0.
        if codes(3)>0 || isequal(codes,[0 0 0 0 0 1])
            [params,records]=parameters(bytes(offset+(1:sizeBytes)));
            directory(index).Parameters=params;directory(index).ParameterRecords=records;
            if codes(3)==1
                statusCount=statusCount+1;statusIndices(statusCount)=index;
            else
                sectionCount=sectionCount+1;sections{sectionCount}=directory(index);
            end
        elseif isData && ismember(codes(4),[1:12 14:19 22]) && codes(6)~=5
            % A known 1-D kind: only real (0/3), underived, plain blocks.
            if ~ismember(codes(1),[0 3]) || codes(5)~=0 || codes(6)~=0
                directory(index).UnsupportedReason="Complex component, derivative or qualified auxiliary block";
                continue
            end
            dataCount=dataCount+1;dataIndices(dataCount)=index;
        elseif isData && mod(codes(4),32)~=codes(4)   % data type >= 32
            directory(index).UnsupportedReason="Multichannel auxiliary block";
        end
    end
    dataIndices=dataIndices(1:dataCount);statusIndices=statusIndices(1:statusCount);
    unsupported=directory(strlength([directory.UnsupportedReason])>0);
    if dataCount==0
        if ~isempty(unsupported),error('patworks:io:OPUSDataType','Only unsupported complex, derivative, multichannel or qualified auxiliary data were found.');end
        error('patworks:io:OPUSNoData','No supported one-dimensional OPUS data blocks were found.');
    end
    registry=repmat(struct('Name',"",'BaseType',"",'Role',0,'DirectoryIndex',0, ...
        'StatusIndex',0,'IsModified',false,'TypeCodes',zeros(1,6),'Parameters',struct(), ...
        'StoredPointCount',0,'TrailingPointCount',0),dataCount,1);
    % Pair each data block with an unused data-status block (class 1) that
    % has the same component, role, data type, derivative and extended
    % type (tuple fields 1, 2, 4, 5, 6; field 3 is the class), preferring
    % the same modified flag, then the first in directory order.
    used=false(n,1);
    for index=1:dataCount
        data=directory(dataIndices(index));tuple=data.TypeCodes;
        candidates=statusIndices(~used(statusIndices));
        keep=false(size(candidates));
        for candidate=1:numel(candidates)
            status=directory(candidates(candidate));statusTuple=status.TypeCodes;
            keep(candidate)=isequal(statusTuple([1 2 4 5 6]),tuple([1 2 4 5 6]));
        end
        candidates=candidates(keep);
        if isempty(candidates)
            error('patworks:io:OPUSDataStatus','A data block has no unused matching data-status parameter block.');
        end
        sameModified=[directory(candidates).IsModified]'==data.IsModified;
        if any(sameModified),candidates=candidates(sameModified);end
        % Repeated identical type tuples pair by their directory occurrence.
        % Modification identity takes precedence when status flags provide it.
        statusIndex=candidates(1);used(statusIndex)=true;
        params=directory(statusIndex).Parameters;
        validateStatus(params,data.Bytes);
        [base,roleName]=dataName(tuple(4),tuple(2));
        registry(index)=struct('Name',base+roleName,'BaseType',base,'Role',tuple(2), ...
            'DirectoryIndex',data.DirectoryIndex,'StatusIndex',statusIndex, ...
            'IsModified',data.IsModified,'TypeCodes',tuple,'Parameters',params, ...
            'StoredPointCount',data.Bytes/4,'TrailingPointCount',data.Bytes/4-params.NPT);
    end
    % Name the blocks: originals before modified ones, then directory
    % order; repeats of a family get _2, _3, ...
    [~,order]=sortrows([[registry.IsModified]' [registry.DirectoryIndex]'],[1 2]);
    registry=registry(order);
    for index=1:dataCount
        baseName=registry(index).Name;
        previous=sum(arrayfun(@(entry)entry.BaseType==registry(index).BaseType && ...
            entry.Role==registry(index).Role,registry(1:index-1)));
        % Absorbance/transmittance have no role suffix; count by final name.
        if index>1 && ~ismember(registry(index).BaseType,["sc","ig"])
            previous=sum([registry(1:index-1).BaseType]==registry(index).BaseType);
        end
        if previous>0,registry(index).Name=baseName+"_"+string(previous+1);end
    end
    % CHANNEL restricts only the single-channel and interferogram families.
    available=reshape([registry.Name],1,[]);eligible=true(1,dataCount);
    if channel~="any"
        role=1;if channel=="reference",role=2;end
        for index=1:dataCount
            if ismember(registry(index).BaseType,["sc","ig"]),eligible(index)=registry(index).Role==role;end
        end
    end
    if requested~=""
        selected=find(available==requested,1);
        if isempty(selected),error('patworks:io:OPUSBlock','Requested block %s is unavailable. Available blocks: %s.',requested,strjoin(available,', '));end
        if ~eligible(selected),error('patworks:io:OPUSChannel','Requested Block conflicts with the SingleChannel filter.');end
    else
        selected=[];
        % Processed spectra (GC, Raman, photoacoustic, absorbance,
        % reflectance, emission, transmittance, ...) before the raw
        % single channels and interferograms they are computed from;
        % the last eligible block of the first such family wins.
        for priority=["gcsc","ra","pas","aria","a","logr","atr","r", ...
                "e","arit","t","km","tr","pw","gcig","ig","ph","sc","match"]
            matches=find([registry.BaseType]==priority & eligible);
            if ~isempty(matches),selected=matches(end);break;end
        end
        if isempty(selected),error('patworks:io:OPUSNoData','No supported OPUS block satisfies the SingleChannel filter.');end
    end
    % Decode NPT values of type DPF at the block offset, scale by CSF and
    % build the linear axis FXV..LXV.
    entry=registry(selected);data=directory(entry.DirectoryIndex);params=entry.Parameters;
    count=double(params.NPT);format=double(params.DPF);
    type='single';if format==2,type='int32';end
    values=double(number(data.ByteOffset,count,type))*double(params.CSF);
    axis=linspace(double(params.FXV),double(params.LXV),count);
    if any(~isfinite(axis)),error('patworks:io:OPUSAxis','Decoded OPUS coordinates must be finite.');end
    [label,unit]=axisUnits(params);
    [timestamp,dateText,timeText]=timestampValue(params,sections(1:sectionCount),entry.Role);
    header=struct('Version',version,'DirectoryOffset',directoryOffset,'MaxEntries',maxEntries, ...
        'EntryCount',n,'Directory',directory,'ParameterSections',{sections(1:sectionCount)}, ...
        'TimestampInterpretation',"Unzoned acquisition wall clock; DAT and TIM retained verbatim");
    metadata=struct('XAxis',axis,'AxisLabel',label,'AxisUnit',unit,'AxisProvided',true, ...
        'SourceMetadata',header,'Parameters',params,'AvailableBlocks',available,'Blocks',registry, ...
        'UnsupportedBlocks',unsupported);
    sample=struct('Block',entry.Name,'Timestamp',timestamp,'DateRaw',dateText,'TimeRaw',timeText, ...
        'DirectoryIndex',entry.DirectoryIndex,'StatusIndex',entry.StatusIndex);
    part=struct('X',values,'Metadata',metadata,'SampleMetadata',sample,'BlockKey',entry.Name);
end
function tuple=decodeType(value)
    % Split a directory type word into the six fields of the header map
    % (shift, mask): component (0,3), role (2,3), class (4,63), data type
    % (10,127), derivative (17,3), extended type (19,7).
    shifts=[0 2 4 10 17 19];masks=[3 3 63 127 3 7];tuple=zeros(1,6);
    for index=1:6,tuple(index)=double(bitand(bitshift(value,-shifts(index)),uint32(masks(index))));end
end
function [params,records]=parameters(bytes)
    % Decode a parameter block. Each record: a 3-character name plus a pad
    % byte (bytes 0-3), uint16 type at 4 (0 int32, 1 float64, 2-4 text),
    % uint16 value size in 16-bit words at 6, then the value; the block
    % ends at a record named 'END'.
    params=struct();records=struct('Name',{},'Type',{},'Words',{},'Value',{});cursor=0;ended=false;
    while cursor<numel(bytes)
        if numel(bytes)-cursor<8,error('patworks:io:OPUSParameter','An OPUS parameter header is truncated.');end
        key=char(bytes(cursor+(1:3))');
        if strcmp(key,'END'),ended=true;break;end
        if isempty(regexp(key,'^[A-Za-z0-9_]{3}$','once'))
            error('patworks:io:OPUSParameter','An OPUS parameter has an invalid three-character name.');
        end
        kind=double(patworks.io.internal.instrumentNumber(bytes,cursor+4,1,'uint16'));
        words=double(patworks.io.internal.instrumentNumber(bytes,cursor+6,1,'uint16'));
        sizeBytes=2*words;cursor=cursor+8;
        if sizeBytes>numel(bytes)-cursor || (kind==0 && sizeBytes<4) || (kind==1 && sizeBytes<8)
            error('patworks:io:OPUSParameter','An OPUS parameter has an invalid value size.');
        end
        if kind==0,value=double(patworks.io.internal.instrumentNumber(bytes,cursor,1,'int32'));
        elseif kind==1,value=patworks.io.internal.instrumentNumber(bytes,cursor,1,'double');
        elseif ismember(kind,[2 3 4]),value=patworks.io.internal.instrumentText(bytes(cursor+(1:sizeBytes)));
        else,error('patworks:io:OPUSParameter','Unsupported OPUS parameter type %d.',kind);end
        field=matlab.lang.makeValidName(key);
        if isfield(params,field),error('patworks:io:OPUSParameter','Duplicate parameter %s in the same OPUS section.',key);end
        params.(field)=value;
        records(end+1)=struct('Name',string(key),'Type',kind,'Words',words,'Value',value); %#ok<AGROW>
        cursor=cursor+sizeBytes;
    end
    if ~ended,error('patworks:io:OPUSParameter','An OPUS parameter section has no END marker.');end
end
function validateStatus(params,sizeBytes)
    % The data-status block must give NPT, DPF, CSF, FXV and LXV, and NPT
    % 4-byte values must fit in the data block.
    fields={'NPT','DPF','CSF','FXV','LXV'};
    for index=1:numel(fields)
        if ~isfield(params,fields{index}) || ~isnumeric(params.(fields{index})) || ...
                ~isscalar(params.(fields{index})) || ~isfinite(params.(fields{index}))
            error('patworks:io:OPUSDataStatus','A numeric data-status parameter %s is missing or invalid.',fields{index});
        end
    end
    if ~ismember(params.DPF,[1 2]),error('patworks:io:OPUSDataFormat','Supported OPUS DPF values are 1 (float32) and 2 (int32).');end
    if params.NPT<1 || fix(params.NPT)~=params.NPT || params.NPT>sizeBytes/4
        error('patworks:io:OPUSPointCount','OPUS NPT must fit inside the one-dimensional data block.');
    end
end
function [base,roleName]=dataName(kind,role)
    % Block family name of data type KIND (codes(4)); sc and ig take a
    % sample (sm) or reference (rf) suffix from the role field.
    switch kind
        case 1,base="sc";
        case 2,base="ig";
        case 3,base="ph";
        case 4,base="a";
        case 5,base="t";
        case 6,base="km";
        case 7,base="tr";
        case 8,base="gcig";
        case 9,base="gcsc";
        case 10,base="ra";
        case 11,base="e";
        case 12,base="r";
        case 14,base="pw";
        case 15,base="logr";
        case 16,base="atr";
        case 17,base="pas";
        case 18,base="arit";
        case 19,base="aria";
        case 22,base="match";
        otherwise
            error('patworks:io:OPUSDataType','Unsupported OPUS data type %d.',kind);
    end
    roleName="";
    if ismember(kind,[1 2])
        if role==1,roleName="sm";elseif role==2,roleName="rf";end
    end
end
function [label,unit]=axisUnits(params)
    unit="";label="Coordinate";
    if ~isfield(params,'DXU'),return;end
    code=upper(string(params.DXU));
    if ~isscalar(code),error('patworks:io:OPUSAxis','DXU must be a scalar unit code.');end
    switch code
        case "WN",label="Wavenumber";unit="cm^-1";
        case "WL",label="Wavelength";unit="um";
        case "PNT",label="Point";unit="index";
        case "F",label="Frequency";unit="Hz";
        case "MIN",label="Time";unit="min";
        case "LOGWN",label="Log wavenumber";unit="log(cm^-1)";
        otherwise,label="OPUS "+code;unit=code;
    end
end
function [value,dateText,timeText]=timestampValue(params,sections,role)
    dateText="";timeText="";value=NaT;
    if isfield(params,'DAT'),dateText=string(params.DAT);end
    if isfield(params,'TIM'),timeText=string(params.TIM);end
    for index=1:numel(sections)
        section=sections{index};
        if ~ismember(section.TypeCodes(2),[0 role]),continue;end
        if dateText=="" && isfield(section.Parameters,'DAT'),dateText=string(section.Parameters.DAT);end
        if timeText=="" && isfield(section.Parameters,'TIM'),timeText=string(section.Parameters.TIM);end
    end
    if ~isscalar(dateText) || ~isscalar(timeText),return;end
    date=regexp(char(dateText),'^(\d{1,2})[/.](\d{1,2})[/.](\d{4})$','tokens','once');
    if ~isempty(date),parts=str2double(date);day=parts(1);month=parts(2);year=parts(3);
    else
        date=regexp(char(dateText),'^(\d{4})-(\d{1,2})-(\d{1,2})$','tokens','once');
        if isempty(date),return;end
        parts=str2double(date);year=parts(1);month=parts(2);day=parts(3);
    end
    time=regexp(char(timeText),'^(\d{1,2}):(\d{2}):(\d{2}(?:\.\d+)?)','tokens','once');
    if isempty(time),return;end
    parts=str2double(time);hour=parts(1);minute=parts(2);second=parts(3);
    if year<1 || month<1 || month>12 || day<1 || day>31 || hour>23 || minute>59 || second>=60,return;end
    candidate=datetime(year,month,day,hour,minute,second);
    components=datevec(candidate);
    if isequal(components(1:5),[year month day hour minute]) && abs(components(6)-second)<1e-6,value=candidate;end
end
