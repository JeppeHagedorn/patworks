function part=jcampParse(bytes,peakTables)
    %jcampParse - Decode the spectra of one JCAMP-DX file
    %   PART = jcampParse(BYTES,PEAKTABLES) returns X (one row per spectral
    %   block), Metadata (XAxis, AxisLabel, AxisUnit, SourceMetadata) and
    %   SampleMetadata for patworks.io.internal.instrumentRead. PEAKTABLES is
    %   "error" or "skip". Written from McDonald & Wilks (1988) and
    %   Lampen et al. (1999); see docs/DATA.md.
    fileLines=splitlines(string(char(reshape(bytes,1,[]))));
    fileLines=strtrim(regexprep(fileLines,'\$\$.*$',''));
    isLabel=startsWith(fileLines,"##");
    first=find(isLabel,1);
    if isempty(first) || any(fileLines(1:first-1)~="")
        error('patworks:io:JCAMPFormat','A JCAMP-DX file starts with ##TITLE=; this file does not.');
    end
    labelRows=find(isLabel);
    labelText=fileLines(labelRows);
    if ~all(contains(labelText,"="))
        bad=labelRows(find(~contains(labelText,"="),1));
        error('patworks:io:JCAMPFormat','Line %d is a ##LABEL without "=".',bad);
    end
    names=upper(regexprep(extractAfter(extractBefore(labelText,"="),2),'[\s\-/_]',''));
    values=strtrim(extractAfter(labelText,"="));
    nextRows=[labelRows(2:end);numel(fileLines)+1];
    dataLabels=["XYDATA","XYPOINTS","PEAKTABLE","PEAKASSIGNMENTS"];
    unsupportedLabels=["NTUPLES","DATATABLE"];

    openBlocks={};finished={};
    for record=1:numel(labelRows)
        name=names(record);
        body=fileLines(labelRows(record)+1:nextRows(record)-1);
        body=body(body~="");
        if name=="TITLE"
            inherited="";   % nested LINK blocks may omit ##JCAMP-DX=
            if ~isempty(openBlocks),inherited=openBlocks{end}.Version;end
            openBlocks{end+1}=struct('Title',join([values(record);body],newline),'Version',inherited, ...
                'Names',strings(0,1),'Values',strings(0,1),'Kind',"",'Form',"",'Data',strings(0,1), ...
                'Unsupported',"",'Order',record); %#ok<AGROW>
            continue
        end
        if isempty(openBlocks)
            error('patworks:io:JCAMPFormat','Line %d: records must follow ##TITLE= (or the file has an extra ##END=).',labelRows(record));
        end
        block=openBlocks{end};
        if name=="END"
            finished{end+1}=block; %#ok<AGROW>
            openBlocks(end)=[];
            continue
        end
        if ismember(name,dataLabels)
            if block.Kind~=""
                error('patworks:io:JCAMPFormat','Block "%s" holds more than one data table.',block.Title);
            end
            block.Kind=name;block.Form=upper(erase(values(record)," "));block.Data=body;
        else
            if ismember(name,unsupportedLabels),block.Unsupported=name;end
            if name=="JCAMPDX",block.Version=values(record);end
            block.Names(end+1,1)=name;block.Values(end+1,1)=join([values(record);body],newline);
        end
        openBlocks{end}=block;
    end
    if ~isempty(openBlocks)
        error('patworks:io:JCAMPFormat','Block "%s" has no closing ##END=.',openBlocks{end}.Title);
    end
    position=cellfun(@(block)block.Order,finished);
    [~,position]=sort(position);finished=finished(position);

    spectra={};xAxis=[];unit="";label="";headers={};skipped=0;
    sample=struct('Title',strings(0,1),'DataType',strings(0,1),'Block',zeros(0,1), ...
        'YUnits',strings(0,1),'Encoding',strings(0,1),'Timestamp',NaT(0,1),'DateRaw',strings(0,1));
    for index=1:numel(finished)
        block=finished{index};
        if block.Unsupported~=""
            error('patworks:io:JCAMPUnsupported', ...
                'Block "%s" uses ##%s=, which readJCAMP does not support (only ##XYDATA= and ##XYPOINTS=).', ...
                block.Title,block.Unsupported);
        end
        if block.Kind==""
            continue
        end
        if startsWith(block.Kind,"PEAK")
            if peakTables=="error"
                error('patworks:io:JCAMPPeakTable', ...
                    'Block "%s" is a peak table, not a continuous spectrum. Set PeakTables="skip" to ignore peak-table blocks.', ...
                    block.Title);
            end
            skipped=skipped+1;
            continue
        end
        checkVersion(block);
        if block.Kind=="XYDATA"
            [x,y,encoding]=readXYData(block);
        else
            [x,y]=readXYPoints(block);encoding="AFFN";
        end
        [blockLabel,blockUnit]=axisUnits(header(block,"XUNITS"),header(block,"DATATYPE"));
        if isempty(spectra)
            xAxis=x;unit=blockUnit;label=blockLabel;
        elseif ~isequal(x,xAxis) || blockUnit~=unit
            error('patworks:io:AxisMismatch', ...
                'Block "%s" has a different axis from the first spectrum. Read the blocks separately and resample them onto a common axis (patworks.adaptation.XAxisInterpolator).', ...
                block.Title);
        end
        spectra{end+1,1}=y; %#ok<AGROW>
        [timestamp,dateRaw]=blockDate(block);
        sample.Title(end+1,1)=block.Title;
        sample.DataType(end+1,1)=header(block,"DATATYPE");
        sample.Block(end+1,1)=index;
        sample.YUnits(end+1,1)=header(block,"YUNITS");
        sample.Encoding(end+1,1)=encoding;
        sample.Timestamp(end+1,1)=timestamp;
        sample.DateRaw(end+1,1)=dateRaw;
        headers{end+1,1}=headerStruct(block); %#ok<AGROW>
    end
    if isempty(spectra)
        hint="";
        if skipped>0,hint=sprintf(' (%d peak-table block(s) skipped)',skipped);end
        error('patworks:io:JCAMPNoData','The file holds no ##XYDATA= or ##XYPOINTS= spectrum%s.',hint);
    end
    source=struct('Title',finished{1}.Title,'Version',finished{1}.Version, ...
        'Blocks',{headers},'SkippedPeakTables',skipped);
    metadata=struct('XAxis',xAxis,'AxisLabel',label,'AxisUnit',unit,'AxisProvided',true, ...
        'SourceMetadata',source);
    part=struct('X',vertcat(spectra{:}),'Metadata',metadata,'SampleMetadata',sample);
