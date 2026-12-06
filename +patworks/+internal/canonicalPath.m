function value=canonicalPath(pathText)
    %canonicalPath - Resolve existing ancestors and absolute local paths
    %   VALUE = canonicalPath(PATH) also accepts a new file or folder below
    %   an existing ancestor using R2026b resolveFilePath.
    %
    %   See also resolveFilePath, fullfile
    arguments
        pathText {mustBeTextScalar}
    end
    value=string(pathText);
    if strlength(value)==0
        error('patworks:io:InvalidPath','A nonempty local path is required.');
    end
    resolved=resolveFilePath(value,ResolveSymbolicLinks=true);
    if ~ismissing(resolved)
        value=string(resolved);return
    end
    [parent,leaf,extension]=fileparts(value);leaf=leaf+extension;
    if parent==value || strlength(leaf)==0
        error('patworks:io:InvalidPath','The path has no resolvable existing ancestor: %s',value);
    end
    if strlength(parent)==0,parent=string(pwd);end
    parent=patworks.internal.canonicalPath(parent);
    if leaf=="."
        value=parent;
    elseif leaf==".."
        value=string(fileparts(parent));
    else
        value=string(fullfile(parent,leaf));
    end
end
