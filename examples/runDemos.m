function report = runDemos(options)
    %runDemos - Execute small method demos and export reviewable figures
    %   REPORT = runDemos runs all method demos and
    %   saves a step-by-step HTML gallery, JSON report and PNGs under artifacts/demos.
    %
    %   REPORT = runDemos(Names=N) selects demo names, or "all" (default).
    %   REPORT = runDemos(OutputFolder=P,ExportFigures=false) changes output
    %   storage or skips PNG export. Visible and CloseFigures control figures.
    %   Demos pause interactively and narrate in batch. Set
    %   PauseBetweenSteps=false to skip narration and pauses.
    %
    %   Errors are recorded per demo; unsuccessful execution raises an error
    %   after writing the complete report. Optional missing dependencies are
    %   reported as skipped rather than replaced with another algorithm.
    %
    %   See also demoSNV, demoSupport.makeSpectra
    arguments
        options.Names = "all"
        options.OutputFolder {mustBeTextScalar} = ""
        options.Visible {mustBeMember(options.Visible,{'on','off'})} = demoSupport.defaultVisibility()
        options.ExportFigures (1,1) logical = true
        options.CloseFigures (1,1) logical = true
        options.PauseBetweenSteps = demoSupport.defaultStepMode()
    end
    examplesFolder = fileparts(mfilename('fullpath'));
    root = fileparts(examplesFolder);
    oldPath = path;
    pathCleanup = onCleanup(@() path(oldPath));
    addpath(root,examplesFolder);
    names = demoSupport.registeredDemos();
    selected = string(options.Names);
    if ~isscalar(selected) || selected~="all"
        if isempty(selected) || ~isvector(selected) || any(~ismember(selected,names))
            error('patworks:demos:UnknownDemo','Names must identify existing demo functions.');
        end
        names = unique(selected(:).','stable');
    end
    folder = string(options.OutputFolder);
    if strlength(folder)==0
        folder = fullfile(root,'artifacts','demos');
    end
    if ~isfolder(folder)
        mkdir(folder);
    end
    narrate = demoSupport.showSteps(options.PauseBetweenSteps);
    entries = cell(1,numel(names));
    for index=1:numel(names)
        name = names(index);
        figuresBefore = findall(groot,'Type','figure');
        started = tic;
        entry = struct('Name',name,'Status',"failed",'Seconds',0, ...
            'Metrics',struct(),'Note',"",'FigureFiles',strings(0,1), ...
            'ErrorIdentifier',"",'ErrorReport',"");
        entry.Steps = struct('Number',{},'Heading',{},'Question',{},'Code',{}, ...
            'Observations',{},'FigureFiles',{});
        inputHandles = gobjects(0,1);
        inputFiles = strings(0,1);
        recorder = struct('Mode',options.PauseBetweenSteps,'OnStep',@startStep, ...
            'OnObservation',@recordObservation);
        try
            if narrate
                fprintf('\n--- %s ---\n',name);
            end
            demoResult = feval(char(name),'Visible',options.Visible, ...
                'PauseBetweenSteps',recorder);
            entry.Metrics = demoResult.Metrics;
            entry.Note = demoResult.Note;
            handles = demoResult.Figures;
            for figureIndex=1:numel(handles)
                handle = handles(figureIndex);
                if ~options.ExportFigures || ~isgraphics(handle,'figure')
                    continue
                end
                previous = find(ismember(inputHandles,handle),1);
                if ~isempty(previous)
                    entry.FigureFiles(end+1,1) = inputFiles(previous);
                    continue
                end
                file = fullfile(folder,sprintf('%s_%02d.png',name,figureIndex));
                exportgraphics(handle,file,Resolution=110);
                entry.FigureFiles(end+1,1) = file;
                if ~isempty(entry.Steps)
                    entry.Steps(end).FigureFiles(end+1,1) = file;
                end
            end
            entry.Status = string(demoResult.Status);
        catch problem
            entry.ErrorIdentifier = string(problem.identifier);
            entry.ErrorReport = string(getReport(problem,'extended','hyperlinks','off'));
            fprintf(2,'%s failed: %s\n',name,problem.message);
        end
        entry.Seconds = toc(started);
        entries{index} = entry;
        if options.CloseFigures
            current = findall(groot,'Type','figure');
            created = current(~ismember(current,figuresBefore));
            close(created);
        end
    end
    records = [entries{:}];
    statuses = string({records.Status});
    report = struct('Release',version('-release'),'DemoCount',numel(records), ...
        'Passed',sum(statuses=="passed"),'Skipped',sum(statuses=="skipped"), ...
        'Failed',sum(statuses=="failed"),'Results',records);
    destination = fullfile(folder,'demo_report.json');
    fileID = fopen(destination,'w','n','UTF-8');
    if fileID<0
        error('patworks:demos:ReportWrite','Could not create the demo report.');
    end
    fileCleanup = onCleanup(@() fclose(fileID));
    fprintf(fileID,'%s\n',jsonencode(report,PrettyPrint=true));
    gallery = demoSupport.writeGallery(report,folder);
    fprintf('Demos: %d passed, %d skipped, %d failed. Report: %s\n', ...
        report.Passed,report.Skipped,report.Failed,destination);
    fprintf('Gallery: %s\n',gallery);
    assert(report.Failed==0,'patworks:demos:ExecutionFailed', ...
        'One or more demos failed; inspect the saved report.');

    function startStep(number,heading,question,code)
        entry.Steps(end+1) = struct('Number',number,'Heading',string(heading), ...
            'Question',string(question),'Code',string(code), ...
            'Observations',strings(0,1),'FigureFiles',strings(0,1));
    end

    function recordObservation(value)
        if isa(value,'matlab.ui.Figure')
            if options.ExportFigures
                step = entry.Steps(end);
                imageNumber = numel(step.FigureFiles)+1;
                destinationFile = fullfile(folder,sprintf('%s_step%02d_%02d.png', ...
                    name,step.Number,imageNumber));
                exportgraphics(value,destinationFile,Resolution=110);
                entry.Steps(end).FigureFiles(end+1,1) = destinationFile;
                if strcmp(value.Tag,'PATworksDemoInput')
                    inputHandles(end+1,1) = value;
                    inputFiles(end+1,1) = destinationFile;
                end
            end
        else
            entry.Steps(end).Observations(end+1,1) = value;
        end
    end
end
