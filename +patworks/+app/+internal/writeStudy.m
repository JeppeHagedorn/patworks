function folder = writeStudy(folder, files, manifest)
    %writeStudy - Publish a study bundle into a new or empty folder, manifest last
    %   FOLDER = patworks.app.internal.writeStudy(FOLDER) only checks the
    %   destination: a file, or a folder that holds anything, is refused
    %   (patworks:app:StudyExists). Nothing is created.
    %
    %   FOLDER = patworks.app.internal.writeStudy(FOLDER, FILES, MANIFEST)
    %   writes the struct array FILES (Path relative to the bundle with
    %   "/" separators, Kind "text", "mat" or "table", Value, Role,
    %   Optional) into a temporary sibling folder, adds the path, size and
    %   SHA-256 of every file to MANIFEST.Files (an optional file that
    %   cannot be written is listed in MANIFEST.Omitted instead), writes
    %   manifest.json last and renames the folder to FOLDER (its absolute
    %   path is returned; a missing parent folder is made). On any failure
    %   the temporary folder is deleted and FOLDER is left as it was
    %   (patworks:app:StudyWrite), so no half bundle has a manifest.
    %
    %   See also patworks.app.WorkflowState/exportStudy, patworks.app.replayStudy
    arguments
        folder {mustBeTextScalar, mustBeNonzeroLengthText}
        files struct = struct('Path', {}, 'Kind', {}, 'Value', {}, 'Role', {}, 'Optional', {})
        manifest struct = struct()
    end
    folder = regexprep(string(folder), '(?<=.)[\\/]+$', '');
    assertAvailable(folder);
    if nargin < 2
        return   % only checked: nothing is created yet
    end
    [parent, name, ext] = fileparts(folder);
    if strlength(parent) == 0
        parent = string(pwd);
    end
    if ~isfolder(parent)
        [ok, message] = mkdir(parent);
        if ~ok
            error('patworks:app:StudyWrite', 'Cannot create the folder %s: %s', parent, message);
        end
    end
    entries = dir(parent);
    parent = string(entries(1).folder);
    folder = fullfile(parent, name + ext);

    stage = string(tempname(parent));
    [ok, message] = mkdir(stage);
    if ~ok
        error('patworks:app:StudyWrite', 'Cannot create a temporary folder next to %s: %s', folder, message);
    end
    cleanup = onCleanup(@() discard(stage));
    listed = struct('Path', {}, 'Bytes', {}, 'SHA256', {}, 'Role', {});
    omitted = strings(1, 0);
    if isfield(manifest, 'Omitted')
        omitted = reshape(string(manifest.Omitted), 1, []);
    end
    for k = 1:numel(files)
        entry = files(k);
        target = fullfile(stage, replace(string(entry.Path), "/", filesep));
        try
            writeOne(target, entry);
        catch cause
            if isfile(target)
                delete(target);
            end
            if entry.Optional
                omitted(end+1) = string(entry.Path) + ": not written (" + string(cause.message) + ")"; %#ok<AGROW>
                continue
            end
            error('patworks:app:StudyWrite', 'Cannot write %s of the study: %s', entry.Path, cause.message);
        end
        info = dir(target);
        listed(end+1) = struct('Path', string(entry.Path), 'Bytes', info.bytes, ... %#ok<AGROW>
            'SHA256', patworks.internal.handoffFileHash(target), 'Role', string(entry.Role));
    end
    manifest.Omitted = omitted;
    manifest.Files = listed;
    try
        writelines(string(jsonencode(manifest, PrettyPrint=true)), fullfile(stage, "manifest.json"), ...
            Encoding="UTF-8");
    catch cause
        error('patworks:app:StudyWrite', 'Cannot write manifest.json of the study: %s', cause.message);
    end
    assertAvailable(folder);
    existed = isfolder(folder);
    if existed
        rmdir(folder);   % empty (checked above)
    end
    [ok, message] = movefile(stage, folder);
    if ~ok
        if existed && ~isfolder(folder)
            mkdir(folder);
        end
        error('patworks:app:StudyWrite', 'Cannot move the study into %s: %s', folder, message);
    end
    clear cleanup
end

function writeOne(target, entry)
    folder = fileparts(target);
    if ~isfolder(folder)
        [ok, message] = mkdir(folder);
        if ~ok
            error('patworks:app:StudyWrite', '%s', message);
        end
    end
    switch string(entry.Kind)
        case "text"
            writelines(reshape(string(entry.Value), [], 1), target, Encoding="UTF-8");
        case "mat"
            contents = entry.Value; %#ok<NASGU> saved by name
            save(char(target), '-struct', 'contents');
        otherwise   % table
            % The CSV header names the RPD denominator (writetable drops
            % VariableDescriptions).
            writetable(patworks.internal.csvReadyTable(entry.Value), target, ...
                'WriteRowNames', ~isempty(entry.Value.Properties.RowNames));
    end
end

function assertAvailable(folder)
    if isfile(folder) || (isfolder(folder) && ...
            any(~ismember(string({dir(folder).name}), [".", ".."])))
        error('patworks:app:StudyExists', ['%s already holds files: a study is only written into a ' ...
            'new or empty folder, so an earlier study is never overwritten. Choose another folder.'], folder);
    end
end

function discard(stage)
    if isfolder(stage)
        rmdir(stage, 's');
    end
end
