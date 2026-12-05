function [result,console]=runSheet(name)
    %runSheet - Execute one readable sheet in an isolated function workspace
    root=fileparts(fileparts(fileparts(mfilename('fullpath'))));
    source=fullfile(root,'examples','learn','source',string(name)+".m");
    learnResult=struct();
    console=evalc('run(source);');
    result=learnResult;
end
