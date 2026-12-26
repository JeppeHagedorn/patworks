function result=readMRSpectra(files,options)
    %readMRSpectra - Read MRSpectra Raman binaries with their JSON descriptions
    %   R = patworks.io.readMRSpectra(FILES) reads one or more .mrspectra
    %   float32 binaries and their companion .json files (same name) into
    %   R.X, one spectrum per row. The last stored dimension is the spectrum;
    %   leading dimensions (channel, repetition, ...) are flattened in C
    %   order and kept as columns of R.SampleMetadata. Use it for MRSpectra
    %   Raman exports; use importSpectra for a single file of any format.
    %
    %   Inputs:
    %       FILES - .mrspectra file name(s); the .json sidecar must exist
    %
    %   Options:
    %       MissingVariables - "exclude" (default; drop variables with
    %                          non-finite values in any file), "error" or
    %                          "keep"
    %       MaxBytes         - limit on the total binary size (default 1 GiB)
    %
    %   Result (struct):
    %       X              - spectra, one row per spectrum
    %       Metadata       - XAxis, AxisLabel, XAxisUnits, SampleIDs,
    %                        SourceMetadata (the JSON), SourceShapes
    %       SampleMetadata - SpectrumID, File, RowInFile, Label and one
    %                        column per leading dimension
    %       ExcludedVariables - the columns removed with
    %                        MissingVariables="exclude" (empty otherwise)
    %       Rows, Columns, Source (with SHA256 of both files), Format,
    %       MissingVariables
    %
    %   Notes:
    %       The binary size must match the declared Shape exactly; nothing is
    %       padded or truncated. Without coordinates the axis is the variable
    %       index.
    %
    %   Example:
    %       base = string(tempname);   % write a 3-spectrum file and its sidecar
    %       x = 400:20:1660;
    %       fid = fopen(base + ".mrspectra", "w", "ieee-le");
    %       fwrite(fid, ([1; 0.5; 0.8]*exp(-((x - 1000)/100).^2)).', "single"); fclose(fid);
    %       dims = struct('Shape', [3 numel(x)], 'Labels', ["Repetition" "Raman shift"], 'Units', ["index" "cm^-1"], 'AxesCoords', {{1:3, x}});
    %       writelines(jsonencode(struct('spectraDimensions', dims)), base + ".json");
    %       r = patworks.io.readMRSpectra(base + ".mrspectra");
    %       r.SampleMetadata.Repetition
    %       delete(base + ".mrspectra", base + ".json");
    %
    %   See also importSpectra, readSPC, readOPUS
    arguments
        files
        options.MissingVariables {mustBeTextScalar,mustBeMember(options.MissingVariables,["exclude","error","keep"])}="exclude"
        options.MaxBytes (1,1) {mustBeNumeric,mustBeReal,mustBeFinite,mustBePositive}=1073741824
    end
    if ~(ischar(files) && isrow(files) || isstring(files) && isvector(files) || iscellstr(files)) || isempty(files)
        error('patworks:io:FileNames','Supply a nonempty filename or vector of filenames.');
    end
    files=string(files);files=files(:);
    if any(ismissing(files) | strlength(files)==0),error('patworks:io:FileNames','Filenames must be nonmissing, nonempty text.');end
    parts=cell(numel(files),1);totalBytes=0;
    for index=1:numel(files)
        parts{index}=readOne(files(index),double(options.MaxBytes)-totalBytes);
        totalBytes=totalBytes+parts{index}.Source.Bytes;
        if index>1 && (~isequal(parts{index}.Metadata.XAxis,parts{1}.Metadata.XAxis) || ...
                parts{index}.Metadata.XAxisUnits~=parts{1}.Metadata.XAxisUnits)
            error('patworks:io:AxisMismatch','All files must have identical spectral coordinates.');
        end
    end
    X=cell2mat(cellfun(@(v)v.X,parts,UniformOutput=false));bad=any(~isfinite(X),1);
    if any(bad) && options.MissingVariables=="error"
        error('patworks:io:NonfiniteVariables','The input contains nonfinite spectral values.');
    end
    columns=1:size(X,2);excluded=zeros(1,0);
    if options.MissingVariables=="exclude",excluded=find(bad);columns=columns(~bad);X=X(:,columns);end
    if isempty(columns),error('patworks:io:NoVariables','No finite spectral variables remain.');end
    metadata=parts{1}.Metadata;metadata.XAxis=metadata.XAxis(columns);
    metadata.SampleIDs=vertcatCells(parts,"IDs");
    metadata.SourceMetadata=cellfun(@(v)v.Metadata.SourceMetadata,parts,UniformOutput=false);
    metadata.SourceShapes=cellfun(@(v)v.Shape,parts,UniformOutput=false);
    sample=struct('SpectrumID',metadata.SampleIDs,'File',vertcatCells(parts,"Files"), ...
        'RowInFile',vertcatCells(parts,"Rows"),'Label',vertcatCells(parts,"Labels"));
    axisNames=unique(string(horzcatCells(parts,"AxisNames")),'stable');
    for axisName=axisNames
        values=cell(numel(parts),1);
        for index=1:numel(parts)
            if isfield(parts{index}.Axes,axisName),values{index}=parts{index}.Axes.(axisName);
            else,values{index}=nan(size(parts{index}.X,1),1);end
        end
        sample.(axisName)=vertcat(values{:});
    end
    sources=cellfun(@(v)v.Source,parts,UniformOutput=false);
    result=struct('X',X,'Metadata',metadata,'SampleMetadata',sample, ...
        'Rows',(1:size(X,1))','Columns',columns,'ExcludedVariables',excluded, ...
        'Source',[sources{:}],'Format',"mrspectra",'MissingVariables',string(options.MissingVariables));
end
function part=readOne(file,budget)
    [folder,name,extension]=fileparts(file);
    if strlength(extension)==0 || strcmpi(extension,'.json'),extension=".mrspectra";end
    binary=fullfile(folder,name+extension);sidecar=fullfile(folder,name+".json");
    if ~isfile(binary) || ~isfile(sidecar),error('patworks:io:FileNotFound','Both the binary and companion JSON must exist.');end
    binary=patworks.internal.canonicalPath(binary);
    sidecar=patworks.internal.canonicalPath(sidecar);
    info=dir(binary);
    if info.bytes>budget,error('patworks:io:MemoryBudget','Binary inputs exceed MaxBytes before allocation.');end
    jsonInfo=dir(sidecar);
    if jsonInfo.bytes>16777216,error('patworks:io:MetadataSize','The JSON sidecar exceeds the supported 16 MiB metadata bound.');end
    meta=jsondecode(fileread(sidecar));dims=struct();
    if ~isstruct(meta) || ~isscalar(meta),error('patworks:io:InvalidMetadata','The sidecar must contain one JSON object.');end
    if isfield(meta,'spectraDimensions'),dims=meta.spectraDimensions;
    elseif isfield(meta,'peakDimensions'),dims=meta.peakDimensions;
    elseif isfield(meta,'Dimensions'),dims.Shape=meta.Dimensions;
    else,error('patworks:io:InvalidMetadata','The JSON must describe spectraDimensions, peakDimensions or Dimensions.');end
    if ~isstruct(dims) || ~isscalar(dims) || ~isfield(dims,'Shape')
        error('patworks:io:InvalidMetadata','The dimension description must contain Shape.');
    end
    shape=dims.Shape;if iscell(shape),shape=cell2mat(shape);end
    if ~isnumeric(shape) || ~isreal(shape) || ~isvector(shape) || isempty(shape) || ...
            any(~isfinite(shape) | shape<1 | fix(shape)~=shape)
        error('patworks:io:InvalidMetadata','Shape must be a vector of positive integer dimensions.');
    end
    shape=double(shape(:)');count=prod(shape);
    if ~isfinite(count) || count>flintmax || count*4~=info.bytes
        error('patworks:io:SizeMismatch','The float32 binary byte count must exactly match the declared shape.');
    end
    coordinates={};
    if isfield(dims,'AxesCoords')
        coordinates=dims.AxesCoords;
        if isnumeric(coordinates) && ~isempty(coordinates),coordinates=num2cell(coordinates,2);end
        if ~iscell(coordinates),coordinates={};end
    end
    p=shape(end);axis=1:p;axisProvided=false;
    if numel(coordinates)>=numel(shape) && ~isempty(coordinates{end})
        axis=coordinates{numel(shape)};if iscell(axis),axis=cell2mat(axis);end
        axisProvided=true;
    end
    if ~isnumeric(axis) || ~isreal(axis) || numel(axis)~=p || any(~isfinite(axis),'all')
        error('patworks:io:InvalidMetadata','Spectral coordinates must be finite and match the final dimension.');
    end
    fid=fopen(binary,'rb','ieee-le');
    if fid<0,error('patworks:io:FileOpen','Cannot open the binary file.');end
    cleanup=onCleanup(@()fclose(fid)); %#ok<NASGU>
    raw=fread(fid,count,'single=>double');
    if numel(raw)~=count || ~isempty(fread(fid,1,'*uint8')),error('patworks:io:SizeMismatch','The binary changed or ended during reading.');end
    n=count/p;X=reshape(raw,p,n)';
    labels="Axis"+(1:numel(shape));units=repmat("",1,numel(shape));
    if isfield(dims,'Labels') && numel(dims.Labels)==numel(shape),labels=reshape(string(dims.Labels),1,[]);end
    if isfield(dims,'Units') && numel(dims.Units)==numel(shape),units=reshape(string(dims.Units),1,[]);end
    fields=matlab.lang.makeUniqueStrings(matlab.lang.makeValidName(cellstr(labels(1:end-1))), ...
        {'SpectrumID','File','RowInFile','Label'});
    axes=struct();displayLabels=repmat(string(name),n,1);
    for index=1:numel(shape)-1
        stride=prod(shape(index+1:end-1));sub=mod(floor((0:n-1)'/stride),shape(index))+1;
        values=(1:shape(index))';
        if startsWith(labels(index),"channel",IgnoreCase=true),values=values-1;end
        if numel(coordinates)>=index && ~isempty(coordinates{index})
            if numel(coordinates{index})~=shape(index)
                error('patworks:io:InvalidMetadata','A supplied leading coordinate axis does not match its declared dimension.');
            end
            values=coordinates{index};if iscell(values),values=cell2mat(values);end
            if ~isnumeric(values) || ~isreal(values) || ~isvector(values) || any(~isfinite(values),'all'),error('patworks:io:InvalidMetadata','Leading axis coordinates must be finite numeric vectors.');end
            values=values(:);
        end
        axes.(fields{index})=values(sub);displayLabels=displayLabels+"_"+labels(index)+string(values(sub));
    end
    ids=binary+"#"+string((1:n)');
    source=struct('Engine',"native",'Method',"mrspectra",'File',binary,'Bytes',info.bytes, ...
        'SHA256',patworks.internal.handoffFileHash(binary),'MetadataFile',sidecar, ...
        'MetadataSHA256',patworks.internal.handoffFileHash(sidecar));
    axisLabel=labels(end);axisUnit=units(end);
    if ~axisProvided,axisLabel="Variable index";axisUnit="index";end
    metadata=struct('XAxis',reshape(double(axis),1,[]),'AxisLabel',axisLabel, ...
        'AxisUnit',axisUnit,'XAxisUnits',axisUnit,'AxisProvided',axisProvided,'SampleIDs',ids,'SourceMetadata',meta);
    part=struct('X',X,'Metadata',metadata,'Shape',shape,'Axes',axes,'AxisNames',{fields}, ...
        'IDs',ids,'Rows',(1:n)','Files',repmat(binary,n,1),'Labels',displayLabels,'Source',source);
end
function values=vertcatCells(parts,name)
    blocks=cellfun(@(v)v.(name),parts,UniformOutput=false);values=vertcat(blocks{:});
end
function values=horzcatCells(parts,name)
    blocks=cellfun(@(v)v.(name),parts,UniformOutput=false);values=horzcat(blocks{:});
end
