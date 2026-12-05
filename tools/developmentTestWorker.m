function developmentTestWorker()
    %developmentTestWorker - Run queued workspace development checks
    %   developmentTestWorker processes JSON requests under artifacts and
    %   writes a separate JUnit/JSON result for every request. Tests and
    %   explicitly named development functions must resolve in this project.
    %   A shutdown request ends the worker; no user path is saved.
    %
    %   See also matlab.unittest.TestSuite, codeIssues
    root = fileparts(fileparts(mfilename('fullpath')));
    queue = fullfile(root,'artifacts','development_queue');
    if ~isfolder(queue), mkdir(queue); end
    addpath(root,fullfile(root,'tools'),fullfile(root,'examples'));
    set(groot,'DefaultFigureVisible','off');
    maxNumCompThreads(6);
    fprintf('DEVELOPMENT_WORKER_READY\n');
    idle = tic;
    while toc(idle)<7200
        markers = dir(fullfile(queue,'*.ready'));
        if isempty(markers), pause(.5); continue; end
        [~,order] = sort(string({markers.name}));
        marker = markers(order(1));
        [~,name] = fileparts(marker.name);
        markerFile = fullfile(queue,marker.name);
        movefile(markerFile,fullfile(queue,name+".running"));
        request = jsondecode(fileread(fullfile(queue,name+".json")));
        if string(request.Action)=="shutdown"
            fprintf('DEVELOPMENT_WORKER_STOPPED\n');
            return
        end
        try
            report = runRequest(root,queue,name,request);
        catch problem
            report = struct('Passed',false,'ErrorIdentifier',string(problem.identifier), ...
                'ErrorMessage',string(problem.message),'Details',string(getReport(problem,'extended')));
        end
        id = fopen(fullfile(queue,name+".result.json"),'w','n','UTF-8');
        if id<0, error('patworks:development:WriteReport','Cannot write job report.'); end
        fprintf(id,'%s\n',jsonencode(report,PrettyPrint=true));
        fclose(id);
        movefile(fullfile(queue,name+".running"),fullfile(queue,name+".done"));
        fprintf('DEVELOPMENT_JOB_DONE %s %d\n',name,report.Passed);
        idle = tic;
    end
end

function report = runRequest(root,queue,name,request)
    originalPath = path;
    originalFolder = pwd;
    originalStream = RandStream.getGlobalStream();
    originalState = originalStream.State;
    originalFigures = findall(groot,'Type','figure');
    cleanup = onCleanup(@() restoreSession(originalPath,originalFolder, ...
        originalStream,originalState,originalFigures)); %#ok<NASGU>
    cd(root);
    rehash path;
    report = struct('Action',string(request.Action), ...
        'DateUTC',string(datetime('now',TimeZone='UTC')));
    switch string(request.Action)
        case "tests"
            files = string(request.Files);
            suites = cell(1,numel(files));
            for index=1:numel(files)
                absolute = checkedFile(root,files(index),'tests');
                suites{index} = matlab.unittest.TestSuite.fromFile(absolute);
                if isempty(suites{index})
                    error('patworks:development:EmptySuite','Empty test class.');
                end
            end
            suite = [suites{:}];
            names = string({suite.Name});
            if numel(unique(names))~=numel(names)
                error('patworks:development:DuplicateCases','Duplicate test names.');
            end
            runner = matlab.unittest.TestRunner.withTextOutput;
            runner.addPlugin(matlab.unittest.plugins.XMLPlugin.producingJUnitFormat( ...
                fullfile(queue,name+".tests.xml")));
            results = runner.run(suite);
            report.Tests = numel(results);
            report.Successful = nnz([results.Passed]);
            report.Failed = nnz([results.Failed]);
            report.Incomplete = nnz([results.Incomplete]);
            report.Names = string({results.Name});
            report.FailedNames = string({results([results.Failed]).Name});
            expectedFailure = isfield(request,'ExpectedFailure') && request.ExpectedFailure;
            report.ExpectedFailure = expectedFailure;
            report.Passed = report.Incomplete==0 && ...
                (expectedFailure && report.Failed>0 || ~expectedFailure && report.Failed==0);
        case "analyze"
            files = string(request.Files);
            absolute = strings(size(files));
            for index=1:numel(files)
                absolute(index) = checkedFile(root,files(index),"");
            end
            issues = codeIssues(absolute,CodeAnalyzerConfiguration="factory");
            export(issues,fullfile(queue,name+".sarif"),FileFormat="sarif",SourceRoot=root);
            report.Errors = nnz(issues.Issues.Severity=="error");
            report.Warnings = nnz(issues.Issues.Severity=="warning");
            report.Passed = report.Errors==0;
        case "function"
            functionName = string(request.Function);
            if isempty(regexp(functionName,'^[A-Za-z]\w*$','once'))
                error('patworks:development:FunctionName','Use a development function name.');
            end
            resolved = string(which(char(functionName)));
            checkedFile(root,resolved,"");
            if ~startsWith(replace(resolved,'\','/'), ...
                    replace(string(root),'\','/')+["/tools/","/examples/"],IgnoreCase=ispc)
                error('patworks:development:FunctionScope','Development functions only.');
            end
            callable = str2func(char(functionName));
            binding = functions(callable);
            if ~strcmpi(string(binding.file),resolved)
                error('patworks:development:FunctionBinding','Provider binding differs.');
            end
            argumentsCell = {};
            if isfield(request,'Options')
                argumentsCell = namedargs2cell(request.Options);
            end
            report.Result = callable(argumentsCell{:});
            report.Passed = true;
        otherwise
            error('patworks:development:Action','Unknown development request.');
    end
end

function file = checkedFile(root,requested,subfolder)
    requested = string(requested);
    if isfile(requested)
        file = requested;
    else
        file = fullfile(root,requested);
    end
    [found,attributes] = fileattrib(file);
    if ~found || attributes.directory
        error('patworks:development:MissingFile','Requested workspace file is missing.');
    end
    file = string(attributes.Name);
    expected = replace(string(fullfile(root,subfolder)),'\','/');
    if ~startsWith(replace(file,'\','/'),expected+"/",IgnoreCase=ispc)
        error('patworks:development:FileScope','Requested file escapes its workspace scope.');
    end
end

function restoreSession(originalPath,originalFolder,stream,state,figures)
    delete(setdiff(findall(groot,'Type','figure'),figures));
    RandStream.setGlobalStream(stream);
    stream.State = state;
    cd(originalFolder);
    path(originalPath);
end