end

function [xAxis,y,encoding]=readXYData(block)
    if block.Form~="(X++(Y..Y))"
        error('patworks:io:JCAMPUnsupported', ...
            'Block "%s": ##XYDATA=%s is not supported; only (X++(Y..Y)).',block.Title,block.Form);
    end
    firstX=headerNumber(block,"FIRSTX",NaN);lastX=headerNumber(block,"LASTX",NaN);
    nPoints=headerNumber(block,"NPOINTS",NaN);
    xFactor=headerNumber(block,"XFACTOR",1);yFactor=headerNumber(block,"YFACTOR",1);
    if ~isfinite(firstX) || ~isfinite(lastX)
        error('patworks:io:JCAMPHeader','Block "%s": ##XYDATA= needs finite ##FIRSTX= and ##LASTX=.',block.Title);
    end
    if ~isfinite(nPoints) || nPoints<1 || fix(nPoints)~=nPoints
        error('patworks:io:JCAMPHeader','Block "%s": ##NPOINTS= must be a positive integer.',block.Title);
    end
    if ~isfinite(xFactor) || xFactor==0 || ~isfinite(yFactor) || yFactor==0
        error('patworks:io:JCAMPHeader','Block "%s": ##XFACTOR= and ##YFACTOR= must be finite and nonzero.',block.Title);
    end
    [values,lineX,linePoint,lastPoint,encoding]=decodeXYData(block);
    if numel(values)~=nPoints
        error('patworks:io:JCAMPNPoints','Block "%s": ##NPOINTS=%d but the data table holds %d values.', ...
            block.Title,nPoints,numel(values));
    end
    deltaX=(lastX-firstX)/max(nPoints-1,1);
    tolerance=abs(xFactor)+abs(deltaX)/2+1e-9*max(abs([firstX lastX]));
    actual=lineX*xFactor;expected=firstX+(linePoint-1)*deltaX;
    if abs(actual(1)-expected(1))>tolerance
        error('patworks:io:JCAMPFirstX','Block "%s": the first X value (%g) does not match ##FIRSTX=%g.', ...
            block.Title,actual(1),firstX);
    end
    finalX=actual(end)+(lastPoint-linePoint(end))*deltaX;
    if abs(finalX-lastX)>tolerance
        error('patworks:io:JCAMPLastX','Block "%s": the data end at X = %g, not at ##LASTX=%g.', ...
            block.Title,finalX,lastX);
    end
    bad=find(abs(actual-expected)>tolerance,1);
    if ~isempty(bad)
        error('patworks:io:JCAMPXCheck', ...
            'Block "%s": data line %d starts at X = %g, but point %d should be at X = %g (missing or extra values?).', ...
            block.Title,bad,actual(bad),linePoint(bad),expected(bad));
    end
    xAxis=linspace(firstX,lastX,nPoints);
    y=reshape(values,1,[])*yFactor;
