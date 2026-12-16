classdef AppWorkflowScriptLinesTest < matlab.unittest.TestCase
    %AppWorkflowScriptLinesTest - The Explore, Diagnostics and Validation lines of a workflow script
    %   generateCode(WS) of patworks.app.WorkflowState writes the explored
    %   PCA (its settings, calibration fit, T² and Q limits and the scans
    %   selected in Explore) as code, and notes the Diagnostics and
    %   Validation stages as comments only. These tests use the public
    %   API alone: the stage values are made by independent public calls,
    %   the script is run with eval and its variables are compared with
    %   them. No graphics.
    %
    %   See also AppWorkflowStateTest, AppExploreTest

    methods (TestClassSetup)
        function addPaths(testCase)
            root = fileparts(fileparts(mfilename('fullpath')));
            testCase.applyFixture(matlab.unittest.fixtures.PathFixture(root));
        end
    end

    methods (Test)
        function exploreScriptRebuildsThePCALimitsAndSelectedScans(testCase)
            d = patworks.datasets.load("beer");
            ws = patworks.app.WorkflowState(d);
            % Excluding the second scan shifts the rows of Data against
            % the original: Data row 4 is original row 5, row 41 is 42.
            ws = setCuration(ws, patworks.Curation().excludeSamples(d.SampleID(2), Reason="air spectrum"));
            cal = ws.Calibration;
            pca = patworks.decomposition.PCA(NumComponents=3);
            pcaFitted = fit(pca, cal);
            t2 = fit(patworks.outliers.HotellingT2(pcaFitted, Confidence=0.99), cal);
            q = fit(patworks.outliers.QResiduals(pcaFitted), cal);
            rows = [4; 41];
            curatedIDs = string(ws.Data.SampleID(:));
            samples = selectedScans(rows, curatedIDs(rows), [1; 1]);
            explored = accept(ws, "Explore", struct('PCA', pca, 'Fitted', pcaFitted, 'T2', t2, ...
                'Q', q, 'Map', [], 'Samples', samples, 'Restore', 3));

            code = generateCode(explored);
            testCase.verifySubstring(code, ...
                "% Explore: the PCA looked at in patworks.app.Explore (nothing below uses it)");
            testCase.verifySubstring(code, "pca = patworks.decomposition.PCA(NumComponents=3);");
            testCase.verifySubstring(code, "pcaFitted = fit(pca, cal);   % on the calibration rows");
            testCase.verifySubstring(code, ...
                "t2 = fit(patworks.outliers.HotellingT2(pcaFitted, Confidence=0.99), cal);");
            % The default 95 % level is not written out.
            testCase.verifySubstring(code, "q = fit(patworks.outliers.QResiduals(pcaFitted), cal);");
            testCase.verifySubstring(code, "exploreRows = [4;41];");
            testCase.verifySubstring(code, "exploreScans = [1;1];");

            got = runScript(code, d);
            testCase.verifyEqual(got.pca, pca);
            testCase.verifyTrue(isequal(got.pcaFitted, pcaFitted), ...
                'The script fits the PCA on the calibration rows of the curated data.');
            testCase.verifyEqual(got.t2.Confidence, 0.99);
            testCase.verifyEqual(got.t2.PredictionLimit, t2.PredictionLimit);
            testCase.verifyEqual(got.q.Confidence, 0.95);
            testCase.verifyEqual(got.q.CriticalValue, q.CriticalValue);
            testCase.verifyTrue(isequal(got.exploreSamples, samples), 'exploreSamples');
            % Rows count in the curated data, not in the original.
            originalIDs = string(d.SampleID(:));
            testCase.verifyEqual(got.exploreSamples.SampleID, originalIDs([5; 42]));
            testCase.verifyNotEqual(got.exploreSamples.SampleID(1), originalIDs(4));
            testCase.verifyEqual(got.d, d, 'The script leaves the original as it was.');
        end

        function exploreWithoutAFitWritesOnlyTheSettings(testCase)
            % No fit (nothing explored beyond the settings) and no scan
            % selected: no pcaFitted, t2 or q, and an empty selection.
            d = patworks.datasets.load("beer");
            ws = patworks.app.WorkflowState(d);
            pca = patworks.decomposition.PCA(NumComponents=3);
            none = selectedScans(zeros(0, 1), strings(0, 1), zeros(0, 1));
            explored = setExplore(ws, struct('PCA', pca, 'Fitted', [], 'T2', [], 'Q', [], ...
                'Map', [], 'Samples', none));
            code = generateCode(explored);
            testCase.verifySubstring(code, "pca = patworks.decomposition.PCA(NumComponents=3);");
            testCase.verifyFalse(contains(code, "pcaFitted"), 'No fit is written without Fitted.');
            testCase.verifyFalse(contains(code, "HotellingT2"), 'No T² limit without Fitted.');
            testCase.verifyFalse(contains(code, "QResiduals"), 'No Q limit without Fitted.');
            testCase.verifySubstring(code, "exploreRows = zeros(0, 1);");
            got = runScript(code, d);
            testCase.verifyEqual(got.pca, pca);
            testCase.verifyEmpty(got.pcaFitted);
            testCase.verifyEqual(height(got.exploreSamples), 0);
            testCase.verifyEqual(got.exploreSamples.Properties.VariableNames, {'Row', 'SampleID', 'Occurrence'});
        end

        function exploreOfARotatedPipelineNamesTheModel(testCase)
            % A Pipeline is written one step per line; the comment names
            % the latent model at its end.
            d = patworks.datasets.load("beer");
            ws = patworks.app.WorkflowState(d);
            pipeline = patworks.Pipeline({patworks.preprocessing.SNV(), ...
                patworks.decomposition.RotatedPCA(NumComponents=3)});
            fitted = fit(pipeline, ws.Calibration);
            explored = setExplore(ws, struct('PCA', pipeline, 'Fitted', fitted, 'T2', [], 'Q', [], ...
                'Map', [], 'Samples', []));
            code = generateCode(explored);
            testCase.verifySubstring(code, "% Explore: the rotated PCA (RotatedPCA) looked at in patworks.app.Explore");
            testCase.verifySubstring(code, "pca = patworks.Pipeline({ ...");
            testCase.verifyFalse(contains(code, "exploreRows"), 'No selection table, no selection lines.');
            got = runScript(code, d);
            testCase.verifyEqual(got.pca, pipeline);
            testCase.verifyTrue(isequal(got.pcaFitted, fitted), 'pcaFitted');
        end

        function staleExploreIsWrittenAsComments(testCase)
            % Explore depends on the rows and columns of Data: excluding a
            % scan afterwards makes it stale, and its lines are not run.
            d = patworks.datasets.load("beer");
            ws = patworks.app.WorkflowState(d);
            pca = patworks.decomposition.PCA(NumComponents=3);
            explored = setExplore(ws, struct('PCA', pca, 'Fitted', fit(pca, ws.Calibration), ...
                'T2', [], 'Q', [], 'Map', [], 'Samples', []));
            testCase.verifyEqual(status(explored, "explore"), "done");
            moved = setCuration(explored, patworks.Curation().excludeSamples(d.SampleID(7)));
            testCase.verifyEqual(status(moved, "explore"), "stale");
            code = generateCode(moved);
            testCase.verifySubstring(code, "% STALE: the explore stage");
            testCase.verifySubstring(code, "% pcaFitted = fit(pca, cal);");
            got = runScript(code, d);
            testCase.verifyEmpty(got.pca, 'A stale stage is not run.');
            testCase.verifyEmpty(got.pcaFitted, 'A stale stage is not run.');
        end

        function diagnosticsAndValidationAreOnlyNoted(testCase)
            [ws, d] = modelledWorkflow();
            flags = table([3; 7], ["a"; "b"], 'VariableNames', {'Index', 'Name'});
            diagnosed = accept(ws, "Diagnostics", struct('Flags', flags, 'Restore', 4));
            testCase.verifyEqual(status(diagnosed, "diagnostics"), "done");
            testCase.verifyEqual(diagnosed.Restores.diagnostics, 4);
            code = generateCode(diagnosed);
            header = "% Diagnostics (patworks.app.Diagnostics) looked at the fitted model;";
            testCase.verifySubstring(code, header);
            testCase.verifySubstring(code, ...
                "% 2 scan(s) flagged: a proposal, applied only through Data (the curation above).");
            testCase.verifySubstring(code, ...
                "% Reopen the window (or its Copy as code) for the tables; nothing here is run.");
            testCase.verifyEqual(blockAfter(code, header), true(1, 3), ...
                'Every Diagnostics line is a comment.');
            testCase.verifyEqual(diagnosed.TestSeenAt, 0, 'Diagnostics shows no test rows.');
            % Without a Flags table nothing was flagged.
            unflagged = accept(ws, "Diagnostics", struct('Restore', []));
            testCase.verifySubstring(generateCode(unflagged), "% 0 scan(s) flagged");

            % Validation without test predictions: the test rows are not seen.
            looked = accept(diagnosed, "Validation", struct('TestPredicted', [], 'Restore', []));
            testCase.verifyEqual(looked.TestSeenAt, 0);
            validated = accept(diagnosed, "Validation", struct('TestPredicted', [1; 2], 'Restore', []));
            testCase.verifyGreaterThan(validated.TestSeenAt, 0);
            code = generateCode(validated);
            header = "% Validation (patworks.app.Validation) looked at the fitted model;";
            testCase.verifySubstring(code, header);
            testCase.verifySubstring(code, "% its statistics are on rows other than the calibration rows " + ...
                "(the test rows are seen from here on).");
            testCase.verifyEqual(blockAfter(code, header), true(1, 3), ...
                'Every Validation line is a comment.');
            got = runScript(code, d);
            testCase.verifyEqual(got.model, ws.Model, 'The model stage above them still runs.');
        end

        function reviewStagesGoStaleWithTheModelInputs(testCase)
            [ws, ~] = modelledWorkflow();
            diagnosed = accept(ws, "Diagnostics", struct('Flags', table(5, 'VariableNames', {'Index'})));
            recipe = patworks.Pipeline({patworks.preprocessing.SNV()});
            moved = setRecipe(diagnosed, recipe);
            testCase.verifyEqual(status(moved, "model"), "stale");
            testCase.verifyEqual(status(moved, "diagnostics"), "stale");
            code = generateCode(moved);
            testCase.verifySubstring(code, "% STALE: the diagnostics stage");
            testCase.verifySubstring(code, "% % 1 scan(s) flagged");
        end
    end
