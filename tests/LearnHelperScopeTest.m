classdef LearnHelperScopeTest < matlab.unittest.TestCase
    %LearnHelperScopeTest - Run lesson bodies without file-local helpers
    properties (TestParameter)
        PublicStudySheet = { ...
            'beerPreprocessing','beerPLSCalibration','beerInnerRelations', ...
            'beerInfluenceDiagnostics','beerIntervalSelection', ...
            'beerSelectionStability','beerPredictionIntervals', ...
            'beerBootstrapUncertainty','beerPipelineScreening', ...
            'cornCalibrationTransfer','cornGLSWFiltering', ...
            'cornMultiblockFusion','fluorescenceMultiwayModels', ...
            'cornDeploymentMonitoring'}
    end
    methods (TestClassSetup)
        function addPackageRoot(testCase)
            root=fileparts(fileparts(mfilename('fullpath')));
            testCase.applyFixture(matlab.unittest.fixtures.PathFixture(root));
        end
    end
    methods (Test,TestTags={'Integration','Learn'})
        function publicStudyBodyDoesNotDependOnLocalScope(testCase,PublicStudySheet)
            verifyIndependentBody(testCase,PublicStudySheet);
        end
    end
    methods (Test,TestTags={'Learn'})
        function nativeDesignBodyDoesNotDependOnLocalScope(testCase)
            verifyIndependentBody(testCase,'experimentalDesignPlanning');
        end
    end
end

function verifyIndependentBody(testCase,name)
    scopeTestRoot=fileparts(fileparts(mfilename('fullpath')));
    scopeTestFile=fullfile(scopeTestRoot,'examples','learn','source', ...
        string(name)+".m");
    scopeTestBody=fileread(scopeTestFile);
    firstLocal=regexp(scopeTestBody,'(?m)^function(?:\s|$)','start','once');
    if ~isempty(firstLocal)
        scopeTestBody=scopeTestBody(1:firstLocal-1);
    end
    scopeTestPath=path; scopeTestFolder=pwd;
    scopeTestStream=RandStream.getGlobalStream();
    scopeTestState=scopeTestStream.State;
    scopeTestVisible=get(groot,'DefaultFigureVisible');
    scopeTestFigures=findall(groot,'Type','figure');
    testCase.addTeardown(@() restoreScopeEnvironment(scopeTestPath, ...
        scopeTestFolder,scopeTestStream,scopeTestState,scopeTestVisible, ...
        scopeTestFigures));
    set(groot,'DefaultFigureVisible','off');
    scopeTestSentinel=figure('Visible','off','Name','Independent scope sentinel');
    scopeTestSentinel.UserData="caller state";
    scopeTestBefore=findall(groot,'Type','figure');

    % EVAL runs only the executable script body. Its private function
    % declarations have deliberately not been supplied to this workspace.
    scopeTestResult=evaluateIndependentBody(scopeTestBody);
    scopeTestCreated=setdiff(findall(groot,'Type','figure'),scopeTestBefore);

    testCase.verifyEqual(string(scopeTestResult.Name),string(name));
    testCase.verifyEqual(string(scopeTestResult.Status),"passed");
    testCase.verifyEqual(path,scopeTestPath);
    testCase.verifyEqual(pwd,scopeTestFolder);
    testCase.verifySameHandle(RandStream.getGlobalStream(),scopeTestStream);
    testCase.verifyEqual(scopeTestStream.State,scopeTestState);
    testCase.verifyEqual(string(get(groot,'DefaultFigureVisible')),"off");
    testCase.verifyTrue(isgraphics(scopeTestSentinel));
    testCase.verifyEqual(scopeTestSentinel.UserData,"caller state");
    testCase.verifyGreaterThanOrEqual(numel(scopeTestCreated),1);
    testCase.verifyLessThanOrEqual(numel(scopeTestCreated),4);
    testCase.verifyTrue(all(isgraphics(scopeTestResult.Figures,'figure')));
    testCase.verifyEqual(numel(scopeTestResult.Figures),numel(scopeTestCreated));
    testCase.verifyTrue(all(ismember(scopeTestResult.Figures,scopeTestCreated)));
    testCase.verifyNotEmpty(jsonencode(scopeTestResult.Metrics));
end

function scopeTestResult=evaluateIndependentBody(scopeTestBody) %#ok<INUSD>
    scopeTestConsole=evalc('eval(scopeTestBody);'); %#ok<NASGU>
    assert(exist('learnResult','var')==1,'patworks:learn:MissingScopeResult', ...
        'The independent lesson body must produce learnResult.');
    scopeTestResult=learnResult;
end

function restoreScopeEnvironment(originalPath,folder,stream,state,visible,figures)
    created=setdiff(findall(groot,'Type','figure'),figures);
    if ~isempty(created), delete(created); end
    path(originalPath);
    cd(folder);
    RandStream.setGlobalStream(stream); stream.State=state;
    set(groot,'DefaultFigureVisible',visible);
end
