function [report,suite] = strictTestDiscovery(folder,options)
    %strictTestDiscovery - Require every test file to produce a valid suite
    %   REPORT = strictTestDiscovery(FOLDER) loads each recursive *Test.m
    %   file explicitly. Invalid files, empty suites and duplicate case
    %   names fail discovery. No tests are executed by this function.
    %
    %   REPORT = strictTestDiscovery(...,ReportFile=FILE) also writes the
    %   discovered file paths and case names to a JSON manifest.
    %   [REPORT,SUITE] also returns the validated suite for execution.
    %
    %   See also matlab.unittest.TestSuite.fromFile, buildtool
    arguments
        folder {mustBeTextScalar}
        options.ReportFile {mustBeTextScalar} = ""
    end
    files = dir(fullfile(folder,'**','*Test.m'));
    paths = sort(string(fullfile({files.folder},{files.name})));
    if isempty(paths)
        error('patworks:build:NoTests','No explicit test-class files were found.');
    end
    suites = cell(1,numel(paths));
    for index=1:numel(paths)
        suites{index} = matlab.unittest.TestSuite.fromFile(paths(index));
        if isempty(suites{index})
            error('patworks:build:EmptyTestClass', ...
                'Test file %s produced no tests.',paths(index));
        end
    end
    suite = [suites{:}];
    names = string({suite.Name}).';
    if numel(unique(names))~=numel(names)
        error('patworks:build:DuplicateTests','Discovered test-case names must be unique.');
    end
    report = struct('Files',paths,'TestFiles',numel(paths), ...
        'Tests',numel(names),'Names',names,'StrictDiscoveryPassed',true);
    destination = string(options.ReportFile);
    if destination~=""
        parent = fileparts(destination);
        if parent~="" && ~isfolder(parent), mkdir(parent); end
        id = fopen(destination,'w','n','UTF-8');
        if id<0
            error('patworks:build:ReportWriteFailed','Could not write test-discovery manifest.');
        end
        cleanup = onCleanup(@() fclose(id)); %#ok<NASGU>
        fprintf(id,'%s\n',jsonencode(report,PrettyPrint=true));
    end
end
