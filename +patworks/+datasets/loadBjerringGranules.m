function study=loadBjerringGranules(folder)
%loadBjerringGranules - Pair ambient and humidity-controlled granule spectra from MAT files
%   STUDY = patworks.datasets.loadBjerringGranules(FOLDER) reads Mathias
%   Bjerring's UCPH granule NIR study from four MAT files in FOLDER:
%   Granules_NIR_data_<state>.mat and Granules_API_reference_<state>.mat for
%   the states ambient_moisture and moisture_controlled. The files are not
%   bundled with PATworks and are read in place. Use it to compare a model
%   on the same vials measured at ambient and at controlled humidity.
%
%   Result:
%       Vials        - table: ID, Role ("Cal"/"Test", as supplied),
%                      Reference (API, % w/w) and HumidityCode
%       Ambient      - vial-by-variable spectra at ambient humidity
%       Controlled   - the same vials at controlled humidity
%       Wavenumber   - axis values
%       ScansPerVial - 3; each row is the mean of a vial's three scans
%       SourceFolder - FOLDER
%
%   Notes:
%       Both states must hold the same vials, references and axis, and each
%       vial exactly three scans; otherwise the loader errors.
%
%   Example:
%       folder = fullfile(tempdir, "granules");   % folder with the four study files
%       if isfile(fullfile(folder, "Granules_NIR_data_ambient_moisture.mat"))
%           study = patworks.datasets.loadBjerringGranules(folder);
%           disp(head(study.Vials))
%       end
%
%   See also patworks.datasets.load, patworks.datasets.loadStudy
    arguments
        folder (1,1) string
    end
    a=readView(folder,"ambient_moisture"); b=readView(folder,"moisture_controlled");
    if ~isequal(a.ID,b.ID) || ~isequal(a.Reference,b.Reference) || ...
            ~isequal(a.Axis,b.Axis) || ~all(ismember(b.Role,["Cal","Test"]))
        error('patworks:datasets:Pairing','Both states must identify the same vials, references and bands with explicit controlled Cal/Test roles.');
    end
    vials=table(b.ID,b.Role,b.Reference,b.Humidity,VariableNames=["ID","Role","Reference","HumidityCode"]);
    study=struct('Vials',vials,'Ambient',a.Mean,'Controlled',b.Mean,'Wavenumber',a.Axis, ...
        'ScansPerVial',3,'SourceFolder',folder);
end

function view=readView(folder,state)
    d=readVariable(folder,"Granules_NIR_data_"+state);
    reference=readVariable(folder,"Granules_API_reference_"+state);
    rows=d.include{1,1}(:); cols=d.include{2,1}(:)';
    labels=string(cellstr(d.label{1,1})); labels=strtrim(labels(rows));
    if isstruct(d)
        roleName=d.label{1,2,2}; roleLabels=d.label{1,1,2};
    else
        roleName=d.labelname{1,2}; roleLabels=d.label{1,2};
    end
    if ~strcmpi(strtrim(roleName),'Role'), error('patworks:granules:Role','Expected the named Role label set.'); end
    roles=string(strtrim(cellstr(roleLabels))); roles=roles(rows);
    tokens=regexp(cellstr(labels),'^(RH[^_]+)_(.+_v[0-9]+)\.([0-9]+)$','tokens','once');
    if any(cellfun(@isempty,tokens)), error('patworks:datasets:Identity','A scan label lacks humidity, vial or replicate identity.'); end
    key=string(cellfun(@(t)t{2},tokens,'UniformOutput',false));
    humidity=string(cellfun(@(t)t{1},tokens,'UniformOutput',false));
    replicate=cellfun(@(t)str2double(t{3}),tokens);
    [id,~,group]=unique(key);
    y=double(reference(rows)); y=y(:); X=patworks.internal.matrix(d.data(rows,cols));
    if ~all(isfinite(y)) || ~all(splitapply(@(v)isequal(sort(v),[0;1;2]),replicate,group)) || ...
            ~all(splitapply(@(v)all(v==v(1)),y,group)) || ...
            ~all(splitapply(@(v)all(v==v(1)),roles,group)) || ...
            ~all(splitapply(@(v)all(v==v(1)),humidity,group))
        error('patworks:datasets:Replicates','Each vial requires three distinct scans with common metadata.');
    end
    first=splitapply(@(v)v(1),(1:numel(y))',group);
    axis=double(d.axisscale{2,1}(cols));
    view=struct('ID',id,'Role',roles(first),'Reference',y(first),'Humidity',humidity(first), ...
        'Axis',axis(:)','Mean',splitapply(@(v)mean(v,1),X,group));
end

function value=readVariable(folder,name)
    file=fullfile(folder,name+".mat");
    if ~isfile(file), error('patworks:datasets:File','Missing study file %s.',file); end
    info=whos('-file',file,name);
    if isempty(info), error('patworks:datasets:Variable','Missing named variable %s.',name); end
    legacySpectrum=startsWith(name,"Granules_NIR_data_") && strcmp(info.class,'dataset');
    if legacySpectrum
        % Eigenvector and Statistics Toolbox both used the name dataset.
        % MATLAB can recover the saved Eigenvector fields as a structure.
        % Limit the two expected diagnostics to this legacy variable load.
        fieldState=warning('off','MATLAB:nonExistentField');
        objectState=warning('off','MATLAB:unknownObjectNowStruct');
        restore=onCleanup(@() warning([fieldState objectState])); %#ok<NASGU>
    end
    s=load(file,name);
    value=s.(name);
    if legacySpectrum && isstruct(value) && ...
            (~isscalar(value) || ~all(isfield(value,{'data','include','label','axisscale'})))
        error('patworks:datasets:DatasetLayout','Legacy dataset %s lacks the saved spectral fields.',name);
    end
end