end

function [values,lineX,linePoint,lastPoint,encoding]=decodeXYData(block)
    % One pass of regexp over the whole table; DUP expansion, DIF sums and
    % Y checks are vectorised over the tokens (no per-character loop).
    tableText=char(join([block.Data;""],newline));
    if isempty(tableText)
        error('patworks:io:JCAMPFormat','Block "%s": the ##XYDATA= table is empty.',block.Title);
    end
    affn='[+\-]?(?:\d+\.?\d*|\.\d+)(?:[eE][+\-]?\d+)?|\?';
    encoding="AFFN";tokenPattern=affn;
    if ~isempty(regexp(tableText,'[@%A-DF-Za-df-s]','once'))
        encoding="ASDF";tokenPattern='[@%A-Za-s]\d*(?:\.\d*)?|[+\-]?(?:\d+\.?\d*|\.\d+)|\?';
    end
    [tokens,starts]=tokenize(tableText,tokenPattern,block);
    if isempty(tokens)
        error('patworks:io:JCAMPFormat','Block "%s": the ##XYDATA= table holds no values.',block.Title);
    end
    lineOf=cumsum(tableText==newline);lineOf=lineOf(starts)'+1;
    tokens=tokens(:);
    [kind,number]=classify(tokens);
    isFirst=[true;diff(lineOf)~=0];
    if any(kind(isFirst)~=0)
        error('patworks:io:JCAMPFormat','Block "%s": every data line must start with an X value.',block.Title);
    end
    lineX=nan(numel(block.Data),1);lineX(lineOf(isFirst))=number(isFirst);
    kind=kind(~isFirst);number=number(~isFirst);yLine=lineOf(~isFirst);
    if isempty(kind)
        error('patworks:io:JCAMPFormat','Block "%s": the ##XYDATA= table holds no Y values.',block.Title);
    end

    % DUP: repeat the preceding value (or difference) COUNT-1 more times.
    isDup=kind==3;
    if any(isDup)
        at=find(isDup);previous=at-1;
        if any(previous<1) || any(isDup(max(previous,1))) || any(yLine(max(previous,1))~=yLine(at))
            error('patworks:io:JCAMPCompression','Block "%s": a DUP character must follow a value on the same line.',block.Title);
        end
        counts=number(at);
        if any(counts<1 | fix(counts)~=counts)
            error('patworks:io:JCAMPCompression','Block "%s": DUP counts must be positive integers.',block.Title);
        end
        repeats=ones(size(number));repeats(previous)=counts;keep=~isDup;
        kind=repelem(kind(keep),repeats(keep));number=repelem(number(keep),repeats(keep));
        yLine=repelem(yLine(keep),repeats(keep));
    end

    % DIF: running sums from the last absolute (SQZ/AFFN) value.
    isDif=kind==2;
    lineStart=[true;diff(yLine)~=0];
    if any(isDif & lineStart)
        error('patworks:io:JCAMPCompression','Block "%s": a data line cannot start with a DIF value.',block.Title);
    end
    isAbsolute=~isDif;group=cumsum(isAbsolute);anchor=find(isAbsolute);
    steps=zeros(size(number));steps(isDif)=number(isDif);
    total=cumsum(steps);
    y=number(anchor(group))+total-total(anchor(group));

    % Y check: after a line that ends in DIF form, the next line repeats
    % its last value first; verify and drop it.
    firstIndex=find(lineStart);lastIndex=[firstIndex(2:end)-1;numel(y)];
    checked=[false;isDif(lastIndex(1:end-1))];
    previousValue=[NaN;y(lastIndex(1:end-1))];
    repeated=y(firstIndex);
    mismatch=checked & ~(abs(repeated-previousValue)<=1e-9*max(1,abs(previousValue)) | ...
        isnan(repeated) & isnan(previousValue));
    if any(mismatch)
        bad=find(mismatch,1);
        error('patworks:io:JCAMPYCheck', ...
            'Block "%s": the Y check value on data line %d (%g) differs from the last value of the line before (%g).', ...
            block.Title,yLine(firstIndex(bad)),repeated(bad),previousValue(bad));
    end
    kept=true(size(y));kept(firstIndex(checked))=false;
    keptBefore=cumsum(kept)-kept;
    linePoint=keptBefore(firstIndex)+1-checked;
    lastPoint=linePoint(end)+lastIndex(end)-firstIndex(end);
    lineX=lineX(yLine(firstIndex));
    values=y(kept);
