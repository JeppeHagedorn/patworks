function data=readTable(source,options)
    %readTable - Read spectra, responses and sample columns from a tidy table
    %   D = patworks.io.readTable(FILE) reads a CSV, TXT or Excel file with one
    %   row per sample and returns a patworks.SpectralData. Columns whose
    %   names are numbers (e.g. "1100", "1102.5") are the spectrum, and the
    %   names give the axis; "SampleID" (if present) identifies the rows;
    %   every other column goes to D.Samples. D = readTable(T) does the same
    %   for a table already in MATLAB. Use it for spreadsheets with reference
    %   values next to the spectra, and to read back the CSV written by
    %   SpectralData export; use importSpectra for instrument files.
    %
    %   Inputs:
    %       FILE or T - .csv, .txt, .tsv, .dat, .xlsx, .xls or .xlsm file, or a table
    %
    %   Options:
    %       SpectraColumns  - spectrum column names (default []: every column
    %                         whose name is a finite number, in file order)
    %       SampleIDColumn  - sample identifier column (default "SampleID",
    %                         used when present; "" for none: IDs 1..n)
    %       ResponseColumns - numeric reference columns for D.Y (default []:
    %                         none; responses are not guessed)
    %       MetadataColumns - columns for D.Samples (default []: every column
    %                         not used above; strings(0) for none)
    %       AxisName        - axis name, e.g. "Wavelength" (default "Variable")
    %       AxisUnits       - axis units, e.g. "nm" (default "")
    %       ResponseUnits   - units of each response (default "")
    %
    %   Result:
    %       D - SpectralData: X, Axis (from the column names, or 1..p when
    %           SpectraColumns are not numbers), Y and ResponseNames, Samples
    %           (SampleID and metadata columns), Name (file name),
    %           Provenance.Source (File, Bytes, SHA256) and
    %           Info.SpectraColumns (the original column names)
    %
    %   Notes:
    %       The first row of a file is the header; column names are read as
    %       written (VariableNamingRule="preserve").
    %       Spectrum and response columns must be numeric; empty cells become
    %       NaN. Nothing is interpolated, sorted or converted.
    %
    %   Example:
    %       file = string(tempname) + ".csv";
    %       wl = 1100:50:1300; X = [1 2 3 2 1; 2 3 4 3 2] / 10;
    %       T = [table(["A1"; "A2"], [2.5; 3.1], ["lot1"; "lot2"], ...
    %           VariableNames=["SampleID", "Moisture", "Batch"]), ...
    %           array2table(X, VariableNames=string(wl))];
    %       writetable(T, file);
    %       d = patworks.io.readTable(file, ResponseColumns="Moisture", ...
    %           AxisName="Wavelength", AxisUnits="nm", ResponseUnits="%")
    %       patworks.plot.spectra(d, ColorBy="Moisture");
    %       delete(file);
    %
    %   See also importSpectra, readJCAMP, patworks.SpectralData
    arguments
        source
        options.SpectraColumns = []
        options.SampleIDColumn {mustBeTextScalar} = "SampleID"
        options.ResponseColumns = []
        options.MetadataColumns = []
        options.AxisName (1,1) string = "Variable"
        options.AxisUnits (1,1) string = ""
        options.ResponseUnits = []
    end
    [T,file,provenance]=readSource(source);
    names=string(T.Properties.VariableNames);
    axisValues=str2double(decimalPoints(names));
    numericName=isfinite(axisValues) & imag(axisValues)==0;
    axisValues=real(axisValues);

    if isAutomatic(options.SpectraColumns)
        spectra=names(numericName);
        if isempty(spectra)
            error('patworks:io:TableNoSpectra', ...
                'No column name is a number. Name the spectrum columns by their axis values or set SpectraColumns.');
        end
    else
        spectra=columnList(options.SpectraColumns,names,"SpectraColumns");
        if isempty(spectra)
            error('patworks:io:TableNoSpectra','SpectraColumns must name at least one column.');
        end
    end
    idName=string(options.SampleIDColumn);
    if idName~="" && ~ismember(idName,names)
        if idName~="SampleID"
            error('patworks:io:TableColumn','SampleIDColumn "%s" is not a column of the table.',idName);
        end
        idName="";
    end
    idColumn=idName(idName~="");
    responses=strings(1,0);
    if ~isAutomatic(options.ResponseColumns)
        responses=columnList(options.ResponseColumns,names,"ResponseColumns");
    end
    if isempty(responses) && ~isAutomatic(options.ResponseUnits) && any(string(options.ResponseUnits)~="")
        error('patworks:io:TableResponses', ...
            ['ResponseUnits was given but no response: name the reference columns with ' ...
            'ResponseColumns, or leave ResponseUnits out for a table of spectra only.']);
    end
    used=[spectra,idColumn,responses];
    if numel(unique(used))<numel(used)
        error('patworks:io:TableColumns','A column cannot be both spectrum, SampleID and response.');
    end
    if isAutomatic(options.MetadataColumns)
        metadataColumns=setdiff(names,used,'stable');
    else
        metadataColumns=columnList(options.MetadataColumns,names,"MetadataColumns");
        if any(ismember(metadataColumns,used))
            error('patworks:io:TableColumns','MetadataColumns overlap the spectrum, SampleID or response columns.');
        end
    end
    if ~isempty(idColumn) && idColumn~="SampleID" && ismember("SampleID",metadataColumns)
        error('patworks:io:TableColumns', ...
            'The table has a "SampleID" column and SampleIDColumn="%s"; leave one of them out with MetadataColumns.',idColumn);
    end

    nonnumeric=spectra(~varfun(@isnumeric,T(:,spectra),OutputFormat="uniform"));
    if ~isempty(nonnumeric)
        error('patworks:io:TableSpectra','Spectrum columns must be numeric; not numeric: %s.', ...
            strjoin(nonnumeric(1:min(5,end)),", "));
    end
    X=double(table2array(T(:,spectra)));
    [found,position]=ismember(spectra,names);
    xAxis=[];
    if all(found) && all(numericName(position))
        xAxis=axisValues(position);
    end

    responseValues=[];responseNames=[];
    if ~isempty(responses)
        nonnumeric=responses(~varfun(@isnumeric,T(:,responses),OutputFormat="uniform"));
        if ~isempty(nonnumeric)
            error('patworks:io:TableResponses','Response columns must be numeric; not numeric: %s.', ...
                strjoin(nonnumeric,", "));
        end
        responseValues=double(table2array(T(:,responses)));responseNames=responses;
    end
    [~,metadataIndex]=ismember(metadataColumns,names);
    samples=T(:,metadataIndex);
    if ~isempty(idColumn)
        samples=[T(:,idColumn),samples];
        samples.Properties.VariableNames{1}='SampleID';
    end
    name="";
    if file~=""
        [~,name]=fileparts(file);
    end
    responseUnits=options.ResponseUnits;
    if isempty(responses)
        responseUnits=[];   % blank units with no response: nothing to label
    end
    data=patworks.SpectralData(X,Axis=xAxis,AxisName=options.AxisName,AxisUnits=options.AxisUnits, ...
        Y=responseValues,ResponseNames=responseNames,ResponseUnits=responseUnits, ...
        Samples=samples,Name=name,Info=struct('SpectraColumns',spectra),Provenance=provenance);
