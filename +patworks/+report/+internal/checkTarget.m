function place = checkTarget(target, kind, formats, overwrite)
    %checkTarget - Validate the target of a report before the report is built
    %   PLACE = checkTarget(TARGET,KIND,FORMATS,OVERWRITE) says where
    %   Report/save writes and refuses a target it cannot write to. The
    %   report functions call it before they compute anything, so that a
    %   wrong name costs no work.
    %
    %   KIND is "folder" (TARGET is a folder whatever its name), "file"
    %   (TARGET needs an extension of a report format) or "auto" (a last path
    %   part without extension is a folder). FORMATS is the Format option; an
    %   empty one means html and json for a folder and the format of the
    %   extension for a file. OVERWRITE allows existing files and a folder
    %   that is not empty.
    %
    %   PLACE is a struct:
    %       IsFolder         - the folder layout is written
    %       Formats          - row of "html", "json", "md", "pdf"
    %       IsFilled         - TARGET is a folder that is not empty (OVERWRITE is true)
    %       Folder, BaseName - file target: its folder and name without extension
    %       Files            - file target: struct with the path of each format
    %
    %   Errors: patworks:report:Target (no target), patworks:report:Format (a
    %   file with another extension), patworks:report:Exists (a file of the
    %   folder's name, a folder that is not empty or an existing output file).
    if ismissing(target) || strlength(target) == 0
        error('patworks:report:Target', 'Supply an output file or folder.');
    end
    [folder, baseName, extension] = fileparts(target);
    extension = lower(extension);
    isFolder = kind == "folder" || (kind == "auto" && extension == "");
    formats = reshape(formats, 1, []);
    if isFolder
        if isempty(formats)
            formats = ["html", "json"];
        end
    else
        extensionFormat = formatOf(extension, kind);   % also validates the extension
        if isempty(formats)
            formats = extensionFormat;
        end
    end
    formats = unique(formats, 'stable');
    place = struct('IsFolder', isFolder, 'Formats', formats, 'IsFilled', false, ...
        'Folder', "", 'BaseName', "", 'Files', struct());

    if isFolder
        if isfile(target)
            error('patworks:report:Exists', 'A file named %s exists; choose a folder name.', target);
        end
        if isfolder(target)
            listing = dir(target);
            place.IsFilled = ~isempty(setdiff({listing.name}, {'.', '..'}));
        end
        if place.IsFilled && ~overwrite
            error('patworks:report:Exists', ...
                'Folder %s is not empty; choose a new folder or set Overwrite=true.', target);
        end
        return
    end

    if strlength(folder) == 0
        folder = string(pwd);
    end
    files = struct('html', fullfile(folder, baseName + ".html"), 'json', fullfile(folder, baseName + ".json"), ...
        'md', fullfile(folder, baseName + ".md"), 'pdf', fullfile(folder, baseName + ".pdf"));
    if extension == ".htm"
        files.html = fullfile(folder, baseName + extension);
    end
    place.Folder = folder;
    place.BaseName = baseName;
    place.Files = files;
    if ~overwrite
        for fmt = formats
            file = files.(fmt);
            if isfile(file) || isfolder(file)
                error('patworks:report:Exists', ...
                    '%s exists; choose another name or set Overwrite=true.', file);
            end
        end
    end
end

function fmt = formatOf(extension, kind)
    switch extension
        case {".html", ".htm"}
            fmt = "html";
        case ".json"
            fmt = "json";
        case ".md"
            fmt = "md";
        case ".pdf"
            fmt = "pdf";
        otherwise
            if kind == "file"
                error('patworks:report:Format', ...
                    ['A report file needs the extension .html, .json, .md or .pdf; got "%s". Name a ' ...
                    'folder with OutputFolder=, or with TargetKind="folder" in save.'], extension);
            end
            error('patworks:report:Format', ...
                ['Save to a .html, .json, .md or .pdf file, or to a folder (no extension, or ' ...
                'TargetKind="folder"); got "%s".'], extension);
    end
end
