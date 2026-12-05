function report=verifyFocusedDemo(options)
    %verifyFocusedDemo - Export an explicitly named development example
    %   REPORT = verifyFocusedDemo(DemoName=N) runs an example resolving
    %   inside this checkout, exports its figures and returns JSON data.
    %
    %   See also runDemos, exportgraphics
    arguments
        options.DemoName {mustBeTextScalar}
        options.DemoOptions (1,1) {mustBeA(options.DemoOptions,'struct')}=struct()
    end
    root=fileparts(fileparts(mfilename('fullpath')));
    originalPath=path; cleanup=onCleanup(@() path(originalPath)); %#ok<NASGU>
    addpath(root,fullfile(root,'examples'));
    name=char(options.DemoName);
    assert(~isempty(regexp(name,'^demo[A-Za-z0-9]+$','once')), ...
        'patworks:demo:Name','Use an explicit example name.');
    expected=fullfile(root,'examples',[name '.m']);
    assert(strcmpi(which(name),expected),'patworks:demo:Binding', ...
        'The example did not resolve to this workspace.');
    assert(~isfield(options.DemoOptions,'Visible'),'patworks:demo:Visibility', ...
        'The focused verifier owns figure visibility.');
    args=namedargs2cell(options.DemoOptions);
    result=feval(name,'Visible','off',args{:});
    assert(result.Status=="passed",'patworks:demo:Failed','Example did not pass.');
    folder=fullfile(root,'artifacts','next_stage_demos',name);
    if ~isfolder(folder), mkdir(folder); end
    figures=result.Figures; files=strings(numel(figures),1);
    for index=1:numel(figures)
        files(index)=fullfile(folder,sprintf('%s_%02d.png',name,index));
        exportgraphics(figures(index),files(index),Resolution=130);
    end
    report=struct('Name',string(name),'Passed',true,'Figures',files, ...
        'Metrics',result.Metrics,'Note',result.Note);
end