end

function [T,file,provenance]=readSource(source)
    provenance=struct();file="";
    if istable(source)
        T=source;
        return
    end
    if ~((ischar(source) && isrow(source)) || (isstring(source) && isscalar(source))) || strlength(source)==0
        error('patworks:io:TableInput','Supply a file name or a table.');
    end
    file=string(source);
    if ~isfile(file)
        error('patworks:io:FileNotFound','Input file does not exist: %s',file);
    end
    file=patworks.internal.canonicalPath(file);
    [~,~,extension]=fileparts(file);
    if ~ismember(lower(extension),[".csv",".txt",".tsv",".dat",".xlsx",".xls",".xlsm"])
        error('patworks:io:TableFormat','readTable reads .csv, .txt, .tsv, .dat, .xlsx, .xls and .xlsm files.');
    end
    T=readtable(file,ReadVariableNames=true,VariableNamingRule="preserve",TextType="string");
    details=dir(file);
    provenance.Source=struct('Engine',"native",'Method',"table",'File',file, ...
        'Bytes',details.bytes,'SHA256',patworks.internal.handoffFileHash(file));
end

function value=isAutomatic(option)
    value=isnumeric(option) && isempty(option);
end

function list=columnList(option,names,optionName)
    if ~(isstring(option) || ischar(option) || iscellstr(option))
        error('patworks:io:TableColumn','%s must be text: column names.',optionName);
    end
    list=reshape(string(option),1,[]);
    missingNames=list(~ismember(list,names));
    if ~isempty(missingNames)
        error('patworks:io:TableColumn','%s names columns that are not in the table: %s.', ...
            optionName,strjoin(missingNames,", "));
    end
end

function names=decimalPoints(names)
    % Read decimal commas in column names ("1100,5") as decimal points.
    % str2double drops a comma as a thousands separator, which turned 1100,5
    % into 11005. A name such as "1,100" alone is ambiguous and keeps the
    % thousands reading; one name that can only be a decimal comma (not
    % exactly three digits after it) settles it for the whole header.
    text=cellstr(names);
    oneComma=~cellfun(@isempty,regexp(text,'^\s*[+-]?\d+,\d+([eE][+-]?\d+)?\s*$','once'));
    thousands=~cellfun(@isempty,regexp(text,'^\s*[+-]?\d{1,3},\d{3}\s*$','once'));
    if any(oneComma & ~thousands)
        names(oneComma)=replace(names(oneComma),",",".");
    end
end
