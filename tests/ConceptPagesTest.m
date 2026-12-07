classdef ConceptPagesTest < matlab.unittest.TestCase
    %ConceptPagesTest - The examples on docs/concepts pages run and show what the pages say
    %   Each page's ```matlab blocks run in order in one fresh workspace,
    %   serially and with invisible figures; the claims made in the page text
    %   are then checked on the variables the example created.

    properties
        Root
    end

    methods (TestClassSetup)
        function setupPath(testCase)
            testCase.Root = string(fileparts(fileparts(mfilename('fullpath'))));
            testCase.applyFixture(matlab.unittest.fixtures.PathFixture(testCase.Root));
        end
    end

    methods (TestMethodSetup)
        function isolate(testCase)
            oldVis = get(groot, 'DefaultFigureVisible');
            oldFigs = findall(groot, 'Type', 'figure');
            oldStream = RandStream.getGlobalStream();
            oldState = oldStream.State;
            set(groot, 'DefaultFigureVisible', 'off');
            testCase.addTeardown(@() restoreSession(oldVis, oldFigs, oldStream, oldState));
        end
    end

    methods (Test)
        function everyPageHasARunnableExample(testCase)
            pages = dir(fullfile(testCase.Root, "docs", "concepts", "*.md"));
            pages = pages(~strcmp({pages.name}, 'README.md'));
            testCase.verifyNotEmpty(pages);
            for k = 1:numel(pages)
                code = matlabBlocks(fullfile(pages(k).folder, pages(k).name));
                testCase.verifyNotEmpty(code, pages(k).name + " has no ```matlab example");
            end
        end

        function pipelinesLeaveTheTemplateUnfitted(testCase)
            v = runPage(testCase, "PIPELINES.md");
            testCase.verifyFalse(v.template.IsFitted);
            testCase.verifyTrue(v.fitted.IsFitted);
            testCase.verifyEqual(v.fitted.Steps{2}.Mean, mean(v.fitted.Steps{1}.transform(v.cal.X), 1), ...
                AbsTol=1e-12);
            testCase.verifyEqual(size(v.predicted, 1), v.test.NumSamples);
            testCase.verifyTrue(isfinite(v.cv.Score) && v.cv.Score > 0);
        end

        function leakageMakesNoiseLookPredictive(testCase)
            v = runPage(testCase, "LEAKAGE.md");
            sd = std(v.y);
            % "The leaky RMSECV comes out clearly below the standard deviation of y"
            testCase.verifyLessThan(v.leaky.Score, 0.95 * sd);
            % "The honest RMSECV is at or above it" (noise: allow sampling slack)
            testCase.verifyGreaterThan(v.honest.Score, 0.9 * sd);
            testCase.verifyGreaterThan(v.honest.Score - v.leaky.Score, 0.1 * sd);
        end

        function theLowestScoreOfAScreenIsOptimistic(testCase)
            v = runPage(testCase, "OPTIMISM.md");
            testCase.verifyEqual(v.screen.NumPipelines, 14);
            testCase.verifyEqual(v.screen.BestScore, min(v.screen.Models.RMSECV), AbsTol=1e-12);
            % "The lowest RMSECV of the screen is lower than the nested estimate"
            testCase.verifyGreaterThan(v.nested.Score, v.screen.BestScore);
        end
    end
end

function v = runPage(testCase, name)
    file = fullfile(testCase.Root, "docs", "concepts", name);
    code = matlabBlocks(file);
    testCase.assertNotEmpty(code, name + " has no ```matlab example");
    v = evaluateExample(strjoin(code, newline));
end

function code = matlabBlocks(file)
    text = regexprep(fileread(file), '\r\n', '\n');
    tokens = regexp(text, '```matlab\n(.*?)```', 'tokens');
    code = string(cellfun(@(t) t{1}, tokens, 'UniformOutput', false));
end

function zzVariables = evaluateExample(zzCode)
    % Runs the page's code in this function's workspace and returns its variables.
    zzScope = patworks.internal.serialExecutionScope(1); %#ok<NASGU>
    evalc(char(zzCode));
    zzNames = setdiff(who, {'zzCode', 'zzScope'});
    zzVariables = struct();
    for zzK = 1:numel(zzNames)
        zzVariables.(zzNames{zzK}) = eval(zzNames{zzK});
    end
end

function restoreSession(oldVis, oldFigs, oldStream, oldState)
    created = setdiff(findall(groot, 'Type', 'figure'), oldFigs);
    if ~isempty(created)
        delete(created);
    end
    set(groot, 'DefaultFigureVisible', oldVis);
    oldStream.State = oldState;
    RandStream.setGlobalStream(oldStream);
end
