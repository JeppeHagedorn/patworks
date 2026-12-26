function [result,data]=importSpectra(file,options)
    %importSpectra - Read spectra from a table, JCAMP-DX, SPC, OPUS or MRSpectra file
    %   R = patworks.io.importSpectra(FILE) reads one file and returns its
    %   spectra with their identities and provenance; [R, D] = importSpectra(FILE)
    %   also returns them as a patworks.SpectralData. The extension picks the
    %   reader: .jdx/.dx/.jcamp go to readJCAMP, .spc to readSPC, .0/.1/... and
    %   .opus to readOPUS, .mrspectra to readMRSpectra. CSV, TSV, TXT and Excel files are read as a tidy
    %   table (readTable) when at least one column name is a number (its axis
    %   value); otherwise every column must be numeric and is read as a plain
    %   matrix (column names kept as FeatureNames). The header row is found
    %   by readtable; a header made only of numbers can be taken for data, so
    %   use Method="table" (or readTable) for such files. Use it when you have one
    %   file of any supported format; call the readers directly for several
    %   instrument files at once or for readTable's column options.
    %
    %   Inputs:
    %       FILE - path of an existing file
    %
    %   Options:
    %       Metadata         - struct added to R.Metadata after reading, e.g.
    %                          struct('XAxis', wl, 'XAxisUnits', "nm")
    %       Method           - "auto" (default; by extension and header), or
    %                          "jcamp", "spc", "opus", "mrspectra", "table"
    %                          (tidy table) or "text" (plain numeric matrix)
    %       MissingVariables - JCAMP-DX, SPC, OPUS and MRSpectra: "exclude" (default;
    %                          drop variables with non-finite values),
    %                          "error" or "keep"
    %       PeakTables       - JCAMP-DX: "error" (default) or "skip" peak tables
    %       Block            - OPUS block name, e.g. "a" (see readOPUS)
    %       SingleChannel    - OPUS: "any" (default), "sample", "reference"
    %       SortByTime       - SPC: sort rows by acquisition time (default false)
    %       MaxBytes         - limit on input file size (default 1 GiB)
    %       Engine           - "native" (only value; "plstoolbox" is retired
    %                          and raises patworks:io:NativeOnly)
    %
    %   Result (struct):
    %       X        - spectra, one row per spectrum
    %       Metadata - FeatureNames (tables and text), XAxis, AxisLabel,
    %                  XAxisUnits, SampleIDs (tidy tables and instrument
    %                  files), ResponseNames (tidy tables), plus anything
    %                  passed in Metadata
    %       Y        - responses (tidy tables with ResponseColumns: use readTable)
    %       Rows, Columns - positions in the original file
    %       Source   - Engine, Method, File, Bytes, SHA256
    %       Format   - "table", "text", "jcamp", "spc", "opus" or "mrspectra"
    %       tables and instrument files also: SampleMetadata; instrument
    %       files also ExcludedVariables: the columns removed with
    %       MissingVariables="exclude" (empty otherwise)
    %
    %   Example:
    %       file = string(tempname) + ".csv";
    %       T = [table(["s1"; "s2"; "s3"], VariableNames={'SampleID'}), ...
    %           array2table(rand(3, 3), VariableNames={'1100','1102','1104'})];
    %       writetable(T, file);
    %       [r, d] = patworks.io.importSpectra(file, Metadata=struct('XAxisUnits', "nm"));
    %       r.Format
    %       patworks.plot.spectra(d);
    %       delete(file);
    %
    %   See also readTable, readJCAMP, readSPC, readOPUS, readMRSpectra, FeatureSchema,
    %   patworks.SpectralData
    arguments
        file {mustBeTextScalar}
        options.Engine {mustBeTextScalar,mustBeMember(options.Engine, ...
            ["native","plstoolbox"])} = "native"
        options.Method {mustBeTextScalar,mustBeMember(options.Method, ...
            ["auto","jcamp","spc","opus","mrspectra","table","text"])} = "auto"
        options.Metadata (1,1) {mustBeA(options.Metadata,'struct')} = struct()
        options.MissingVariables {mustBeTextScalar,mustBeMember(options.MissingVariables,["exclude","error","keep"])}="exclude"
        options.MaxBytes (1,1) {mustBeNumeric,mustBeReal,mustBeFinite,mustBePositive}=1073741824
        options.PeakTables {mustBeTextScalar,mustBeMember(options.PeakTables,["error","skip"])}="error"
        options.Block {mustBeTextScalar}=""
        options.SingleChannel {mustBeTextScalar,mustBeMember(options.SingleChannel,["any","sample","reference"])}="any"
        options.SortByTime (1,1) {mustBeA(options.SortByTime,'logical')}=false
    end
    if options.Engine~="native"
        error('patworks:io:NativeOnly', ...
            'The external import engine is retired. Use Engine="native" with the native spectral readers.');
    end
    file=string(file);
    if ~isfile(file)
        error('patworks:io:ImportFileMissing','Input file does not exist: %s.',file);
    end
    file=patworks.internal.canonicalPath(file);
    method=string(options.Method);
    [~,~,extension]=fileparts(file);extension=lower(string(extension));
    reader=method;
    if method=="auto"
        reader="";
        if ismember(extension,[".jdx",".dx",".jcamp"]),reader="jcamp";
        elseif extension==".spc",reader="spc";
        elseif extension==".mrspectra",reader="mrspectra";
        elseif extension==".opus" || ~isempty(regexp(extension,'^\.\d+$','once')),reader="opus";
        elseif ismember(extension,[".csv",".tsv",".txt",".xlsx",".xls",".xlsm"]),reader="tabular";
        end
    end
    switch reader
        case "jcamp"
            result=patworks.io.readJCAMP(file,PeakTables=options.PeakTables,MaxBytes=options.MaxBytes);
        case "spc"
            result=patworks.io.readSPC(file,MaxBytes=options.MaxBytes,SortByTime=options.SortByTime);
        case "mrspectra"
            % readMRSpectra applies MissingVariables itself (across files).
            result=patworks.io.readMRSpectra(file,MissingVariables=options.MissingVariables,MaxBytes=options.MaxBytes);
        case "opus"
            result=patworks.io.readOPUS(file,Block=options.Block,SingleChannel=options.SingleChannel,MaxBytes=options.MaxBytes);
        case {"tabular","table","text"}
            checkSize(file,options.MaxBytes);
            if reader=="table"
                % readTable always takes the first row as the header.
                result=fromSpectralData(patworks.io.readTable(file));
            else
                reader="text";
                % A header with axis values ("1100","1102",...) marks a tidy
                % table. readtable alone may take such a numeric header row
                % for data, so look at the first row itself.
                tidy=false;
                if options.Method=="auto"
                    header=isNumberName(headerCells(file,extension));
                    tidy=any(header) && ~all(header);
                end
                if ~tidy
                    imported=readtable(file,TextType="string",VariableNamingRule="preserve");
                    tidy=options.Method=="auto" && any(isNumberName(imported.Properties.VariableNames));
                end
                if tidy
                    reader="table";
                    result=fromSpectralData(patworks.io.readTable(file));
                else
                    result=fromMatrix(imported);
                end
            end
            details=dir(file);
            result.Source=struct('Engine',"native",'Method',reader,'File',file, ...
                'Bytes',details.bytes,'SHA256',patworks.internal.handoffFileHash(file));
            result.Format=reader;
        otherwise
            error('patworks:io:UnsupportedImportFormat', ...
                'Native import supports tables and text, JCAMP-DX, SPC, OPUS and MRSpectra. Select an explicit Method for unconventional extensions.');
    end
    if ismember(reader,["jcamp","spc","opus"])
        result=excludeMissing(result,string(options.MissingVariables));
    end
    fields=fieldnames(options.Metadata);
    for index=1:numel(fields)
        result.Metadata.(fields{index})=options.Metadata.(fields{index});
    end
    if isfield(result.Metadata,'FeatureNames') && numel(result.Metadata.FeatureNames)~=size(result.X,2) || ...
            isfield(result.Metadata,'XAxis') && numel(result.Metadata.XAxis)~=size(result.X,2)
        error('patworks:io:ImportMetadata','Imported coordinates/labels must match the data width.');
    end
    if nargout>1
        data=patworks.io.internal.spectralData(result);
    end
