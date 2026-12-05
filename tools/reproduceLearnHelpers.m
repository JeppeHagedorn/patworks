function report=reproduceLearnHelpers()
    %reproduceLearnHelpers - Execute a live lesson before its source script
    %   REPORT = reproduceLearnHelpers checks clean-session execution using
    %   a private copy. No original lesson or user MATLAB session is changed.
    %
    %   See also buildExtendedLearn, run
    root=fileparts(fileparts(mfilename('fullpath')));
    folder=fullfile(root,'artifacts','learn_helper_fix');
    if ~isfolder(folder), mkdir(folder); end
    source=fullfile(root,'examples','learn','beerPLSCalibration.mlx');
    target=fullfile(folder,'beerPLSCalibration.mlx');
    copyfile(source,target,'f');
    report=struct('Run',"live-before-source",'Passed',false,'Error',"");
    try
        matlab.internal.liveeditor.executeAndSave(target);
        result=evalin('base','learnResult');
        report.Passed=string(result.Status)=="passed";
    catch problem
        report.Error=string(getReport(problem,'extended','hyperlinks','off'));
        disp(report.Error);
    end
    writelines(string(jsonencode(report,PrettyPrint=true)),fullfile(folder,'fresh_reproduction.json'));
    disp(report);
end