end

function [xAxis,y]=readXYPoints(block)
    if block.Form~="(XY..XY)"
        error('patworks:io:JCAMPUnsupported', ...
            'Block "%s": ##XYPOINTS=%s is not supported; only (XY..XY).',block.Title,block.Form);
    end
    xFactor=headerNumber(block,"XFACTOR",1);yFactor=headerNumber(block,"YFACTOR",1);
    if ~isfinite(xFactor) || xFactor==0 || ~isfinite(yFactor) || yFactor==0
        error('patworks:io:JCAMPHeader','Block "%s": ##XFACTOR= and ##YFACTOR= must be finite and nonzero.',block.Title);
    end
    tableText=char(join([block.Data;""],newline));
    tokens=tokenize(tableText,'[+\-]?(?:\d+\.?\d*|\.\d+)(?:[eE][+\-]?\d+)?|\?',block);
    if isempty(tokens) || mod(numel(tokens),2)~=0
        error('patworks:io:JCAMPFormat','Block "%s": ##XYPOINTS= needs complete X,Y pairs.',block.Title);
    end
    values=str2double(tokens);
    xAxis=reshape(values(1:2:end),1,[])*xFactor;y=reshape(values(2:2:end),1,[])*yFactor;
    if any(~isfinite(xAxis))
        error('patworks:io:JCAMPFormat','Block "%s": every X value of ##XYPOINTS= must be finite.',block.Title);
    end
    nPoints=headerNumber(block,"NPOINTS",numel(xAxis));
    if nPoints~=numel(xAxis)
        error('patworks:io:JCAMPNPoints','Block "%s": ##NPOINTS=%g but the table holds %d points.', ...
            block.Title,nPoints,numel(xAxis));
    end
    tolerance=abs(xFactor)+1e-9*max(abs(xAxis));
    firstX=headerNumber(block,"FIRSTX",xAxis(1));lastX=headerNumber(block,"LASTX",xAxis(end));
    if abs(firstX-xAxis(1))>tolerance
        error('patworks:io:JCAMPFirstX','Block "%s": the first X value (%g) does not match ##FIRSTX=%g.', ...
            block.Title,xAxis(1),firstX);
    end
    if abs(lastX-xAxis(end))>tolerance
        error('patworks:io:JCAMPLastX','Block "%s": the last X value (%g) does not match ##LASTX=%g.', ...
            block.Title,xAxis(end),lastX);
    end
end

function [tokens,starts]=tokenize(tableText,tokenPattern,block)
    [tokens,starts]=regexp(tableText,tokenPattern,'match','start');
    rest=regexprep(tableText,tokenPattern,' ');
    junk=setdiff(unique(rest),[' ',char(9),',',';',newline]);
    if ~isempty(junk)
        error('patworks:io:JCAMPFormat','Block "%s": unexpected characters in the data table: %s', ...
            block.Title,junk);
    end
    tokens=string(tokens);
end

