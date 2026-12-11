function state = entry(name, description, kind, data, build)
    %entry - One gallery state: Name, Description, Kind, Data and Build
    %   STATE = appGallery.entry(NAME, DESCRIPTION, KIND, DATA, BUILD)
    %   returns the registry element that renderAppGallery reads; see
    %   appGalleryStates for the meaning of each field.
    %
    %   See also appGalleryStates
    state = struct('Name', string(name), 'Description', string(description), ...
        'Kind', string(kind), 'Data', data, 'Build', build);
end
