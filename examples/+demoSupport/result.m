function output = result(name,figures,metrics,note)
    %RESULT - Collect a demo's numerical observations and figure handles
    %   OUTPUT = RESULT(NAME,FIGURES,METRICS,NOTE) returns a compact result
    %   for interactive use and the RUNDEMOS execution report.
    %
    %   See also runDemos
    arguments
        name {mustBeTextScalar}
        figures = gobjects(0)
        metrics (1,1) struct = struct()
        note {mustBeTextScalar} = ''
    end
    output = struct('Name',string(name),'Status',"passed", ...
        'Figures',reshape(figures,1,[]),'Metrics',metrics,'Note',string(note));
    fprintf('%s: %s\n',string(name),string(note));
end
