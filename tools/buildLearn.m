function report = buildLearn
    %buildLearn - Build and execute the three Learn live walkthroughs
    %   REPORT = buildLearn checks each readable source script, creates its
    %   MATLAB MLX companion, executes and saves inline outputs,
    %   and exports HTML previews under artifacts/learn. Source figures and
    %   a JSON execution report are saved there too.
    %
    %   Run this developer build in a dedicated MATLAB batch session.
    %   Live Editor execution uses the base workspace. The conversion uses
    %   the installed Live Editor conversion API; ordinary tutorial use needs only
    %   the generated MLX files and the PATworks package on the path.
    %
    %   See also export, run, setup
    root = fileparts(fileparts(mfilename('fullpath')));
    folder = fullfile(root,'examples','learn');
    output = fullfile(root,'artifacts','learn');
    if ~isfolder(output), mkdir(output); end
    originalPath = path;
    originalVisibility = get(groot,'DefaultFigureVisible');
    originalFigures = findall(groot,'Type','figure');
    originalStream = RandStream.getGlobalStream();
    originalState = originalStream.State;
    cleanup = onCleanup(@() restoreSession(originalPath,originalVisibility, ...
        originalFigures,originalStream,originalState)); %#ok<NASGU>
    addpath(root);
    set(groot,'DefaultFigureVisible','off');
    names = ["exploreDatasets","glucoseMonitoring","coffeeClassification"];
    titles = ["Explore the spectroscopy datasets", ...
        "Glucose monitoring with PLS","Classify coffee origins with PLS-DA"];
    sourcePages = ["datasets","pls_regression","pls_classification"];
    row = struct('Name',"",'Source',"",'LiveScript',"",'HTML',"", ...
        'SourceStatus',"pending",'LiveStatus',"pending", ...
        'SourceSeconds',0,'LiveSeconds',0,'FigureCount',0, ...
        'FigureFiles',strings(0,1),'Metrics',struct(), ...
        'SourceSHA256',"",'LiveSHA256',"",'LiveFigureCount',0, ...
        'LiveMinimumFigureWidth',0, ...
        'SourceAnalysis',struct([]),'Error',"");
    report = struct('Status',"started", ...
        'DateUTC',string(datetime('now',TimeZone='UTC')), ...
        'MATLABVersion',version,'Release',version('-release'), ...
        'Website',"https://chemotools.org/learn/index.html", ...
        'Walkthroughs',repmat(row,numel(names),1));
    reportFile = fullfile(output,'report.json');
    writeReport(reportFile,report);
    for index=1:numel(names)
        name = names(index);
        record = row;
        record.Name = name;
        source = fullfile(folder,'source',name+".m");
        liveFile = fullfile(folder,name+".mlx");
        htmlFile = fullfile(output,name+".html");
        record.Source = "examples/learn/source/"+name+".m";
        record.LiveScript = "examples/learn/"+name+".mlx";
        record.HTML = "artifacts/learn/"+name+".html";
        try
            disp("Checking source: "+name);
            record.SourceSHA256 = fileHash(source);
            record.SourceAnalysis = checkcode(char(source),'-id');
            started = tic;
            [result,images] = runSource(char(source),output,char(name));
            record.SourceSeconds = toc(started);
            record.SourceStatus = "passed";
            record.Metrics = result.Metrics;
            record.FigureCount = numel(images);
            record.FigureFiles = images;
            report.Walkthroughs(index) = record;
            writeReport(reportFile,report);
            disp("Building live outputs: "+name);
            prepared = prepareSource(source,output,name,titles(index),sourcePages(index));
            matlab.internal.liveeditor.openAndSave(char(prepared),char(liveFile));
            evalin('base','clear learnResult');
            started = tic;
            matlab.internal.liveeditor.executeAndSave(char(liveFile));
            record.LiveSeconds = toc(started);
            liveResult = evalin('base','learnResult');
            assert(strcmp(liveResult.Status,'passed'), ...
                'patworks:learn:LiveResult','Live execution did not finish.');
            assert(isequaln(result.Metrics,liveResult.Metrics), ...
                'patworks:learn:LiveMismatch', ...
                'Source and live metrics must match.');
            [record.LiveFigureCount,record.LiveMinimumFigureWidth] = ...
                checkSavedOutputs(liveFile,record.FigureCount);
            export(char(liveFile),char(htmlFile),Run=false, ...
                OpenExportedFile=false,Caching=false);
            assert(isfile(liveFile) && isfile(htmlFile), ...
                'patworks:learn:MissingArtifact','Live export is missing.');
            record.LiveSHA256 = fileHash(liveFile);
            assert(record.SourceSHA256==fileHash(source), ...
                'patworks:learn:SourceChanged','Source changed during the build.');
            record.LiveStatus = "passed";
            disp("Completed: "+name);
        catch exception
            if record.SourceStatus=="pending", record.SourceStatus="failed"; end
            if record.LiveStatus=="pending", record.LiveStatus="failed"; end
            record.Error = string(getReport(exception,'extended', ...
                'hyperlinks','off'));
            disp(record.Error);
        end
        closeCreatedFigures(originalFigures);
        report.Walkthroughs(index) = record;
        writeReport(reportFile,report);
    end
    passed = arrayfun(@(entry) entry.SourceStatus=="passed" && ...
        entry.LiveStatus=="passed",report.Walkthroughs);
    report.Passed = sum(passed);
    report.Failed = sum(~passed);
    report.Status = "passed";
    if ~all(passed), report.Status="failed"; end
    writeIndex(output,report,titles);
    writeReport(reportFile,report);
    assert(all(passed),'patworks:learn:BuildFailed', ...
        'Some Learn walkthroughs failed; see artifacts/learn/report.json.');
