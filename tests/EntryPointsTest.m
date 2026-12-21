classdef EntryPointsTest < matlab.unittest.TestCase
    %EntryPointsTest - Verify qualified entry points and temporary paths

    properties (Access = private)
        ProjectRoot % Source package parent for this test session
        ShadowFolder % Controlled unqualified names in a scratch folder
    end

    methods (TestMethodSetup)
        function isolateSessionAndUnqualifiedNames(testCase)
            testCase.ProjectRoot = fileparts(fileparts(mfilename('fullpath')));
            originalPath = path;
            originalFolder = pwd;
            originalVisibility = get(groot,'DefaultFigureVisible');
            originalFigures = findall(groot,'Type','figure');
            originalStream = RandStream.getGlobalStream();
            originalState = originalStream.State;
            % Applied first, so the folder is removed after the session
            % (current folder and path) has been restored.
            shadow = testCase.applyFixture(matlab.unittest.fixtures.TemporaryFolderFixture).Folder;
            testCase.addTeardown(@() EntryPointsTest.restoreSession( ...
                originalPath,originalFolder,originalVisibility,originalFigures, ...
                originalStream,originalState));
            testCase.ShadowFolder = shadow;
            testCase.writeShadow('setup');
            testCase.writeShadow('GettingStarted');
            cd(testCase.ShadowFolder);
            addpath(testCase.ProjectRoot);
            examples = fullfile(testCase.ProjectRoot,'examples');
            if any(strcmp(strsplit(path,pathsep),examples))
                rmpath(examples);
            end
            set(groot,'DefaultFigureVisible','off');
        end
    end

    methods (Test, TestTags = {'EntryPoints'})
        function distributionContainsRegisteredPublicExamples(testCase)
            root = testCase.ProjectRoot;
            addpath(fullfile(root,'buildUtilities'),fullfile(root,'examples'));
            manifest = tbxManifest();
            files = replace(manifest.included,filesep,'/');
            demos = "examples/" + demoSupport.registeredDemos() + ".m";
            topLevel = startsWith(files,"examples/") & count(files,"/")==1;
            expected = [demos,"examples/"+["README.md","runDemos.m", ...
                "nativeWorkflow.m","nativePLSWorkflow.m","demoBjerringGranules.m", ...
                "demoPATDevelopment.m","tabletsChemometricWalkthrough.m"]];
            testCase.verifyEqual(sort(files(topLevel)),sort(expected(:)));
            testCase.verifyTrue(all(ismember("examples/+demoSupport/"+ ...
                ["defaultStepMode.m","calibrationPerformance.m"],files)));
        end

        function qualifiedSetupIgnoresAliasesAndExposesOnlyPackageRoot(testCase)
            before = strsplit(path,pathsep);
            patworks.setup;
            introduced = setdiff(strsplit(path,pathsep),before);

            testCase.verifyTrue(all(strcmp(introduced,testCase.ProjectRoot)));
            testCase.verifyFalse(any(strcmp(strsplit(path,pathsep), ...
                fullfile(testCase.ProjectRoot,'examples'))));
            testCase.verifyEqual(which('setup'), ...
                fullfile(testCase.ShadowFolder,'setup.m'));
            testCase.verifyEqual(which('patworks.setup'), ...
                fullfile(testCase.ProjectRoot,'+patworks','setup.m'));
        end

        function qualifiedIntroductionRestoresPathAndPreservesSession(testCase)
            testCase.writeFailingDemo();
            testCase.writePromptResponse();
            existingFigure = figure('Visible','off');
            beforePath = path;
            beforeFolder = pwd;
            beforeStream = RandStream.getGlobalStream();
            beforeState = beforeStream.State;
            result = patworks.GettingStarted;

            testCase.verifyEqual(result.Status,"passed");
            testCase.verifyTrue(isfinite(result.Metrics.TestRMSE));
            testCase.verifyTrue(result.Metrics.ComponentPathUsed);
            testCase.verifyFalse(result.Metrics.VSNIncluded);
            testCase.verifyTrue(result.Search.BestEstimator.IsFitted);
            testCase.verifyEqual(path,beforePath);
            testCase.verifyEqual(pwd,beforeFolder);
            testCase.verifyEqual(RandStream.getGlobalStream(),beforeStream);
            testCase.verifyEqual(beforeStream.State,beforeState);
            testCase.verifyTrue(isgraphics(existingFigure));
            testCase.verifyTrue(all(isgraphics(result.Figures)));
            testCase.verifyEqual(which('GettingStarted'), ...
                fullfile(testCase.ShadowFolder,'GettingStarted.m'));
            testCase.verifyEqual(which('patworks.GettingStarted'), ...
                fullfile(testCase.ProjectRoot,'+patworks','GettingStarted.m'));
            testCase.verifyEqual(which('demoPipelineTuning'), ...
                fullfile(testCase.ShadowFolder,'demoPipelineTuning.m'));
        end

        function introductionRestoresLocationAfterAGraphicsError(testCase)
            testCase.writeFailingFigure();
            testCase.writePromptResponse();
            beforePath = path;
            beforeFolder = pwd;

            testCase.verifyError(@() patworks.GettingStarted, ...
                'patworks:test:EntryPointFailure');
            testCase.verifyEqual(path,beforePath);
            testCase.verifyEqual(pwd,beforeFolder);
        end
    end

    methods (Access = private)
        function writeShadow(testCase,name)
            contents = sprintf([ ...
                'function %s\n' ...
                'error(''patworks:test:UnqualifiedAlias'',''Wrong entry point.'');\n' ...
                'end\n'],name);
            EntryPointsTest.writeFile( ...
                fullfile(testCase.ShadowFolder,[name '.m']),contents);
        end

        function writePromptResponse(testCase)
            % Keep the interactive introductory walkthrough usable in a test.
            fileName = fullfile(testCase.ShadowFolder,'input.m');
            contents = sprintf('function answer = input(varargin)\nanswer = '''';\nend\n');
            EntryPointsTest.writeFile(fileName,contents);
            testCase.addTeardown(@() delete(fileName));
            addpath(testCase.ShadowFolder);
            rehash path
        end

        function writeFailingDemo(testCase)
            contents = sprintf([ ...
                'function result = demoPipelineTuning(varargin)\n' ...
                'error(''patworks:test:EntryPointFailure'',''Controlled demo failure.'');\n' ...
                'end\n']);
            EntryPointsTest.writeFile( ...
                fullfile(testCase.ShadowFolder,'demoPipelineTuning.m'),contents);
        end

        function writeFailingFigure(testCase)
            contents = sprintf([ ...
                'function result = figure(varargin)\n' ...
                'error(''patworks:test:EntryPointFailure'',''Controlled graphics failure.'');\n' ...
                'end\n']);
            fileName = fullfile(testCase.ShadowFolder,'figure.m');
            EntryPointsTest.writeFile(fileName,contents);
            testCase.addTeardown(@() EntryPointsTest.removeFigureShadow(fileName));
            addpath(testCase.ShadowFolder);
            rehash path
        end
    end

    methods (Static, Access = private)
        function writeFile(fileName,contents)
            identifier = fopen(fileName,'w','n','UTF-8');
            assert(identifier~=-1,'patworks:test:ShadowFile', ...
                'Could not write the controlled entry-point shadow.');
            cleanup = onCleanup(@() fclose(identifier)); %#ok<NASGU>
            fprintf(identifier,'%s',contents);
        end

        function restoreSession(oldPath,oldFolder,visibility,figures,stream,state)
            cd(oldFolder);
            path(oldPath);
            created = setdiff(findall(groot,'Type','figure'),figures);
            delete(created);
            set(groot,'DefaultFigureVisible',visibility);
            RandStream.setGlobalStream(stream);
            stream.State = state;
        end

        function removeFigureShadow(fileName)
            if isfile(fileName), delete(fileName); end
            clear figure
            rehash path
        end
    end
end
