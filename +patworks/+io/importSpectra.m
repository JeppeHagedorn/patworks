function result=importSpectra(file,options)
    %importSpectra - Import finite spectra with identities and provenance
    %   DATA = importSpectra(FILE) reads numeric CSV/TSV/text or native
    %   MRSpectra, SPC and OPUS binaries. Text
    %   columns retain their feature names; binary sources retain axes,
    %   sample identities and original included-variable positions.
    %
    %   DATA = importSpectra(...,Method=FORMAT) selects a native binary
    %   reader explicitly for an unconventional file extension. Engine is
    %   "native"; the retired "plstoolbox" engine raises patworks:NativeOnly.
    %
    %   DATA = importSpectra(...,Metadata=M) overlays explicit physical
    %   coordinates and units after import. DATA contains X, Metadata,
    %   Rows, Columns and Source with Engine, File, Bytes and SHA256.
    %   Source rows/columns refer to original input positions.
    %
    %   See also FeatureSchema, patworks.io.readSPC, patworks.io.readOPUS
    arguments
        file {mustBeTextScalar}
        options.Engine {mustBeTextScalar,mustBeMember(options.Engine, ...
            ["native","plstoolbox"])} = "native"
        options.Method {mustBeTextScalar} = "auto"
        options.Metadata (1,1) {mustBeA(options.Metadata,'struct')} = struct()
        options.MissingVariables {mustBeTextScalar,mustBeMember(options.MissingVariables,["exclude","error","keep"])}="exclude"
        options.MaxBytes (1,1) {mustBeNumeric,mustBeReal,mustBeFinite,mustBePositive}=1073741824
        options.Block {mustBeTextScalar}=""
        options.SingleChannel {mustBeTextScalar,mustBeMember(options.SingleChannel,["any","sample","reference"])}="any"
        options.SortByTime (1,1) {mustBeA(options.SortByTime,'logical')}=false
    end
    if options.Engine~="native"
        error('patworks:NativeOnly', ...
            'The external import engine is retired. Use Engine="native" with the native spectral readers.');
    end
    file=string(file);
    if ~isfile(file)
        error('patworks:integration:ImportFileMissing','Input file does not exist: %s.',file);
    end
    file=patworks.internal.canonicalPath(file);
    engine=string(options.Engine); method=string(options.Method);
    metadata=struct();
    if engine=="native"
        [~,~,extension]=fileparts(file);
        format="";
        if ismember(lower(string(extension)),[".mrspectra",".json"]),format="mrspectra";
        elseif strcmpi(extension,'.spc'),format="spc";
        elseif strcmpi(extension,'.opus') || ~isempty(regexp(extension,'^\.\d+$','once')),format="opus";end
        if ismember(lower(method),["mrspectra","spc","opus"]),format=lower(method);end
        if format~=""
            switch format
                case "mrspectra"
                    result=patworks.io.readMRSpectra(file,MissingVariables=options.MissingVariables,MaxBytes=options.MaxBytes);
                case "spc"
                    result=patworks.io.readSPC(file,MaxBytes=options.MaxBytes,SortByTime=options.SortByTime);
                case "opus"
                    result=patworks.io.readOPUS(file,Block=options.Block,SingleChannel=options.SingleChannel,MaxBytes=options.MaxBytes);
            end
            if format~="mrspectra"
                bad=any(~isfinite(result.X),1);result.MissingVariables=string(options.MissingVariables);
                if any(bad) && options.MissingVariables=="error",error('patworks:io:NonfiniteVariables','Input contains nonfinite spectral variables.');end
                if options.MissingVariables=="exclude"
                    result.X=result.X(:,~bad);result.Columns=result.Columns(~bad);
                    result.Metadata.XAxis=result.Metadata.XAxis(~bad);
                    if isempty(result.Columns),error('patworks:io:NoVariables','No finite spectral variables remain.');end
                end
                result.ExcludedVariables=find(bad);
            end
            fields=fieldnames(options.Metadata);
            for index=1:numel(fields),result.Metadata.(fields{index})=options.Metadata.(fields{index});end
            if isfield(result.Metadata,'FeatureNames') && numel(result.Metadata.FeatureNames)~=size(result.X,2) || ...
                    isfield(result.Metadata,'XAxis') && numel(result.Metadata.XAxis)~=size(result.X,2)
                error('patworks:integration:ImportMetadata','Imported coordinates/labels must match the data width.');
            end
            return
        end
        if ~ismember(lower(string(extension)),[".csv",".tsv",".txt"])
            error('patworks:integration:UnsupportedImportFormat', ...
                'Native import supports numeric text, MRSpectra, SPC and OPUS. Select an explicit Method for unconventional extensions.');
        end
        imported=readtable(file,TextType="string",VariableNamingRule="preserve");
        numeric=varfun(@isnumeric,imported,OutputFormat="uniform");
        if ~all(numeric)
            error('patworks:integration:NonNumericSpectra', ...
                'Every imported spectral column must be numeric.');
        end
        X=patworks.internal.matrix(table2array(imported));
        metadata.FeatureNames=string(imported.Properties.VariableNames);
        rows=(1:size(X,1)).'; columns=1:size(X,2);
    end
    fields=fieldnames(options.Metadata);
    for index=1:numel(fields)
        metadata.(fields{index})=options.Metadata.(fields{index});
    end
    if isfield(metadata,'FeatureNames') && numel(metadata.FeatureNames)~=size(X,2) || ...
            isfield(metadata,'XAxis') && numel(metadata.XAxis)~=size(X,2)
        error('patworks:integration:ImportMetadata','Imported coordinates/labels must match the data width.');
    end
    details=dir(file);
    source=struct('Engine',engine,'Method',method,'File',file, ...
        'Bytes',details.bytes,'SHA256', ...
        patworks.internal.handoffFileHash(file));
    result=struct('X',X,'Metadata',metadata,'Rows',rows,'Columns',columns,'Source',source);
end
