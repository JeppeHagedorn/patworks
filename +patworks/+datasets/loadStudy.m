function data=loadStudy(name)
    %loadStudy - Load a bundled public study as a struct of plain arrays
    %   S = patworks.datasets.loadStudy(NAME) returns the study NAME ("beer",
    %   "iris", "corn", "dorrit", "tablets", "barley", "straw" or "glucose")
    %   as a struct of numeric arrays in the original layout, with author
    %   credit and provenance. Use it for the three-way "dorrit" tensor or when
    %   you need the original arrays; otherwise use patworks.datasets.load,
    %   which returns SpectralData with the split in Samples.Role.
    %
    %   Fields of every two-way study:
    %       X, y          - calibration spectra (rows = samples) and responses
    %       XTest, yTest  - the supplied test set (beer, tablets), else empty
    %       XAxis         - axis values, one per column of X
    %       Name, Task    - study name; "regression" or "classification"
    %       Authors, Citation, SourceURL, Provenance - data credit and terms
    %       SourceFile, ResourceSHA256 - bundled MAT file and its checksum
    %       OriginalRows, SampleIDs - which source rows were kept, and their IDs
    %   Study-specific fields:
    %       tablets  XTest2 (test set on instrument 2), TransferStandards
    %                (40 paired Primary/Secondary standards), Responses
    %                (weight, hardness, assay), ReferenceUncertainty (1.3 mg)
    %       corn     Blocks (m5, mp5, mp6), Responses (4); y is moisture
    %       barley, straw  XUnassayed, SampleIDs; barley GrowthLocation
    %       glucose  BatchID (1-5: five sets of batches, not batches),
    %                SampleIDs (start with the batch code; 58 occur twice).
    %                load returns the batches and each spectrum once
    %       iris     ClassValues, ClassNames, FeatureNames; XAxis is the
    %                1-based feature number 1:4 (the bundled file stores 0:3)
    %       dorrit   Task "multiway": Tensor, SampleMode, Axes and Responses
    %                (23 included samples)
    %
    %   Notes:
    %       Source terms and conversions are in third_party/PUBLIC_STUDIES_NOTICE.md.
    %       No vendor objects or downloaded code are executed.
    %
    %   Example:
    %       s = patworks.datasets.loadStudy("dorrit");
    %       disp(size(s.Tensor))
    %       b = patworks.datasets.loadStudy("beer");
    %       disp([size(b.X, 1), size(b.XTest, 1)])
    %
    %   See also patworks.datasets.load, patworks.datasets.loadCoffee,
    %       patworks.datasets.loadFermentationTrain
    arguments
        name {mustBeTextScalar}
    end
    name=string(name);
    if ~ismember(name,["beer","iris","corn","dorrit","tablets","barley","straw","glucose"])
        error('patworks:datasets:UnknownStudy', ...
            'Choose beer, iris, corn, dorrit, tablets, barley, straw or glucose.');
    end
    folder=fullfile(fileparts(mfilename('fullpath')),'data','studies');
    catalog=jsondecode(fileread(fullfile(folder,'catalog.json')));
    records=catalog.Studies;
    index=find(string({records.Name})==name,1);
    if isempty(index)
        error('patworks:datasets:StudyCatalog','The public study is missing from the bundled catalog.');
    end
    record=records(index);file=fullfile(folder,char(record.File));
    saved=load(file,'study');
    if ~isfield(saved,'study') || ~isstruct(saved.study) || ~isscalar(saved.study)
        error('patworks:datasets:StudyFormat','The bundled study must contain one numeric-data struct.');
    end
    data=struct('Name',name,'Task',string(record.Task),'X',[],'y',[], ...
        'XTest',[],'yTest',[],'XAxis',[],'ClassValues',[], ...
        'ClassNames',strings(0,1),'SourceFile',string(file), ...
        'Description',string(record.Description), ...
        'SplitDescription',string(record.SplitDescription));
    fields=fieldnames(saved.study);
    for k=1:numel(fields)
        data.(fields{k})=saved.study.(fields{k});
    end
    data.Name=name;data.Task=string(record.Task);data.SourceFile=string(file);
    data.Citation=string(record.Citation);data.SourceURL=string(record.SourceURL);
    data.Authors=reshape(string(record.Authors),1,[]);
    data.ResourceSHA256=string(record.SHA256);data.Provenance=record;
    for field=["ClassNames","SampleIDs","ValSampleIDs","TestSampleIDs","GrowthLocation"]
        if isfield(data,field),data.(field)=reshape(string(data.(field)),[],1);end
    end
    for field=["FeatureNames","FeatureUnits","ResponseNames","ResponseUnits","ModeNames","AxisUnits"]
        if isfield(data,field),data.(field)=reshape(string(data.(field)),1,[]);end
    end
    if data.Task=="multiway"
        if ~isfield(data,'Tensor') || ~isnumeric(data.Tensor) || ...
                ~isreal(data.Tensor) || ndims(data.Tensor)~=3 || ...
                any(~isfinite(data.Tensor),'all')
            error('patworks:datasets:StudyFormat','The study tensor must have three finite real numeric modes.');
        end
        data.Tensor=double(data.Tensor);n=size(data.Tensor,data.SampleMode);
        if numel(data.Axes)~=3
            error('patworks:datasets:StudyAxis','Three coordinate vectors are required.');
        end
        for mode=1:3
            if ~isnumeric(data.Axes{mode}) || ~isvector(data.Axes{mode}) || ...
                    numel(data.Axes{mode})~=size(data.Tensor,mode) || any(~isfinite(data.Axes{mode}))
                error('patworks:datasets:StudyAxis','Tensor coordinates must match their modes.');
            end
            data.Axes{mode}=double(reshape(data.Axes{mode},1,[]));
        end
    else
        data.X=patworks.internal.matrix(data.X);n=size(data.X,1);
        if ~isnumeric(data.y) || ~ismatrix(data.y) || ~isreal(data.y) || ...
                size(data.y,1)~=n || any(~isfinite(data.y),'all')
            error('patworks:datasets:StudyResponses','Study responses must align with observation rows.');
        end
        data.y=double(data.y);data.XAxis=double(reshape(data.XAxis,1,[]));
        if numel(data.XAxis)~=size(data.X,2) || any(~isfinite(data.XAxis))
            error('patworks:datasets:StudyAxis','Study coordinates must match observation columns.');
        end
        if name=="iris"
            % The bundled file stores the feature number 0-based (0:3);
            % PATworks indices are 1-based.
            data.XAxis=1:size(data.X,2);
        end
        if ~isempty(data.XTest)
            data.XTest=patworks.internal.matrix(data.XTest);
            if size(data.XTest,2)~=size(data.X,2) || ~isnumeric(data.yTest) || ...
                    size(data.yTest,1)~=size(data.XTest,1) || ...
                    size(data.yTest,2)~=size(data.y,2) || any(~isfinite(data.yTest),'all')
                error('patworks:datasets:StudyResponses','Supplied test spectra and responses must align.');
            end
            data.yTest=double(data.yTest);
        end
        if data.Task=="classification" && ...
                (numel(data.ClassValues)~=numel(data.ClassNames) || ...
                 ~all(ismember(data.y,data.ClassValues),'all'))
            error('patworks:datasets:StudyClasses','Class values and names must cover every label.');
        end
    end
    if isfield(data,'Responses') && ...
            (~isnumeric(data.Responses) || ~isreal(data.Responses) || ...
             size(data.Responses,1)~=n || any(~isfinite(data.Responses),'all'))
        error('patworks:datasets:StudyResponses','Study reference responses must align with included rows.');
    end
    if isfield(data,'OriginalRows')
        data.OriginalRows=double(reshape(data.OriginalRows,[],1));
        if numel(data.OriginalRows)~=n || any(data.OriginalRows<1 | fix(data.OriginalRows)~=data.OriginalRows)
            error('patworks:datasets:StudyRows','Original row identities must be positive integers for each row.');
        end
    end
end
