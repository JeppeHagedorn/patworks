classdef AppWindowInputTest < matlab.unittest.TestCase
    %AppWindowInputTest - The shared input rule of the app windows and the code lines it writes

    methods (Test)
        function bundledDataAndLoadLine(testCase)
            W = patworks.app.internal.WindowInput;
            [d, bundled] = W.orBundled([], "beer");
            testCase.verifyTrue(bundled);
            testCase.verifyEqual(d, patworks.datasets.load("beer"));
            [same, bundled] = W.orBundled(d, "beer");
            testCase.verifyFalse(bundled);
            testCase.verifyEqual(same, d);
            testCase.verifyEqual(W.loadLine("data", "beer"), "data = patworks.datasets.load(""beer"");");
            testCase.verifyEqual(W.codeName("spectra", "cal"), "spectra");
            testCase.verifyEqual(W.codeName("", "cal"), "cal");
            testCase.verifyEqual(W.codeName("a b", "cal"), "cal");
        end

        function rolesSplitAndTheirCode(testCase)
            W = patworks.app.internal.WindowInput;
            d = patworks.datasets.load("beer");
            [isCal, roles, cohort] = W.roles(d, "the model is fitted on those rows");
            [cal, other, otherRoles] = W.split(d, isCal, roles);
            testCase.verifyEqual(cal, d.role("calibration"));
            testCase.verifyEqual(other, d.role("test"));
            testCase.verifyEqual(otherRoles, "test");
            testCase.verifyEqual(unique(cohort(~isCal)), "Test");
            testCase.verifyEqual(W.sampleIDs(d), string(d.Samples.SampleID));
            lines = W.splitLines("data", otherRoles);
            testCase.verifyEqual(lines, ["cal = data.role(""calibration"");", "test = data.role(""test"");"]);
            % Named cal: the line that replaces cal comes last.
            testCase.verifyEqual(W.splitLines("cal", ["test" "validation"]), ...
                ["test = cal.role([""test"" ""validation""]);", "cal = cal.role(""calibration"");"]);
            % The lines make what split makes.
            data = d; %#ok<NASGU> read by the lines
            eval(strjoin(lines, newline));
            testCase.verifyEqual(cal, d.role("calibration"));
            testCase.verifyEqual(test, other);
            % No other rows: the data itself.
            [only, none, noRoles] = W.split(cal, true(cal.NumSamples, 1), repmat("calibration", cal.NumSamples, 1));
            testCase.verifyEqual(only, cal);
            testCase.verifyEmpty(none);
            testCase.verifyEmpty(noRoles);
        end
    end

    methods (Test, TestTags = {'Graphics'})
        function modelOpenedOnTheBundledDataWritesTheLoadLine(testCase)
            % With no input the code loads the data the window opened, so
            % eval(generateCode()) reproduces result() from nothing.
            app = patworks.app.Model(Visible="off");
            testCase.addTeardown(@() delete(app));
            app.setGrid(1, 3);
            app.runCrossValidation();
            code = app.generateCode();
            testCase.verifySubstring(code, "data = patworks.datasets.load(""beer"");");
            made = runIsolated(code);
            testCase.verifyTrue(isequal(rmfield(made, ["Report", "TestReport"]), decisions(app.result())));
        end

        function classificationOpenedOnTheBundledDataWritesTheLoadLine(testCase)
            app = patworks.app.Classification(Visible="off");
            testCase.addTeardown(@() delete(app));
            app.setGrid(1, 2);
            app.runCrossValidation();
            code = app.generateCode();
            testCase.verifySubstring(code, " = patworks.datasets.load(""iris"");");
            testCase.verifyTrue(isequal(runIsolated(code), decisions(app.result())));
        end
    end
end

function out = runIsolated(code)
    % Run the code with no input variables; return what it makes in the shape of result().
    [model, fitted, cv, curve, report, testPredicted, testReport, splits, response, cvOptions] = deal([]);
    eval(code);
    out = struct('Model', model, 'Fitted', fitted, 'CV', cv, 'Curve', curve, 'Report', report, ...
        'TestPredicted', testPredicted, 'TestReport', testReport, ...
        'Response', response, 'Splits', {splits}, 'CVOptions', cvOptions);
end

function value = decisions(r)
    % A window's result without Restore (how to reopen the window): the
    % fields the generated code reproduces.
    value = rmfield(r, 'Restore');
end
