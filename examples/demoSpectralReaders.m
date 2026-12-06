function result=demoSpectralReaders(options)
    %demoSpectralReaders - Import generated JCAMP-DX, SPC and OPUS files natively
    %   RESULT = demoSpectralReaders writes three small file layouts (a
    %   compressed JCAMP-DX compound file, SPC and OPUS) and imports them
    %   through patworks.io.importSpectra. The figure shows spectra, time
    %   sorting, named OPUS blocks and file provenance.
    %   The writers are self-contained; installed toolboxes need no tests,
    %   instrument files or PLS_Toolbox to run this demonstration.
    %
    %   RESULT = demoSpectralReaders(Visible="off") hides the figure. The
    %   example checks generated signal/axis oracles, canonical physical
    %   units, row identities, timestamps and native source fingerprints.
    %   Exact generated files and their private temporary folder are removed
    %   before return. Caller RNG, folder, path and current figure survive.
    %
    %   Demos pause between steps interactively and narrate in batch.
    %   Set PauseBetweenSteps=false to skip narration and pauses.
    %   See also patworks.io.importSpectra, patworks.io.readSPC,
    %       patworks.io.readOPUS, patworks.io.readJCAMP
    arguments
        options.Visible {mustBeTextScalar,mustBeMember(options.Visible,["on","off"])}=demoSupport.defaultVisibility()
        options.PauseBetweenSteps = demoSupport.defaultStepMode()
    end
    demoSupport.reviewStep(options.PauseBetweenSteps,1,"Import generated JCAMP-DX, SPC and OPUS files natively", ...
        "The subfiles were written in acquisition order with deliberately unsorted timestamps. Predict which original subfile should appear first after sorting.");
    originalPath=path;originalFolder=pwd;originalStream=RandStream.getGlobalStream;
    originalState=originalStream.State;originalFigure=get(groot,'CurrentFigure');
    originalAxes=[];
    if isgraphics(originalFigure,'figure'),originalAxes=get(originalFigure,'CurrentAxes');end
    folder=string(tempname);mkdir(folder);
    files=fullfile(folder,["raman.jdx","acquisition.spc","measurement.0"]);
    cleanup=onCleanup(@()finishDemo(files,folder,originalPath,originalFolder, ...
        originalStream,originalState,originalFigure,originalAxes)); %#ok<NASGU>
    stream=RandStream('mt19937ar','Seed',1715);
    coordinate=400:20:1660;n=6;p=numel(coordinate);
    firstPeak=exp(-((coordinate-840)/100).^2);
    secondPeak=.75*exp(-((coordinate-1270)/150).^2);
    concentrations=[linspace(.65,1.15,n)',linspace(1.1,.7,n)'];
    % @demo 1
    truth=double(single(concentrations*[firstPeak;secondPeak]+.04+.001*randn(stream,n,p)));
    modifiedTruth=double(single(.92*truth(1,:)+.035));
    offsets=[90;0;150;30;120;60];timeOrder=[2;4;6;1;5;3];
    writeJCAMP(files(1),truth,coordinate);
    writeSPC(files(2),truth,coordinate,offsets);
    writeOPUS(files(3),truth(1,:),modifiedTruth,coordinate);
    % @end
    demoSupport.observe(options.PauseBetweenSteps, ...
        table((1:n).',offsets,VariableNames=["OriginalSubfile","TimestampOffset_s"]));
    demoSupport.reviewStep(options.PauseBetweenSteps,2,"Inspect decoded data and file provenance", ...
        "Check spectra, axes, sample order, and import records before numerical modeling.");
    % @demo 2
    raman=patworks.io.importSpectra(files(1),Engine="native");
    spc=patworks.io.importSpectra(files(2),Engine="native",SortByTime=true);
    opus=patworks.io.importSpectra(files(3),Engine="native");
    originalOPUS=patworks.io.importSpectra(files(3),Engine="native",Block="a");
    imports={raman,spc,opus};
    errors=[max(abs(raman.X-truth),[],'all'),max(abs(spc.X-truth(timeOrder,:)),[],'all'), ...
        max(abs(originalOPUS.X-truth(1,:))),max(abs(opus.X-modifiedTruth))];
    % @end
    axisErrors=cellfun(@(value)max(abs(value.Metadata.XAxis-coordinate)),imports);
    unitsOK=all(cellfun(@(value)value.Metadata.XAxisUnits=="cm^-1",imports));
    schema=fit(patworks.io.FeatureSchema(),spc.X,Metadata=spc.Metadata);
    baseTime=datetime(2026,11,15,9,37,0);
    actualOffsets=seconds(spc.SampleMetadata.Timestamp-baseTime);
    identityOK=isequal(spc.Rows,timeOrder) && ...
        isequal(spc.SampleMetadata.RowInFile,timeOrder) && ...
        isequal(spc.SampleMetadata.SubfileIndex,100+timeOrder) && ...
        isequal(spc.Metadata.SampleIDs,spc.SampleMetadata.SpectrumID);
    palette=patworks.plotting.internal.colorMap('tab10');
    % Imported matrices become SpectralData so the spectra panels label themselves.
    ramanData=patworks.SpectralData(raman.X,Axis=raman.Metadata.XAxis,AxisName="Raman shift", ...
        AxisUnits="cm⁻¹",Y=concentrations(:,1),ResponseNames="Band 1 level",SampleID=raman.Metadata.SampleIDs);
    opusData=patworks.SpectralData([originalOPUS.X;opus.X],Axis=opus.Metadata.XAxis,AxisName="Wavenumber", ...
        AxisUnits="cm⁻¹",SampleID=["Block ""a""";"Automatic: ""a_2"""]);
    fig=demoSupport.newFigure('Native spectral readers: files, identities and provenance',Visible=options.Visible);
    set(fig,'Units','pixels','Position',[50 50 1400 850],'DefaultAxesFontSize',11);
    layout=tiledlayout(fig,2,2,'TileSpacing','compact','Padding','compact');
    patworks.plot.spectra(ramanData,ColorBy="Band 1 level",YLabel="Intensity",Parent=nexttile(layout), ...
        Title="JCAMP-DX: six spectra in one compound (LINK) file", ...
        Subtitle="Compressed DIF/DUP tables with Y checks decode to the written values");
    ax=nexttile(layout);hold(ax,'on');
    patworks.plotting.internal.styleAxes(ax);
    scatter(ax,actualOffsets,(1:n)',65,palette(1,:),'filled');
    plot(ax,actualOffsets,(1:n)','Color',palette(8,:),'LineWidth',.8);
    for row=1:n
        text(ax,actualOffsets(row)+3,row,sprintf('input row %d',spc.Rows(row)), ...
            'FontSize',10,'VerticalAlignment','middle');
    end
    xlim(ax,[-8 195]);ylim(ax,[.5 n+.5]);yticks(ax,1:n);
    xlabel(ax,'Elapsed from file timestamp (s)');ylabel(ax,'Returned row');
    [~,detail]=title(ax,'SPC: SortByTime keeps spectra and identities together', ...
        "FileTimestamp: "+string(baseTime,'yyyy-MM-dd HH:mm:ss'));
    detail.Color=[.38 .38 .38];detail.FontWeight='normal';ax.TitleHorizontalAlignment='left';
    patworks.plot.spectra(opusData,ColorBy="SampleID",YLabel="Signal",Parent=nexttile(layout), ...
        Title="OPUS: explicitly choose original or modified block",Subtitle="Same file, two result blocks");
    ax=nexttile(layout);axis(ax,'off');
    hashes=strings(1,numel(imports));
    for index=1:numel(imports),hashes(index)=imports{index}.Source.SHA256;end
    lines=["Native importSpectra: JCAMP-DX | SPC | OPUS"; ...
        "Physical units: cm^-1 (canonical XAxisUnits)"; ...
        "SPC original Rows: [2 4 6 1 5 3]"; ...
        "OPUS time: "+string(opus.SampleMetadata.Timestamp,'yyyy-MM-dd HH:mm:ss'); ...
        "";"SHA256 fingerprints (first 16 characters):"; ...
        "  JCAMP  "+extractBefore(hashes(1),17); ...
        "  SPC    "+extractBefore(hashes(2),17); ...
        "  OPUS   "+extractBefore(hashes(3),17); ...
        "";"Generated inputs are removed before return."; ...
        "No vendor package or instrument data is used."];
    text(ax,.01,.97,join(lines,newline),'Units','normalized','VerticalAlignment','top', ...
        'Interpreter','none','FontName','Consolas','FontSize',10.5);
    title(ax,'Metadata makes the imported matrix traceable');
    removeInputs(files,folder);
    metrics=struct('FormatsRead',3,'RowsPerFormat',[size(raman.X,1),size(spc.X,1),size(opus.X,1)], ...
        'NativeEngines',all(cellfun(@(value)value.Source.Engine=="native",imports)), ...
        'VendorDependencyUsed',false,'SignalMaxAbsError',max(errors),'AxisMaxAbsError',max(axisErrors), ...
        'SampleIDsUnique',all(cellfun(@(value)numel(unique(value.Metadata.SampleIDs))==size(value.X,1),imports)), ...
        'PhysicalUnitsPreserved',unitsOK,'CanonicalUnitsReachFeatureSchema',schema.Schema.XAxisUnits=="cm^-1", ...
        'SHA256Lengths',strlength(hashes),'SPCOriginalRows',spc.Rows, ...
        'SPCTemporalOffsetMaxError',max(abs(actualOffsets-offsets(timeOrder))), ...
        'SPCSortedIdentityPreserved',identityOK,'OPUSTimestampAvailable',~isnat(opus.SampleMetadata.Timestamp), ...
        'OPUSSelectedBlock',opus.SampleMetadata.Block,'OPUSOriginalBlock',originalOPUS.SampleMetadata.Block, ...
        'GeneratedInputsRemoved',~any(isfile(files)) && ~isfolder(folder));
    note=['The same generated signal is encoded in three independent layouts to check native import behavior. ', ...
        'SPC time sorting preserves original row identity; OPUS defaults to the last eligible result block. ', ...
        'Canonical units and SHA256 fingerprints accompany each matrix. ', ...
        'This demonstrates file handling, not comparability of different instruments or validation of every firmware variant.'];
    result=demoSupport.result(mfilename,fig,metrics,note);
    result.TemporaryFolder=folder;result.TemporaryFiles=files;
    if demoSupport.showSteps(options.PauseBetweenSteps)
        disp(result.Metrics);
    end
end
function writeJCAMP(file,X,coordinate)
    % A LINK file with one block per spectrum. Each data line holds ten
    % points: the first in SQZ form (on later lines it repeats the last
    % value of the line before, the Y check), the rest as DIF differences
    % with DUP for repeats; a final line repeats the last value.
    yFactor=1e-8;p=size(X,2);
    starts=1:9:p-1;stops=min(starts+9,p);
    records=["##TITLE=Generated PATworks Raman series";"##JCAMP-DX=5.01"; ...
        "##DATA TYPE=LINK";"##BLOCKS="+size(X,1)];
    for row=1:size(X,1)
        counts=round(X(row,:)/yFactor);
        data=strings(numel(starts)+1,1);
        for chunk=1:numel(starts)
            span=starts(chunk):stops(chunk);
            data(chunk)=compose("%d",coordinate(span(1)))+asdf(counts(span(1)),"@ABCDEFGHI","abcdefghi")+ ...
                withDup(asdf(diff(counts(span)),"%JKLMNOPQR","jklmnopqr"));
        end
        data(end)=compose("%d",coordinate(p))+asdf(counts(p),"@ABCDEFGHI","abcdefghi");
        records=[records;"##TITLE=Raman spectrum "+row;"##JCAMP-DX=5.01"; ...
            "##DATA TYPE=RAMAN SPECTRUM";"##BLOCK_ID="+row;"##XUNITS=1/CM"; ...
            "##YUNITS=ARBITRARY UNITS";"##XFACTOR=1";"##YFACTOR=1E-8"; ...
            "##FIRSTX="+coordinate(1);"##LASTX="+coordinate(p);"##NPOINTS="+p; ...
            "##XYDATA=(X++(Y..Y))";data;"##END="]; %#ok<AGROW>
    end
    writeBytes(file,uint8(char(join([records;"##END=";""],newline)))');
end
function tokens=asdf(values,positive,negative)
    % SQZ/DIF form: the leading digit becomes a letter that carries the sign.
    positive=char(positive);negative=char(negative);
    magnitudes=compose("%d",abs(values(:)));
    leading=double(char(extractBefore(magnitudes,2)))-double('0');
    letters=reshape(positive(leading+1),[],1);
    isNegative=values(:)<0;
    letters(isNegative)=negative(leading(isNegative));
    tokens=string(letters)+extractAfter(magnitudes,1);
end
function joined=withDup(tokens)
    % DUP: a run of N equal tokens is written once followed by N in DUP form.
    joined="";
    if isempty(tokens),return;end
    runStart=[true;tokens(2:end)~=tokens(1:end-1)];
    runLength=diff([find(runStart);numel(tokens)+1]);
    counts=compose("%d",runLength);
    dup='STUVWXYZs';
    marks=string(reshape(dup(double(char(extractBefore(counts,2)))-double('0')),[],1))+extractAfter(counts,1);
    marks(runLength==1)="";
    joined=join(tokens(runStart)+marks,"");
end
function writeSPC(file,X,coordinate,offsets)
    header=zeros(512,1,'uint8');header=put(header,0,uint8([4 75 0]));
    header=put(header,3,int8(-128));header=put(header,4,uint32(size(X,2)));
    header=put(header,8,double(coordinate(1)));header=put(header,16,double(coordinate(end)));
    header=put(header,24,uint32(size(X,1)));header=put(header,28,uint8([13 0 4]));
    header=put(header,32,uint32(2026*2^20+11*2^16+15*2^11+9*2^6+37));
    header=put(header,88,uint8('Generated PATworks SPC demonstration'));
    chunks=cell(2*size(X,1)+1,1);chunks{1}=header;
    for row=1:size(X,1)
        sub=zeros(32,1,'uint8');sub=put(sub,1,int8(-128));sub=put(sub,2,uint16(100+row));
        sub=put(sub,4,single(offsets(row)));sub=put(sub,20,uint32(8));
        chunks{2*row}=sub;chunks{2*row+1}=littleEndian(single(X(row,:)));
    end
    writeBytes(file,vertcat(chunks{:}));
end
function writeOPUS(file,original,modified,coordinate)
    % Two ordinary data/status pairs, with no dependence on reader internals.
    values={original,modified};directory=zeros(48,1,'uint8');payload=uint8([]);
    for block=1:2
        originalFlag=uint32(0);if block==1,originalFlag=uint32(2^30);end
        type=uint32(3+4*3+1024*4)+originalFlag;
        params=[parameter('NPT',int32(numel(coordinate)));parameter('DPF',int32(1)); ...
            parameter('CSF',double(1));parameter('FXV',double(coordinate(1))); ...
            parameter('LXV',double(coordinate(end)));parameter('DXU',"WN"); ...
            parameter('DAT',"15/11/2026");parameter('TIM',"09:40:12.000 (GMT+1)"); ...
            uint8([double('END') 0 0 0 0 0]')];
        chunks={littleEndian(single(values{block})),params};types=[type type+uint32(16)];
        for local=1:2
            entry=2*(block-1)+local;offset=24+48+numel(payload);
            directory=put(directory,12*(entry-1),[types(local),uint32(numel(chunks{local})/4),uint32(offset)]);
            payload=[payload;chunks{local}]; %#ok<AGROW>
        end
    end
    header=zeros(24,1,'uint8');header=put(header,0,uint8([10 10 254 254]));
    header=put(header,4,double(920622));header=put(header,12,uint32([24 4 4]));
    writeBytes(file,[header;directory;payload]);
end
function bytes=parameter(name,value)
    if isa(value,'int32'),type=0;data=littleEndian(value);
    elseif isnumeric(value),type=1;data=littleEndian(double(value));
    else
        type=2;data=[uint8(char(value))';uint8(0)];
        data(end+1:4*ceil(numel(data)/4))=0;
    end
    bytes=[uint8([double(name) 0]');littleEndian(uint16([type numel(data)/2]));data];
end
function bytes=put(bytes,offset,value)
    value=littleEndian(value);bytes(offset+(1:numel(value)))=value;
end
function bytes=littleEndian(value)
    [~,~,endian]=computer;if endian=='B',value=swapbytes(value);end
    bytes=reshape(typecast(value(:),'uint8'),[],1);
end
function writeBytes(file,bytes)
    fid=fopen(file,'wb');
    if fid<0,error('patworks:demo:FileWrite','Cannot create a generated reader-demo input.');end
    cleanup=onCleanup(@()fclose(fid)); %#ok<NASGU>
    written=fwrite(fid,bytes,'uint8');
    if written~=numel(bytes),error('patworks:demo:FileWrite','A generated reader-demo input was not written completely.');end
end
function removeInputs(files,folder)
    for file=files
        if isfile(file),delete(file);end
    end
    if isfolder(folder),rmdir(folder);end
end
function finishDemo(files,folder,oldPath,oldFolder,stream,state,oldFigure,oldAxes)
    removeInputs(files,folder);
    stream.State=state;RandStream.setGlobalStream(stream);
    if ~strcmp(path,oldPath),path(oldPath);end
    if ~strcmp(pwd,oldFolder),cd(oldFolder);end
    if isempty(oldFigure),set(groot,'CurrentFigure',[]);
    elseif isgraphics(oldFigure,'figure')
        set(groot,'CurrentFigure',oldFigure);
        if isgraphics(oldAxes,'axes'),set(oldFigure,'CurrentAxes',oldAxes);end
    end
end