end

function names=headerCells(file,extension)
    % Text of the first row: the header of a tidy table, if there is one.
    names=strings(1,0);
    if ismember(extension,[".xlsx",".xls",".xlsm"])
        firstRow=readcell(file,Range="1:1");
        keep=cellfun(@(v) ~(isnumeric(v) && isempty(v)) && ~(ismissing(string(v))),firstRow);
        names=string(firstRow(keep));
        return
    end
    fid=fopen(file,'r');
    if fid<0
        return
    end
    closer=onCleanup(@() fclose(fid)); %#ok<NASGU>
    firstLine=fgetl(fid);
    if ~ischar(firstLine)
        return
    end
    firstLine(firstLine==char(65279))=[];   % byte-order mark
    names=strtrim(string(strsplit(firstLine,{',',';',char(9)})));
    names=strip(names,'"');
end

function value=isNumberName(names)
    numbers=str2double(string(names));
    value=isfinite(numbers) & imag(numbers)==0;
end

function checkSize(file,maxBytes)
    details=dir(file);
    if details.bytes>maxBytes
        error('patworks:io:MemoryBudget','The input file exceeds MaxBytes.');
    end
end

function result=fromMatrix(imported)
    numeric=varfun(@isnumeric,imported,OutputFormat="uniform");
    if ~all(numeric)
        error('patworks:io:NonNumericSpectra', ...
            'Every imported spectral column must be numeric (or name the spectrum columns by their axis values for a tidy table).');
    end
    X=patworks.internal.matrix(table2array(imported));
    metadata=struct('FeatureNames',string(imported.Properties.VariableNames));
    result=struct('X',X,'Metadata',metadata,'Rows',(1:size(X,1)).','Columns',1:size(X,2));
end

function result=fromSpectralData(data)
    metadata=struct('XAxis',data.Axis,'AxisLabel',data.AxisName, ...
        'FeatureNames',reshape(string(data.Info.SpectraColumns),1,[]), ...
        'SampleIDs',reshape(string(data.SampleID),[],1), ...
        'ResponseNames',data.ResponseNames,'ResponseUnits',data.ResponseUnits);
    if strlength(data.AxisUnits)>0,metadata.XAxisUnits=data.AxisUnits;end
    result=struct('X',data.X,'Y',data.Y,'Metadata',metadata, ...
        'SampleMetadata',table2struct(data.Samples,ToScalar=true), ...
        'Rows',(1:data.NumSamples).','Columns',1:data.NumVariables);
end

function result=excludeMissing(result,missingMode)
    bad=any(~isfinite(result.X),1);result.MissingVariables=missingMode;
    if any(bad) && missingMode=="error"
        error('patworks:io:NonfiniteVariables','Input contains nonfinite spectral variables.');
    end
    result.ExcludedVariables=zeros(1,0);
    if missingMode=="exclude"
        result.ExcludedVariables=find(bad);
        result.X=result.X(:,~bad);result.Columns=result.Columns(~bad);
        result.Metadata.XAxis=result.Metadata.XAxis(~bad);
        if isempty(result.Columns),error('patworks:io:NoVariables','No finite spectral variables remain.');end
    end
end
