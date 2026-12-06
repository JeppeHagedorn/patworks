function result=instrumentRead(files,maxBytes,parser,format)
    %instrumentRead - Stack validated native instrument-file results
    if ~(ischar(files) && isrow(files) || isstring(files) && isvector(files) || iscellstr(files)) || isempty(files)
        error('patworks:io:FileNames','Supply a nonempty filename or vector of filenames.');
    end
    files=string(files);files=files(:);
    if any(ismissing(files) | strlength(files)==0)
        error('patworks:io:FileNames','Filenames must be nonempty text without missing entries.');
    end
    parts=cell(numel(files),1);sources=cell(numel(files),1);totalBytes=0;
    for index=1:numel(files)
        if ~isfile(files(index)),error('patworks:io:FileNotFound','Input file does not exist: %s',files(index));end
        file=patworks.internal.canonicalPath(files(index));info=dir(file);
        totalBytes=totalBytes+info.bytes;
        if totalBytes>maxBytes
            error('patworks:io:MemoryBudget','Cumulative binary input size exceeds MaxBytes before allocation.');
        end
        fid=fopen(file,'rb');
        if fid<0,error('patworks:io:FileOpen','Cannot open input file: %s',file);end
        cleanup=onCleanup(@()fclose(fid));
        bytes=fread(fid,info.bytes,'*uint8');
        if numel(bytes)~=info.bytes || ~isempty(fread(fid,1,'*uint8'))
            error('patworks:io:FileChanged','Input size changed while the reader was reading it.');
        end
        clear cleanup
        part=parser(bytes);n=size(part.X,1);
        if index>1
            if ~isequal(part.Metadata.XAxis,parts{1}.Metadata.XAxis) || ...
                    part.Metadata.AxisUnit~=parts{1}.Metadata.AxisUnit
                error('patworks:io:AxisMismatch', ...
                    'All stacked spectra must have identical coordinates and axis units. Read the files separately and resample them onto a common axis (patworks.adaptation.XAxisInterpolator).');
            end
            if isfield(part,'BlockKey') && part.BlockKey~=parts{1}.BlockKey
                error('patworks:io:BlockMismatch','Automatic OPUS selection resolved different named blocks across files; select Block explicitly.');
            end
        end
        ids=file+"#"+string((1:n)');
        [~,name,extension]=fileparts(file);
        part.SampleMetadata.SpectrumID=ids;part.SampleMetadata.File=repmat(file,n,1);
        part.SampleMetadata.RowInFile=(1:n)';
        part.SampleMetadata.Label=repmat(string(name)+string(extension),n,1);
        part.IDs=ids;parts{index}=part;
        sources{index}=struct('Engine',"native",'Method',format,'File',file,'Bytes',info.bytes, ...
            'SHA256',patworks.internal.handoffFileHash(file));
    end
    X=cell2mat(cellfun(@(part)part.X,parts,UniformOutput=false));
    metadata=parts{1}.Metadata;
    metadata.XAxisUnits=metadata.AxisUnit;
    metadata.SampleIDs=vertcatField(parts,'IDs');
    metadata.SourceMetadata=cellfun(@(part)part.Metadata.SourceMetadata,parts,UniformOutput=false);
    for field=["Parameters","AvailableBlocks","Blocks","UnsupportedBlocks"]
        if isfield(metadata,field)
            metadata.(field)=cellfun(@(part)part.Metadata.(field),parts,UniformOutput=false);
        end
    end
    sample=struct();names=fieldnames(parts{1}.SampleMetadata);
    for index=1:numel(names)
        values=cellfun(@(part)part.SampleMetadata.(names{index}),parts,UniformOutput=false);
        sample.(names{index})=vertcat(values{:});
    end
    result=struct('X',X,'Metadata',metadata,'SampleMetadata',sample, ...
        'Rows',(1:size(X,1))','Columns',1:size(X,2),'ExcludedVariables',zeros(1,0), ...
        'Source',[sources{:}],'Format',format);
end
function value=vertcatField(parts,name)
    values=cellfun(@(part)part.(name),parts,UniformOutput=false);value=vertcat(values{:});
end
