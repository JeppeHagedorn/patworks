function pairs = discover(kind,typeFilter)
    %discover - Resolve deterministic catalog entries to unexecuted handles
    arguments
        kind
        typeFilter = []
    end
    persistent catalog
    if isempty(catalog)
        path = fullfile(fileparts(mfilename('fullpath')),'discovery.json');
        catalog = jsondecode(fileread(path));
    end
    entries = catalog.(kind);
    if ~isempty(typeFilter)
        if ~(ischar(typeFilter) || isstring(typeFilter) || iscellstr(typeFilter))
            error('patworks:utils:InvalidTypeFilter','Type filters must be strings.');
        end
        filters = string(typeFilter);
        filters = filters(:);
        allowed = ["classifier","regressor","cluster","transformer","selector","outlier"];
        if any(~ismember(filters,allowed))
            error('patworks:utils:InvalidTypeFilter','Unknown estimator type filter.');
        end
        mask = false(numel(entries),1);
        for index = 1:numel(entries)
            mask(index) = any(ismember(string(entries(index).types),filters));
        end
        entries = entries(mask);
    end
    pairs = cell(numel(entries),2);
    for index = 1:numel(entries)
        pairs{index,1} = entries(index).name;
        pairs{index,2} = str2func(entries(index).matlab);
    end
end
