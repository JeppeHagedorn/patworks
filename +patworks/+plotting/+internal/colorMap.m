function map = colorMap(name)
    %colorMap - Return a named colormap as an RGB matrix
    %   Names: "viridis", "plasma", "inferno", "magma" (256-level, CC0;
    %   see third_party/COLORMAPS_NOTICE.txt), "tab10"/"tableau10",
    %   "vega10"/"tab10_classic" and "shap". An N-by-3 RGB matrix is
    %   returned unchanged.
    if isnumeric(name)
        if ~ismatrix(name) || size(name,2)~=3 || any(name(:)<0 | name(:)>1)
            error('patworks:plotting:InvalidColormap','Supply an RGB matrix with values in [0,1].');
        end
        map = double(name);
        return
    end
    persistent maps
    if isempty(maps)
        path = fullfile(fileparts(mfilename('fullpath')),'colormaps.json');
        if isfile(path)
            maps = jsondecode(fileread(path));
        else
            maps = struct;
        end
    end
    key = matlab.lang.makeValidName(char(name));
    if any(strcmpi(string(name),["tab10","tableau10"]))
        % Modern Tableau 10 (Stone 2016) aligned to PATworks semantic slots:
        % 1:#4E79A7 blue, 2:#F28E2B orange, 3:#59A14F green, 4:#E15759 red,
        % 5:#B07AA1 purple, 6:#9C755F brown, 7:#FF9DA7 pink, 8:#79706E grey,
        % 9:#EDC948 gold, 10:#76B7B2 teal.
        map = [78 121 167;242 142 43;89 161 79;225 87 89;176 122 161; ...
            156 117 95;255 157 167;121 112 110;237 201 72;118 183 178]/255;
    elseif any(strcmpi(string(name),["vega10","tab10_classic"]))
        map = [31 119 180;255 127 14;44 160 44;214 39 40;148 103 189; ...
            140 86 75;227 119 194;127 127 127;188 189 34;23 190 207]/255;
    elseif isfield(maps,key)
        map = maps.(key);
    elseif string(name)=="shap"
        map = linspace(0,1,256).' * ([255 0 81]-[0 139 251])/255 + [0 139 251]/255;
    else
        error('patworks:plotting:InvalidColormap','Unknown colormap: %s. Use viridis, plasma, inferno, magma, tab10, vega10, shap or an RGB matrix.',string(name));
    end
end
