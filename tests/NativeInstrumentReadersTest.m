classdef NativeInstrumentReadersTest < matlab.unittest.TestCase
    %NativeInstrumentReadersTest - Independent binary-layout reader checks
    properties
        Folder
    end
    methods (TestMethodSetup)
        function createFolder(testCase)
            fixture=testCase.applyFixture(matlab.unittest.fixtures.TemporaryFolderFixture);
            testCase.Folder=string(fixture.Folder);
        end
    end
    methods (Test)
        function spcFloatAndProvenance(testCase)
            file=fullfile(testCase.Folder,'float.spc');
            spcFixture(file,single([1 -2 3.5 9]),Axis=[4000 3000 2000 1000]);
            result=patworks.io.readSPC(char(file));
            testCase.verifyEqual(result.X,[1 -2 3.5 9]);
            testCase.verifyEqual(result.Metadata.XAxis,[4000 3000 2000 1000]);
            testCase.verifyEqual(result.Metadata.AxisUnit,"cm^-1");
            testCase.verifyEqual(result.SampleMetadata.Timestamp,datetime(2026,11,15,9,37,0));
            testCase.verifyEqual(result.Source.Engine,"native");
            testCase.verifyEqual(strlength(result.Source.SHA256),64);
            testCase.verifyEqual(result.Source.SHA256,patworks.internal.handoffFileHash(file));
            testCase.verifyEqual(result.Rows,1);testCase.verifyEqual(result.Columns,1:4);
            testCase.verifyEqual(result.Metadata.SourceMetadata{1}.Comment,"independent SPC fixture");
        end
        function spcFixed32HonorsZeroSubExponent(testCase)
            file=fullfile(testCase.Folder,'scaled.spc');
            values=int32([2^30 -2^30 0 2^29;2^29 2^30 -2^29 0]);
            spcFixture(file,values,Exponent=[0 20],MainExponent=17);
            result=patworks.io.readSPC(file);
            testCase.verifyEqual(result.X,double(values).*[2^-32;2^-12]);
            testCase.verifyEqual(result.SampleMetadata.SubfileIndex,[7;8]);
            testCase.verifyEqual(result.SampleMetadata.Z,[0;2.5]);
            testCase.verifyEqual(result.SampleMetadata.Scans,[4;5]);
        end
        function spcMultifileUsesOnlyItsLocalExponentForPointFormat(testCase)
            file=fullfile(testCase.Folder,'mixed.spc');
            floatValues=single([1.5 -.25 0 4]);
            raw=[int32([2^30 -2^30 0 2^29]);reshape(typecast(floatValues,'int32'),1,[]); ...
                int32([2^28 0 -2^29 2^30])];
            spcFixture(file,raw,MainExponent=-128,Exponent=[0 -128 2]);
            result=patworks.io.readSPC(file);
            expected=[.25 -.25 0 .125;double(floatValues);.25 0 -.5 1];
            testCase.verifyEqual(result.X,expected);
            testCase.verifyEqual([result.Metadata.SourceMetadata{1}.Subfiles.Exponent],[0 -128 2]);
            raw16=int16([16384 -8192 0 4096;4096 0 -8192 16384]);
            spcFixture(file,raw16,MainExponent=-128,Exponent=[0 1]);
            result=patworks.io.readSPC(file);
            testCase.verifyEqual(result.X,[.25 -.125 0 .0625;.125 0 -.25 .5]);
        end
        function spcSingleIgnoresSubfileExponentAndTcgramIsTechniqueFlag(testCase)
            file=fullfile(testCase.Folder,'technique.spc');
            spcFixture(file,single([1.5 -.25 0 4]));
            mutate(file,0,uint8(2));mutate(file,2,uint8(5));mutate(file,513,uint8(0));
            result=patworks.io.readSPC(file);
            testCase.verifyEqual(result.X,[1.5 -.25 0 4]);
            testCase.verifyEqual(result.Metadata.SourceMetadata{1}.Flags,uint8(2));
            testCase.verifyEqual(result.Metadata.SourceMetadata{1}.ExperimentType,uint8(5));
        end
        function spcFixed16AndCommonExplicitAxis(testCase)
            file=fullfile(testCase.Folder,'integer16.spc');
            values=int16([16384 -8192 2048 0;1 2 3 4]);
            spcFixture(file,values,Exponent=[8 0],Axis=[100 101 110 140],Explicit=true);
            result=patworks.io.readSPC(file);
            testCase.verifyEqual(result.X,double(values).*[2^-8;2^-16]);
            testCase.verifyEqual(result.Metadata.XAxis,[100 101 110 140]);
        end
        function spcIndependentAxesAcceptedOnlyWhenIdentical(testCase)
            file=fullfile(testCase.Folder,'xyxy.spc');
            spcFixture(file,single([1:4;5:8]),Axis=[4 3 1 0],PerSubAxis=true);
            result=patworks.io.readSPC(file);
            testCase.verifyEqual(result.X,[1:4;5:8]);
            testCase.verifyEqual(result.Metadata.XAxis,[4 3 1 0]);
            spcFixture(file,single([1:4;5:8]),Axis=[4 3 1 0;4 3 2 0],PerSubAxis=true);
            testCase.verifyError(@()patworks.io.readSPC(file),'patworks:io:AxisMismatch');
        end
        function spcStacksFilesAndRejectsAxisMismatch(testCase)
            first=fullfile(testCase.Folder,'a.spc');second=fullfile(testCase.Folder,'b.spc');
            spcFixture(first,single(1:4));spcFixture(second,single(5:8));
            result=patworks.io.readSPC([first second]);
            testCase.verifyEqual(result.X,[1:4;5:8]);
            testCase.verifyEqual(numel(unique(result.Metadata.SampleIDs)),2);
            testCase.verifyEqual(numel(result.Source),2);
            spcFixture(second,single(5:8),Axis=[2 3 4 5]);
            testCase.verifyError(@()patworks.io.readSPC([first second]),'patworks:io:AxisMismatch');
        end
        function spcRejectsUnsupportedAndTruncatedHeaders(testCase)
            file=fullfile(testCase.Folder,'bad.spc');spcFixture(file,single(1:4));
            mutate(file,1,uint8(77));
            testCase.verifyError(@()patworks.io.readSPC(file),'patworks:io:SPCVersion');
            writeBytes(file,zeros(100,1,'uint8'));
            testCase.verifyError(@()patworks.io.readSPC(file),'patworks:io:TruncatedFile');
            spcFixture(file,single(1:4));mutate(file,4,typecast(uint32(2^31),'uint8'));
            testCase.verifyError(@()patworks.io.readSPC(file),'patworks:io:TruncatedFile');
        end
        function spcTruncatedDataAndBudgetFailBeforeAllocation(testCase)
            file=fullfile(testCase.Folder,'short.spc');spcFixture(file,single(1:4));
            bytes=readBytes(file);writeBytes(file,bytes(1:end-1));
            testCase.verifyError(@()patworks.io.readSPC(file),'patworks:io:TruncatedFile');
            spcFixture(file,single(1:4));
            testCase.verifyError(@()patworks.io.readSPC(file,MaxBytes=100),'patworks:io:MemoryBudget');
            testCase.verifyError(@()patworks.io.readSPC([file file],MaxBytes=600),'patworks:io:MemoryBudget');
        end
        function spcInvalidTimestampIsMissingNotNormalized(testCase)
            file=fullfile(testCase.Folder,'date.spc');spcFixture(file,single(1:4));
            packed=uint32(2026*2^20+2*2^16+31*2^11);mutate(file,32,typecast(packed,'uint8'));
            result=patworks.io.readSPC(file);
            testCase.verifyTrue(isnat(result.SampleMetadata.Timestamp));
        end
        function spcResolvesSecondAndMinuteOffsets(testCase)
            file=fullfile(testCase.Folder,'offset.spc');base=datetime(2026,11,15,9,37,0);
            spcFixture(file,single([1:4;5:8]),Z=[3 90],ZUnit=4);
            result=patworks.io.readSPC(file);
            testCase.verifyEqual(result.SampleMetadata.FileTimestamp,repmat(base,2,1));
            testCase.verifyEqual(result.SampleMetadata.Timestamp,base+seconds([3;90]));
            testCase.verifyEqual(result.SampleMetadata.ZOffsetSeconds,[3;90]);
            testCase.verifyEqual(result.SampleMetadata.TimestampStatus,["resolved";"resolved"]);
            spcFixture(file,single([1:4;5:8]),Z=[.5 2],ZUnit=5);
            result=patworks.io.readSPC(file);
            testCase.verifyEqual(result.SampleMetadata.Timestamp,base+seconds([30;120]));
            for entry=[11 23 24 25 30]
                scale=[86400 1e-3 1e-6 1e-9 3600];codes=[11 23 24 25 30];
                spcFixture(file,single(1:4),Z=2,ZUnit=entry);
                result=patworks.io.readSPC(file);
                testCase.verifyEqual(result.SampleMetadata.ZOffsetSeconds,2*scale(codes==entry));
            end
        end
        function spcNonTemporalZDoesNotInventRowTime(testCase)
            file=fullfile(testCase.Folder,'temperature.spc');base=datetime(2026,11,15,9,37,0);
            spcFixture(file,single([1:4;5:8]),Z=[20 30],ZUnit=20);
            result=patworks.io.readSPC(file);
            testCase.verifyEqual(result.SampleMetadata.FileTimestamp,repmat(base,2,1));
            testCase.verifyTrue(all(isnat(result.SampleMetadata.Timestamp)));
            testCase.verifyTrue(all(isnan(result.SampleMetadata.ZOffsetSeconds)));
            testCase.verifyEqual(result.SampleMetadata.TimestampStatus,repmat("non-temporal-or-unknown-z-unit",2,1));
            testCase.verifyEqual(result.SampleMetadata.Z,[20;30]);
        end
        function spcTimeSortPreservesEveryRowIdentity(testCase)
            file=fullfile(testCase.Folder,'unsorted.spc');missing=fullfile(testCase.Folder,'unknown.spc');
            spcFixture(file,single([1:4;5:8;9:12]),Z=[10 0 5],ZUnit=4);
            spcFixture(missing,single([20:23;30:33]),Z=[8 9],ZUnit=0);
            literal=patworks.io.readSPC([file missing]);
            sorted=patworks.io.readSPC([file missing],SortByTime=true);order=[2;3;1;4;5];
            testCase.verifyEqual(literal.Rows,(1:5)');
            testCase.verifyEqual(sorted.Rows,order);
            testCase.verifyEqual(sorted.X,literal.X(order,:));
            testCase.verifyEqual(sorted.Metadata.SampleIDs,literal.Metadata.SampleIDs(order));
            for field=string(fieldnames(literal.SampleMetadata))'
                values=literal.SampleMetadata.(field);
                testCase.verifyEqual(sorted.SampleMetadata.(field),values(order,:));
            end
            testCase.verifyEqual(sorted.Metadata.SortByTime,true);
        end
        function opusAbsorbancePriorityAndParameters(testCase)
            file=fullfile(testCase.Folder,'sample.0');
            opusFixture(file,[opusBlock(1,1,[8 9 10 11]),opusBlock(4,3,[1 2 3 4],Scale=2)]);
            result=patworks.io.readOPUS(file);
            testCase.verifyEqual(result.X,[2 4 6 8]);
            testCase.verifyEqual(result.Metadata.XAxis,[4000 3000 2000 1000]);
            testCase.verifyEqual(result.SampleMetadata.Block,"a");
            testCase.verifyEqual(result.SampleMetadata.Timestamp,datetime(2026,11,15,9,37,42));
            testCase.verifyEqual(result.Metadata.Parameters{1}.CSF,2);
            testCase.verifyEqual(result.Metadata.Parameters{1}.DXU,"WN");
            testCase.verifyEqual(result.Metadata.AvailableBlocks{1},["scsm" "a"]);
            testCase.verifyEqual(result.Source.Engine,"native");
            testCase.verifyEqual(strlength(result.Source.SHA256),64);
        end
        function opusExplicitRepeatNamesAndOriginalOrdering(testCase)
            file=fullfile(testCase.Folder,'repeat.0');
            opusFixture(file,[opusBlock(4,3,5:8,Modified=true),opusBlock(4,3,1:4)]);
            original=patworks.io.readOPUS(file,Block="a");
            modified=patworks.io.readOPUS(file,Block="a_2");
            automatic=patworks.io.readOPUS(file);
            testCase.verifyEqual(original.X,1:4);testCase.verifyEqual(modified.X,5:8);
            testCase.verifyEqual(automatic.X,modified.X);
            testCase.verifyEqual(automatic.Metadata.AvailableBlocks{1},["a" "a_2"]);
            testCase.verifyEqual(modified.Metadata.Blocks{1}(2).IsModified,true);
        end
        function opusSingleChannelSelectionIsExplicit(testCase)
            file=fullfile(testCase.Folder,'channel.0');
            opusFixture(file,[opusBlock(1,1,1:4),opusBlock(1,2,5:8)]);
            sample=patworks.io.readOPUS(file,SingleChannel="sample");
            reference=patworks.io.readOPUS(file,SingleChannel="reference");
            anyChannel=patworks.io.readOPUS(file);
            testCase.verifyEqual(sample.X,1:4);testCase.verifyEqual(reference.X,5:8);
            testCase.verifyEqual(anyChannel.X,5:8);
            testCase.verifyError(@()patworks.io.readOPUS(file,Block="scsm",SingleChannel="reference"),'patworks:io:OPUSChannel');
        end
        function opusInterferogramsAndSignedIntegerPoints(testCase)
            file=fullfile(testCase.Folder,'interferogram.0');
            opusFixture(file,[opusBlock(2,1,[-4 2 8 -1],Format=2,Scale=.25),opusBlock(2,2,9:12)]);
            sample=patworks.io.readOPUS(file,Block="igsm");
            reference=patworks.io.readOPUS(file,Block="igrf");
            testCase.verifyEqual(sample.X,[-1 .5 2 -.25]);testCase.verifyEqual(reference.X,9:12);
        end
        function opusCrossFileBlockMixingRejected(testCase)
            first=fullfile(testCase.Folder,'a.0');second=fullfile(testCase.Folder,'b.0');
            opusFixture(first,opusBlock(4,3,1:4));opusFixture(second,opusBlock(5,3,1:4));
            testCase.verifyError(@()patworks.io.readOPUS([first second]),'patworks:io:BlockMismatch');
            opusFixture(second,opusBlock(4,3,5:8,Axis=[100 200 300 400]));
            testCase.verifyError(@()patworks.io.readOPUS([first second]),'patworks:io:AxisMismatch');
        end
        function opusRejectsSeriesAndCompact(testCase)
            file=fullfile(testCase.Folder,'series.0');
            opusFixture(file,opusBlock(4,3,1:4,Extra=2));
            testCase.verifyError(@()patworks.io.readOPUS(file),'patworks:io:OPUSSeries');
            opusFixture(file,opusBlock(4,3,1:4,Extra=4));
            testCase.verifyError(@()patworks.io.readOPUS(file),'patworks:io:OPUSCompact');
        end
        function opusMalformedDirectoryAndParameterLength(testCase)
            file=fullfile(testCase.Folder,'bad.0');opusFixture(file,opusBlock(4,3,1:4));
            mutate(file,0,uint8([0 0 0 0]));
            testCase.verifyError(@()patworks.io.readOPUS(file),'patworks:io:OPUSSignature');
            opusFixture(file,opusBlock(4,3,1:4));mutate(file,32,typecast(uint32(2^31),'uint8'));
            testCase.verifyError(@()patworks.io.readOPUS(file),'patworks:io:TruncatedFile');
            opusFixture(file,opusBlock(4,3,1:4));bytes=readBytes(file);
            statusOffset=double(typecast(bytes(45:48),'uint32'));
            mutate(file,statusOffset+6,typecast(uint16(32767),'uint8'));
            testCase.verifyError(@()patworks.io.readOPUS(file),'patworks:io:OPUSParameter');
        end
        function opusRejectsUnsupportedFormatAndNptMismatch(testCase)
            file=fullfile(testCase.Folder,'format.0');
            opusFixture(file,opusBlock(4,3,1:4,Format=9));
            testCase.verifyError(@()patworks.io.readOPUS(file),'patworks:io:OPUSDataFormat');
            opusFixture(file,opusBlock(4,3,1:4,DeclaredNPT=5));
            testCase.verifyError(@()patworks.io.readOPUS(file),'patworks:io:OPUSPointCount');
        end
        function opusStoredPaddingIsReportedAndNotSpectralData(testCase)
            file=fullfile(testCase.Folder,'padded.0');
            opusFixture(file,opusBlock(4,3,[1 2 3 4 999 888],DeclaredNPT=4));
            result=patworks.io.readOPUS(file);
            testCase.verifyEqual(result.X,1:4);
            testCase.verifyEqual(result.Metadata.Blocks{1}.StoredPointCount,6);
            testCase.verifyEqual(result.Metadata.Blocks{1}.TrailingPointCount,2);
        end
        function opusReflectanceAndPhaseAreNativeNamedFamilies(testCase)
            file=fullfile(testCase.Folder,'reflectance.0');
            opusFixture(file,[opusBlock(3,3,9:12),opusBlock(12,3,1:4)]);
            automatic=patworks.io.readOPUS(file);phase=patworks.io.readOPUS(file,Block="ph");
            testCase.verifyEqual(automatic.X,1:4);testCase.verifyEqual(automatic.SampleMetadata.Block,"r");
            testCase.verifyEqual(phase.X,9:12);
        end
        function opusAuxiliaryBlocksDoNotHideOrdinarySpectrum(testCase)
            file=fullfile(testCase.Folder,'auxiliary.0');
            opusFixture(file,[opusBlock(4,3,1:4),opusBlock(4,3,9:12,Extra=6),opusBlock(54,3,20:23)]);
            result=patworks.io.readOPUS(file);
            testCase.verifyEqual(result.X,1:4);
            testCase.verifyEqual(result.Metadata.AvailableBlocks{1},"a");
            testCase.verifyEqual(numel(result.Metadata.UnsupportedBlocks{1}),2);
        end
        function readersPreserveCallerStateAndRejectNoFiles(testCase)
            file=fullfile(testCase.Folder,'safe.spc');spcFixture(file,single(1:4));
            stream=RandStream.getGlobalStream;state=stream.State;folder=pwd;oldPath=path;
            patworks.io.readSPC(file);
            testCase.verifyEqual(stream.State,state);testCase.verifyEqual(pwd,folder);testCase.verifyEqual(path,oldPath);
            testCase.verifyError(@()patworks.io.readSPC(""),'patworks:io:FileNames');
            testCase.verifyError(@()patworks.io.readOPUS(strings(0,1)),'patworks:io:FileNames');
        end
        function canonicalAxisUnitsReachFeatureSchema(testCase)
            spc=fullfile(testCase.Folder,'units.spc');opus=fullfile(testCase.Folder,'units.0');
            spcFixture(spc,single(1:4));opusFixture(opus,opusBlock(4,3,1:4));
            results={patworks.io.readSPC(spc),patworks.io.readOPUS(opus)};
            for index=1:numel(results)
                result=results{index};
                testCase.verifyEqual(result.Metadata.XAxisUnits,"cm^-1");
                testCase.verifyEqual(result.Metadata.XAxisUnits,result.Metadata.AxisUnit);
                schema=fit(patworks.io.FeatureSchema(),result.X,Metadata=result.Metadata);
                testCase.verifyEqual(schema.Schema.XAxisUnits,"cm^-1");
                wrong=result.Metadata;wrong.XAxisUnits="nm";
                testCase.verifyError(@()schema.transform(result.X,Metadata=wrong),'patworks:integration:FeatureUnits');
            end
        end
    end
end

function spcFixture(file,values,options)
    arguments
        file
        values
        options.Axis=1:size(values,2)
        options.Explicit=false
        options.PerSubAxis=false
        options.Exponent=zeros(1,size(values,1))
        options.MainExponent=0
        options.Z=(0:size(values,1)-1)*2.5
        options.ZUnit=4
    end
    [n,p]=size(values);flags=uint8(0);
    if n>1,flags=bitor(flags,uint8(4));end
    if isa(values,'int16'),flags=bitor(flags,uint8(1));end
    if options.Explicit || options.PerSubAxis,flags=bitor(flags,uint8(128));end
    if options.PerSubAxis,flags=bitor(flags,uint8(64));end
    exponent=options.MainExponent;if isa(values,'single'),exponent=-128;end
    axis=options.Axis;if isvector(axis),axis=repmat(axis(:)',n,1);end
    bytes=zeros(512,1,'uint8');bytes=put(bytes,0,flags);bytes=put(bytes,1,uint8(75));
    bytes=put(bytes,3,int8(exponent));bytes=put(bytes,4,uint32(p));
    bytes=put(bytes,8,double(axis(1,1)));bytes=put(bytes,16,double(axis(1,end)));
    bytes=put(bytes,24,uint32(n));bytes=put(bytes,28,uint8(1));
    bytes=put(bytes,30,uint8(options.ZUnit));
    date=uint32(2026*2^20+11*2^16+15*2^11+9*2^6+37);bytes=put(bytes,32,date);
    bytes=put(bytes,88,uint8('independent SPC fixture'));
    if options.Explicit && ~options.PerSubAxis,bytes=[bytes;lebytes(single(axis(1,:)))];end
    for row=1:n
        sub=zeros(32,1,'uint8');localExponent=options.Exponent(min(row,end));
        if isa(values,'single'),localExponent=-128;end
        sub=put(sub,1,int8(localExponent));sub=put(sub,2,uint16(row+6));
        sub=put(sub,4,single(options.Z(row)));sub=put(sub,16,uint32(p));sub=put(sub,20,uint32(row+3));
        bytes=[bytes;sub]; %#ok<AGROW>
        if options.PerSubAxis,bytes=[bytes;lebytes(single(axis(row,:)))];end %#ok<AGROW>
        bytes=[bytes;lebytes(values(row,:))]; %#ok<AGROW>
    end
    writeBytes(file,bytes);
end
function block=opusBlock(kind,role,values,options)
    arguments
        kind
        role
        values
        options.Scale=1
        options.Format=1
        options.Modified=false
        options.Extra=0
        options.Axis=[4000 3000 2000 1000]
        options.DeclaredNPT=numel(values)
    end
    block=struct('Kind',kind,'Role',role,'Y',values,'Options',options);
end
function opusFixture(file,blocks)
    count=2*numel(blocks);directory=zeros(12*count,1,'uint8');payload=uint8([]);
    for index=1:numel(blocks)
        b=blocks(index);o=b.Options;
        type=uint32(3+4*b.Role+1024*b.Kind+2^19*o.Extra+2^30*~o.Modified);
        if o.Format==2,data=lebytes(int32(b.Y));else,data=lebytes(single(b.Y));end
        params=[param('NPT',int32(o.DeclaredNPT));param('DPF',int32(o.Format)); ...
            param('FXV',double(o.Axis(1)));param('LXV',double(o.Axis(end))); ...
            param('CSF',double(o.Scale));param('MNY',double(min(b.Y)*o.Scale)); ...
            param('MXY',double(max(b.Y)*o.Scale));param('DXU',"WN"); ...
            param('DAT',"15/11/2026");param('TIM',"09:37:42.000 (GMT+1)"); ...
            uint8([double('END') 0 0 0 0 0]')];
        chunks={data,params};types=[type type+uint32(16)];
        for local=1:2
            entry=2*(index-1)+local;offset=24+12*count+numel(payload);
            directory=put(directory,12*(entry-1),[types(local),uint32(numel(chunks{local})/4),uint32(offset)]);
            payload=[payload;chunks{local}]; %#ok<AGROW>
        end
    end
    header=zeros(24,1,'uint8');header=put(header,0,uint8([10 10 254 254]));
    header=put(header,4,double(.92));header=put(header,12,uint32(24));
    header=put(header,16,uint32(count));header=put(header,20,uint32(count));
    writeBytes(file,[header;directory;payload]);
end
function bytes=param(tag,value)
    if isa(value,'int32'),kind=0;data=lebytes(value);
    elseif isnumeric(value),kind=1;data=lebytes(double(value));
    else,kind=2;data=[uint8(char(value))';uint8(0)];data(end+1:4*ceil(numel(data)/4))=0;end
    bytes=[uint8([double(tag) 0]');lebytes(uint16([kind numel(data)/2]));data];
end
function bytes=put(bytes,offset,value)
    encoded=lebytes(value);bytes(offset+(1:numel(encoded)))=encoded;
end
function bytes=lebytes(value)
    [~,~,endian]=computer;if endian=='B',value=swapbytes(value);end
    bytes=reshape(typecast(value(:),'uint8'),[],1);
end
function bytes=readBytes(file)
    fid=fopen(file,'rb');cleanup=onCleanup(@()fclose(fid));bytes=fread(fid,Inf,'*uint8'); %#ok<NASGU>
end
function writeBytes(file,bytes)
    fid=fopen(file,'wb');cleanup=onCleanup(@()fclose(fid));fwrite(fid,bytes,'uint8'); %#ok<NASGU>
end
function mutate(file,offset,bytes)
    fid=fopen(file,'r+b');cleanup=onCleanup(@()fclose(fid));fseek(fid,offset,'bof');fwrite(fid,bytes,'uint8'); %#ok<NASGU>
end
