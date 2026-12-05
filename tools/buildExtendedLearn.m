function report=buildExtendedLearn(options)
    %buildExtendedLearn - Verify and build the extended Learn curriculum
    %   REPORT = buildExtendedLearn builds clean MATLAB live scripts and
    %   executes them before their readable source companions. It compares
    %   metrics across both routes. Executed outputs are recorded in
    %   artifacts/learn_extended and are excluded from distribution.
    %
    %   REPORT = buildExtendedLearn(OPTIONS) selects Names from the catalog.
    %   Run this developer tool in a dedicated MATLAB batch session. The
    %   Live Editor executes scripts in that session's base workspace.
    %
    %   See also buildLearn, export, run
    arguments
        options (1,1) struct=struct()
    end
    assert(~desktop('-inuse'),'patworks:learn:DedicatedBatch', ...
        'Build live documents in a dedicated MATLAB batch session.');
    root=fileparts(fileparts(mfilename('fullpath')));
    catalog=jsondecode(fileread(fullfile(root,'docs','LEARN_CURRICULUM.json')));
    allSheets=catalog.Sheets;
    sheets=allSheets;
    if isfield(options,'Names')
        requested=string(options.Names);
        assert(all(ismember(requested,string({sheets.Name}))), ...
            'patworks:learn:UnknownSheet','Use names from the curriculum catalog.');
        sheets=sheets(ismember(string({sheets.Name}),requested));
    end
    output=fullfile(root,'artifacts','learn_extended');
    executed=fullfile(output,'executed');
    if ~isfolder(executed), mkdir(executed); end
    buildPath=path; buildVisibility=get(groot,'DefaultFigureVisible');
    buildFigures=findall(groot,'Type','figure');
    buildStream=RandStream.getGlobalStream(); buildState=buildStream.State;
    cleanup=onCleanup(@() restoreBuild(buildPath,buildVisibility, ...
        buildFigures,buildStream,buildState)); %#ok<NASGU>
    set(groot,'DefaultFigureVisible','off');
    row=struct('Name',"",'Title',"",'Dataset',"",'Source',"", ...
        'LiveScript',"",'ExecutedLiveScript',"",'HTML',"", ...
        'SourceStatus',"pending",'LiveStatus',"pending",'LiveBeforeSource',false, ...
        'SourceSeconds',0,'LiveSeconds',0,'FigureCount',0, ...
        'LiveFigureCount',0,'LiveMinimumFigureWidth',0,'CleanFigureCount',0, ...
        'FigureFiles',strings(0,1), ...
        'Metrics',struct(),'SourceSHA256',"",'LiveSHA256',"", ...
        'ExecutedSHA256',"",'SourceAnalysis',struct([]),'Error',"");
    report=struct('Status',"started",'DateUTC', ...
        string(datetime('now',TimeZone='UTC')),'MATLABVersion',string(version), ...
        'Release',string(version('-release')),'ExecutionOrder',"live-before-source", ...
        'Sheets',repmat(row,numel(allSheets),1), ...
        'DistributionPolicy',"Clean MLX, readable source and credited public datasets; executed previews remain local.");
    reportFile=fullfile(output,'report.json');
    if isfield(options,'Names') && isfile(reportFile)
        previous=jsondecode(fileread(reportFile));
        assert(numel(previous.Sheets)==numel(allSheets) && ...
            isequal(sort(fieldnames(previous.Sheets)),sort(fieldnames(row))), ...
            'patworks:learn:PreviousReport','Rebuild the full curriculum first.');
        assert(isequal(string({previous.Sheets.Name}),string({allSheets.Name})), ...
            'patworks:learn:PreviousCatalog','The previous catalog differs.');
        report.Sheets=previous.Sheets;
    end
    writeJSON(reportFile,report);
    for index=1:numel(sheets)
        sheet=sheets(index); record=row;
        catalogIndex=find(string({allSheets.Name})==string(sheet.Name),1);
        record.Name=string(sheet.Name); record.Title=string(sheet.Title);
        record.Dataset=string(sheet.Dataset); record.Source=string(sheet.Source);
        record.LiveScript=string(sheet.LiveScript);
        source=fullfile(root,sheet.Source); live=fullfile(root,sheet.LiveScript);
        runLive=fullfile(executed,string(sheet.Name)+".mlx");
        html=fullfile(output,string(sheet.Name)+".html");
        record.ExecutedLiveScript="artifacts/learn_extended/executed/"+string(sheet.Name)+".mlx";
        record.HTML="artifacts/learn_extended/"+string(sheet.Name)+".html";
        try
            disp("Building and running live lesson before source: "+string(sheet.Name));
            record.SourceSHA256=hashFile(source);
            record.SourceAnalysis=checkcode(char(source),'-id');
            prepared=prepareSource(source,output,string(sheet.Name),string(sheet.Title));
            matlab.internal.liveeditor.openAndSave(char(prepared),char(live));
            record.CleanFigureCount=checkOutputs(live,0,true);
            record.LiveSHA256=hashFile(live);
            copyfile(live,runLive,'f');
            closeNewFigures(buildFigures);
            evalin('base','clear learnResult');
            started=tic;
            matlab.internal.liveeditor.executeAndSave(char(runLive));
            record.LiveSeconds=toc(started);
            liveResult=evalin('base','learnResult');
            assert(string(liveResult.Status)=="passed", ...
                'patworks:learn:LiveFailed','Live lesson did not finish.');
            record.LiveBeforeSource=true;
            [record.LiveFigureCount,record.LiveMinimumFigureWidth]= ...
                checkOutputs(runLive,numel(liveResult.Figures),false);
            export(char(runLive),char(html),Run=false, ...
                OpenExportedFile=false,Caching=false);
            record.ExecutedSHA256=hashFile(runLive);
            closeNewFigures(buildFigures);
            disp("Comparing independent readable source: "+string(sheet.Name));
            started=tic;
            [result,images]=runSource(source,output,string(sheet.Name));
            record.SourceSeconds=toc(started);
            record.SourceStatus="passed"; record.Metrics=result.Metrics;
            record.FigureFiles=images; record.FigureCount=numel(images);
            assert(isequaln(result.Metrics,liveResult.Metrics), ...
                'patworks:learn:LiveMismatch','Source/live metrics differ.');
            assert(record.FigureCount==numel(liveResult.Figures), ...
                'patworks:learn:LiveFigureMismatch','Source/live figure counts differ.');
            assert(record.SourceSHA256==hashFile(source), ...
                'patworks:learn:SourceChanged','Source changed during its build.');
            assert(record.LiveSHA256==hashFile(live), ...
                'patworks:learn:CleanChanged','Clean distribution copy was modified.');
            record.LiveStatus="passed";
        catch exception
            if record.SourceStatus=="pending", record.SourceStatus="not-run"; end
            record.LiveStatus="failed";
            record.Error=string(getReport(exception,'extended','hyperlinks','off'));
            disp(record.Error);
        end
        set(groot,'DefaultFigureVisible','off');
        closeNewFigures(buildFigures);
        report.Sheets(catalogIndex)=record; writeJSON(reportFile,report);
    end
    assert(all(arrayfun(@(entry) entry.SourceSHA256==hashFile(fullfile(root,entry.Source)), ...
        report.Sheets)),'patworks:learn:StaleSource', ...
        'A retained source changed; rebuild that sheet before accepting the report.');
    passed=arrayfun(@(item) item.SourceStatus=="passed" && ...
        item.LiveStatus=="passed",report.Sheets);
    report.Passed=sum(passed); report.Failed=sum(~passed);
    report.Status="passed";
    if ~all(passed), report.Status="failed"; end
    writeJSON(reportFile,report); writeIndex(output,report);
    assert(all(passed),'patworks:learn:BuildFailed', ...
        'Some extended lessons failed; see artifacts/learn_extended/report.json.');