end

function samples = selectedScans(rows, ids, scans)
    % The Samples table of an Explore result (as Explore and the script make it).
    samples = table(rows, ids, scans, ...
        'DimensionNames', {'Sample', 'Variables'}, 'VariableNames', {'Row', 'SampleID', 'Occurrence'});
end

function [ws, d] = modelledWorkflow()
    % Beer with a two-component PLS fitted on the calibration rows.
    d = patworks.datasets.load("beer");
    ws = patworks.app.WorkflowState(d);
    model = patworks.Pipeline({patworks.regression.PLS(NumComponents=2)});
    ws = setModel(ws, model, Fitted=fit(model, ws.Calibration, responses(ws)));
end

function isComment = blockAfter(code, header)
    % Whether the line HEADER and the two lines after it are comments.
    lines = splitlines(string(code));
    first = find(lines == header, 1);
    isComment = startsWith(strtrim(lines(first:first + 2)), "%").';
end

function out = runScript(code, d)
    % Run a generated script with the original data in d; return what it defines.
    [curated, cal, y, model, fitted, pca, pcaFitted, t2, q, exploreSamples] = deal([]);
    eval(code);
    out = struct('curated', curated, 'cal', cal, 'y', y, 'model', model, 'fitted', fitted, ...
        'pca', pca, 'pcaFitted', pcaFitted, 't2', t2, 'q', q, ...
        'exploreSamples', exploreSamples, 'd', d);
end
