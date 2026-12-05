function report = verifyInnerRelationsDemo()
    %verifyInnerRelationsDemo - Export and verify the component-plot demo
    %   REPORT = verifyInnerRelationsDemo saves native PNG and SVG views
    %   under artifacts/inner_relations without touching preexisting figures.
    %
    %   See also demoInnerRelations, exportgraphics
    root = fileparts(fileparts(mfilename('fullpath')));
    originalPath = path;
    originalStream = RandStream.getGlobalStream(); state = originalStream.State;
    cleanup = onCleanup(@() restoreState(originalPath,originalStream,state)); %#ok<NASGU>
    addpath(root,fullfile(root,'examples'));
    output = fullfile(root,'artifacts','inner_relations');
    if ~isfolder(output), mkdir(output); end
    result = demoInnerRelations(Visible='off');
    owned = result.Figures;
    figureCleanup = onCleanup(@() close(owned)); %#ok<NASGU>
    assert(isequal(originalStream,RandStream.getGlobalStream()) && ...
        isequal(state,originalStream.State),'patworks:demos:RNGChanged', ...
        'The inner-relation demo changed the caller random stream.');
    files = strings(1,numel(owned));
    names = ["sequential_deflation","unit_response_directions"];
    for index=1:numel(owned)
        drawnow;
        files(index) = fullfile(output,names(index)+".png");
        exportgraphics(owned(index),files(index),Resolution=160);
        print(owned(index),fullfile(output,names(index)+".svg"),'-dsvg');
    end
    report = struct('Passed',true,'Metrics',result.Metrics, ...
        'Figures',files,'Description',result.Note);
    id = fopen(fullfile(output,'report.json'),'w','n','UTF-8');
    assert(id>=0,'patworks:demos:ReportWrite','Cannot write plot demo report.');
    fileCleanup = onCleanup(@() fclose(id)); %#ok<NASGU>
    fprintf(id,'%s\n',jsonencode(report,PrettyPrint=true));
end

function restoreState(originalPath,stream,state)
    RandStream.setGlobalStream(stream); stream.State = state;
    path(originalPath);
end