end

function prepared=prepareSource(source,output,name,titleText)
    contents=fileread(source);
    section=regexp(contents,'(?m)^%%[^\r\n]*','start','once');
    assert(~isempty(section),'patworks:learn:Sections','A lesson needs sections.');
    preamble=strtrim(splitlines(string(contents(1:section-1))));
    assert(all(strlength(preamble)==0 | startsWith(preamble,'%')), ...
        'patworks:learn:Preamble','Executable code cannot precede the first section.');
    body=contents(section:end);
    lineEnd=regexp(body,'\r?\n','start','once');
    body=body(lineEnd:end);
    folder=fullfile(output,'sources');
    if ~isfolder(folder), mkdir(folder); end
    prepared=fullfile(folder,name+".m");
    writelines("%% "+titleText+newline+string(body),prepared);
end

function [result,images]=runSource(toolSource,toolOutput,toolName) %#ok<INUSD>
    toolPath=path; toolStream=RandStream.getGlobalStream(); toolState=toolStream.State;
    toolFigures=findall(groot,'Type','figure');
    toolSentinel=figure('Visible','off','Name','Learn build preservation check');
    toolCleanup=onCleanup(@() deleteIfValid(toolSentinel)); %#ok<NASGU>
    captured=evalc('run(toolSource);');
    assert(exist('learnResult','var')==1 && string(learnResult.Status)=="passed", ...
        'patworks:learn:SourceFailed','Source lesson did not finish.');
    assert(isequal(toolStream,RandStream.getGlobalStream()) && ...
        isequal(toolState,toolStream.State),'patworks:learn:StreamChanged', ...
        'A lesson changed the caller global random stream.');
    assert(strcmp(toolPath,path),'patworks:learn:PathChanged', ...
        'A lesson changed the caller MATLAB path.');
    assert(isgraphics(toolSentinel) && all(isgraphics(toolFigures)), ...
        'patworks:learn:FigureClosed','A lesson closed caller figures.');
    result=learnResult;
    figures=setdiff(findall(groot,'Type','figure'),[toolFigures;toolSentinel]);
    [~,order]=sort([figures.Number]); figures=figures(order);
    assert(numel(figures)>=1 && numel(figures)<=4, ...
        'patworks:learn:FigureCount','Each lesson needs one to four figures.');
    images=strings(numel(figures),1);
    for index=1:numel(figures)
        imageName=sprintf('%s_%02d.png',toolName,index);
        exportgraphics(figures(index),fullfile(toolOutput,imageName),Resolution=120);
        images(index)="artifacts/learn_extended/"+imageName;
    end
    writelines(string(captured),fullfile(toolOutput,toolName+"_source.log"));
