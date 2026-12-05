function result = writeReportFolder(output,writer)
    %writeReportFolder - Publish a complete report into a new or empty folder
    output = string(output);
    if ismissing(output) || strlength(output)==0
        error('patworks:integration:MissingReportFolder','Supply an explicit OutputFolder.');
    end
    if isfolder(output)
        output = absoluteDirectory(output);
    end
    [parent,name,ext] = fileparts(output);
    if parent=="", parent = string(pwd); end
    assertAvailable(output);
    if ~isfolder(parent)
        [ok,message] = mkdir(parent);
        if ~ok, error('patworks:integration:ReportWrite','%s',message); end
    end
    parent = absoluteDirectory(parent);
    output = fullfile(parent,name+ext);
    % Two writers targeting the same folder cannot publish over each other.
    lock = output+".patworks-write-lock";
    [ok,message,id] = mkdir(lock);
    if ~ok || ~isempty(id)
        error('patworks:integration:ReportBusy','Cannot reserve this report destination. %s',message);
    end
    unlock = onCleanup(@()removeFolder(lock,false));
    assertAvailable(output);
    stage = string(tempname(parent));
    [ok,message,id] = mkdir(stage);
    if ~ok || ~isempty(id), error('patworks:integration:ReportWrite','%s',message); end
    cleanup = onCleanup(@()discardStage(stage));
    result = writer(stage,output);
    assertAvailable(output);
    existed = isfolder(output);
    if existed, removeFolder(output,false); end
    try
        if ispc
            retryWindowsIO(@()publishWindows(stage,output));
        elseif usejava('jvm')
            java.nio.file.Files.move(java.io.File(char(stage)).toPath(), ...
                java.io.File(char(output)).toPath(),javaArray('java.nio.file.CopyOption',0));
        else
            [ok,message] = movefile(stage,output);
            if ~ok, error('patworks:integration:ReportWrite','%s',message); end
        end
    catch problem
        if existed && ~isfolder(output) && ~isfile(output), mkdir(output); end
        rethrow(problem);
    end
end

function folder = absoluteDirectory(folder)
    % dir provides the resolved folder even for an empty directory.
    entries = dir(folder);
    folder = string(entries(1).folder);
end

function assertAvailable(folder)
    if isfile(folder) || (isfolder(folder) && ...
            any(~ismember(string({dir(folder).name}),[".",".."])))
        error('patworks:integration:ReportFolderNotEmpty','Report output must be new or empty.');
    end
end

function discardStage(stage)
    if isfolder(stage), removeFolder(stage,true); end
end

function publishWindows(stage,output)
    % Same-volume Directory.Move never replaces a destination that appeared
    % after the reservation (including one created during a sync delay).
    try
        System.IO.Directory.Move(char(stage),char(output));
    catch problem
        if isfile(output) || isfolder(output)
            error('patworks:integration:ReportFolderNotEmpty', ...
                'The report destination appeared during publication.');
        end
        rethrow(problem);
    end
end

function removeFolder(folder,recursive)
    if ispc
        retryWindowsIO(@()System.IO.Directory.Delete(char(folder),recursive));
    elseif recursive
        rmdir(folder,'s');
    else
        rmdir(folder);
    end
end

function retryWindowsIO(operation)
    % Sync clients and indexers can briefly hold a file without share-delete
    % access. Retry access denied (5), sharing (32) and lock (33) violations.
    retryable = hex2dec('80070000') - 2^32 + [5 32 33];
    delays = [0.05 0.1 0.2 0.4 0.8 1.6 1.6];
    for attempt = 1:numel(delays)+1
        try
            operation();
            return
        catch problem
            if attempt > numel(delays) || ~isa(problem,'NET.NetException') || ...
                    ~ismember(double(problem.ExceptionObject.HResult),retryable)
                rethrow(problem);
            end
            pause(delays(attempt));
        end
    end
end