function [kind,number]=classify(tokens)
    % kind: 0 number (AFFN/PAC), 1 SQZ, 2 DIF, 3 DUP, 4 missing ("?").
    kindOf=zeros(1,128);digitOf=zeros(1,128);
    kindOf(double('@ABCDEFGHIabcdefghi'))=1;
    digitOf(double('@ABCDEFGHI'))=0:9;digitOf(double('abcdefghi'))=-(1:9);
    kindOf(double('%JKLMNOPQRjklmnopqr'))=2;
    digitOf(double('%JKLMNOPQR'))=0:9;digitOf(double('jklmnopqr'))=-(1:9);
    kindOf(double('STUVWXYZs'))=3;digitOf(double('STUVWXYZs'))=1:9;
    kindOf(double('?'))=4;
    leading=double(char(extractBefore(tokens,2)));
    leading=reshape(leading(:,1),[],1);
    kind=reshape(kindOf(leading),[],1);
    number=str2double(tokens);number=reshape(number,[],1);
    coded=kind==1 | kind==2 | kind==3;
    if any(coded)
        digit=reshape(digitOf(leading(coded)),[],1);
        magnitude=str2double(string(abs(digit))+extractAfter(tokens(coded),1));
        number(coded)=(1-2*(digit<0)).*reshape(magnitude,[],1);
    end
    number(kind==4)=NaN;
end

function checkVersion(block)
    versionNumber=str2double(regexp(char(block.Version),'^\s*\d+(\.\d*)?','match','once'));
    if isnan(versionNumber)
        error('patworks:io:JCAMPHeader','Block "%s" has no ##JCAMP-DX= version record.',block.Title);
    end
    if versionNumber<4 || versionNumber>=6
        error('patworks:io:JCAMPVersion','Block "%s": JCAMP-DX %s is not supported (4.24 and 5.x are).', ...
            block.Title,block.Version);
    end
end

function value=header(block,name)
    value=block.Values(find(block.Names==name,1));
    if isempty(value),value="";end
end

function value=headerNumber(block,name,default)
    valueText=header(block,name);value=default;
    if valueText~=""
        value=str2double(valueText);
        if isnan(value)
            error('patworks:io:JCAMPHeader','Block "%s": ##%s=%s is not a number.',block.Title,name,valueText);
        end
    end
end

function value=headerStruct(block)
    names=matlab.lang.makeUniqueStrings(matlab.lang.makeValidName(cellstr(["Title";block.Names])));
    value=cell2struct(cellstr(["" + block.Title;block.Values]),names,1);
end

function [timestamp,raw]=blockDate(block)
    % ##LONGDATE= (5.x, yyyy/mm/dd [hh:mm:ss]) gives a timestamp; ##DATE=
    % and ##TIME= (4.24, two-digit years) are kept as text only.
    timestamp=NaT;raw=header(block,"LONGDATE");
    if raw==""
        raw=strtrim(header(block,"DATE")+" "+header(block,"TIME"));
        return
    end
    parts=sscanf(regexprep(char(raw),'[^\d]',' '),'%d')';
    if numel(parts)<3 || parts(1)<1000,return;end
    parts(end+1:6)=0;
    if parts(2)<1 || parts(2)>12 || parts(3)<1 || parts(3)>31 || parts(4)>23 || parts(5)>59 || parts(6)>60,return;end
    timestamp=datetime(parts(1),parts(2),parts(3),parts(4),parts(5),parts(6));
end

function [label,unit]=axisUnits(units,dataType)
    switch upper(erase(units," "))
        case "1/CM"
            label="Wavenumber";unit="cm^-1";
            if contains(upper(dataType),"RAMAN"),label="Raman shift";end
        case {"NANOMETERS","NM"},label="Wavelength";unit="nm";
        case {"MICROMETERS","MICRONS","UM"},label="Wavelength";unit="um";
        case "SECONDS",label="Time";unit="s";
        case "MINUTES",label="Time";unit="min";
        case "HZ",label="Frequency";unit="Hz";
        case "PPM",label="Shift";unit="ppm";
        case "M/Z",label="Mass";unit="m/z";
        case {"","ARBITRARYUNITS"},label="Coordinate";unit="";
        otherwise,label="X";unit=strtrim(units);
    end
end