end

function prepared = prepareSource(source,output,name,titleText,pageName)
    text = fileread(source);
    firstSection = regexp(text,'(?m)^%%[^\r\n]*','start','once');
    assert(~isempty(firstSection),'patworks:learn:Sections','Source needs sections.');
    preamble = splitlines(string(text(1:firstSection-1)));
    assert(all(strlength(strtrim(preamble))==0 | startsWith(strtrim(preamble),'%')), ...
        'patworks:learn:Preamble','Only comments can precede the first section.');
    body = text(firstSection:end);
    endOfHeading = regexp(body,'\r?\n','start','once');
    body = body(endOfHeading:end);
    header = "%% "+titleText+newline+ ...
        "% MATLAB adaptation of <https://chemotools.org/learn/"+pageName+ ...
        ".html the original chemotools Learn walkthrough>."+newline;
    sourceFolder = fullfile(output,'sources');
    if ~isfolder(sourceFolder), mkdir(sourceFolder); end
    prepared = fullfile(sourceFolder,name+".m");
    writelines(header+string(body),prepared);
end

function [count,minimumWidth] = checkSavedOutputs(fileName,expectedFigures)
    [count,minimumWidth]=buildSupport.liveOutputs(fileName,expectedFigures,false);
end

function value=fileHash(file)
    value=patworks.internal.handoffFileHash(file);
end

function writeIndex(output,report,titles)
    lines = ["<!doctype html><html lang=""en""><meta charset=""utf-8"">"; ...
        "<title>PATworks MATLAB Learn</title>"; ...
        "<style>body{font:17px system-ui;max-width:900px;margin:3rem auto;padding:0 1rem;line-height:1.6}a{color:#0966ab}article{border-top:1px solid #ccd5df;padding:1rem 0}img{max-width:100%}</style>"; ...
        "<h1>PATworks MATLAB Learn</h1><p>MATLAB live walkthroughs with saved outputs. Open a preview below, or open its .mlx companion in MATLAB.</p>"];
    for index=1:numel(report.Walkthroughs)
        record = report.Walkthroughs(index);
        lines(end+1) = "<article><h2>"+titles(index)+"</h2><p>Source: "+ ...
            record.SourceStatus+"; live: "+record.LiveStatus+"; figures: "+record.LiveFigureCount+".</p>";
        lines(end+1) = "<a href="""+record.Name+".html"">Read the executed walkthrough</a>";
        if ~isempty(record.FigureFiles)
            [~,stem,extension] = fileparts(record.FigureFiles(1));
            lines(end+1) = "<p><img alt="""+titles(index)+" preview"" src="""+stem+extension+"""></p>";
        end
        lines(end+1) = "</article>";
    end
    lines(end+1) = "<p>These examples demonstrate the workflows on small bundled datasets; validation scope is described in each tutorial.</p></html>";
    writelines(lines,fullfile(output,'index.html'));
end

function [result,images] = runSource(sourceFile,output,name)
    originalPath = path;
    originalVisibility = get(groot,'DefaultFigureVisible');
    originalFigures = findall(groot,'Type','figure');
    originalStream = RandStream.getGlobalStream();
    originalState = originalStream.State;
    cleanup = onCleanup(@() restoreSession(originalPath,originalVisibility, ...
        originalFigures,originalStream,originalState)); %#ok<NASGU>
    run(sourceFile);
    assert(exist('learnResult','var')==1 && ...
        isstruct(learnResult) && strcmp(learnResult.Status,'passed'), ...
        'patworks:learn:SourceResult','Walkthrough did not finish.');
    assert(isequal(RandStream.getGlobalStream(),originalStream) && ...
        isequal(originalStream.State,originalState), ...
        'patworks:learn:RNGChanged','Walkthrough changed the global RNG.');
    assert(all(isgraphics(originalFigures)), ...
        'patworks:learn:FigureClosed','Walkthrough closed an existing figure.');
    assert(strcmp(path,originalPath), ...
        'patworks:learn:PathChanged','Walkthrough changed the MATLAB path.');
    result = learnResult;
    created = setdiff(findall(groot,'Type','figure'),originalFigures);
    images = strings(numel(created),1);
    for imageIndex=1:numel(created)
        fileName = sprintf('%s_%02d.png',name,imageIndex);
        exportgraphics(created(imageIndex),fullfile(output,fileName),Resolution=120);
        images(imageIndex) = "artifacts/learn/"+fileName;
    end
end

function writeReport(fileName,report)
    writelines(string(jsonencode(report,PrettyPrint=true)),fileName);
end

function closeCreatedFigures(originalFigures)
    created = setdiff(findall(groot,'Type','figure'),originalFigures);
    if ~isempty(created), delete(created); end
end

function restoreSession(originalPath,visibility,figures,stream,state)
    closeCreatedFigures(figures);
    path(originalPath);
    set(groot,'DefaultFigureVisible',visibility);
    RandStream.setGlobalStream(stream);
    stream.State = state;
end