end

function [count,minimumWidth]=checkOutputs(file,expected,clean)
    [count,minimumWidth]=buildSupport.liveOutputs(file,expected,clean);
end

function value=hashFile(file)
    value=patworks.internal.handoffFileHash(file);
end

function writeJSON(file,value)
    writelines(string(jsonencode(value,PrettyPrint=true)),file);
end
function writeIndex(folder,report)
    lines=["<!doctype html><html lang=""en""><meta charset=""utf-8"">"; ...
        "<title>Fifteen more PATworks Learn sheets</title>"; ...
        "<style>body{font:17px system-ui;max-width:1050px;margin:3rem auto;padding:0 1rem;line-height:1.6}article{border-top:1px solid #ccd5df;padding:1rem 0}img{max-width:100%}a{color:#31688e}</style>"; ...
        "<h1>Fifteen more PATworks Learn sheets</h1><p>Executed previews from the bundled public datasets. Open the clean .mlx files in MATLAB and run them with PATworks.</p>"];
    for index=1:numel(report.Sheets)
        item=report.Sheets(index);
        lines(end+1)="<article><h2>"+index+". "+item.Title+"</h2><p>"+ ...
            item.Dataset+"; source "+item.SourceStatus+"; live "+item.LiveStatus+".</p>";
        if item.LiveStatus=="passed"
            lines(end+1)="<p><a href="""+item.Name+".html"">Read executed lesson</a></p>";
            [~,stem,ext]=fileparts(string(item.FigureFiles(1)));
            lines(end+1)="<img alt="""+item.Title+""" src="""+stem+ext+""">";
        end
        lines(end+1)="</article>";
    end
    writelines([lines;"</html>"],fullfile(folder,'index.html'));
end
function deleteIfValid(handle)
    if isgraphics(handle), delete(handle); end
end
function closeNewFigures(original)
    created=setdiff(findall(groot,'Type','figure'),original);
    if ~isempty(created), delete(created); end
end
function restoreBuild(oldPath,visibility,figures,stream,state)
    closeNewFigures(figures); path(oldPath);
    set(groot,'DefaultFigureVisible',visibility);
    RandStream.setGlobalStream(stream); stream.State=state;
end
