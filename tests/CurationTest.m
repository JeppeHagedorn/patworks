classdef CurationTest < matlab.unittest.TestCase
    %CurationTest - patworks.Curation records manual decisions and derives the curated data exactly
    %   Cut ranges merge, split and work on ascending and descending axes;
    %   exclusion is per scan (SampleID and occurrence), so one replicate
    %   scan goes and the others stay; excluded scans keep their reasons;
    %   apply equals the rows and
    %   columns picked by hand, and running generateCode gives the same
    %   SpectralData exactly (verifyEqual without tolerance). Nothing here
    %   needs a window.

    methods (TestClassSetup)
        function addPaths(testCase)
            root = fileparts(fileparts(mfilename('fullpath')));
            testCase.applyFixture(matlab.unittest.fixtures.PathFixture(root));
        end
    end

    methods (Test)
        function anEmptyRecordChangesNothing(testCase)
            d = exampleData();
            c = patworks.Curation();
            testCase.verifyEqual(c.ExcludedRanges, zeros(0, 2));
            testCase.verifyEqual(c.ExcludedSamples.Properties.VariableNames, {'SampleID', 'Occurrence', 'Reason'});
            testCase.verifyEqual(height(c.ExcludedSamples), 0);
            testCase.verifyClass(c.ExcludedSamples.SampleID, 'string');
            testCase.verifyEqual(c.apply(d), d);
            testCase.verifyEqual(c.keepColumns(d.Axis), true(1, d.NumVariables));
            testCase.verifyEqual(c.keepRows(d), true(d.NumSamples, 1));
            testCase.verifyTrue(isequal(c, patworks.Curation()));
        end

        function rangesMergeAndSort(testCase)
            c = patworks.Curation();
            changed = c.excludeRange(10, 5);
            testCase.verifyEqual(c.ExcludedRanges, zeros(0, 2), 'Value semantics: C is unchanged.');
            testCase.verifyEqual(changed.ExcludedRanges, [5 10]);
            changed = changed.excludeRange(20, 30).excludeRange(8, 12);
            testCase.verifyEqual(changed.ExcludedRanges, [5 12; 20 30]);
            % Touching ranges become one.
            testCase.verifyEqual(changed.excludeRange(12, 20).ExcludedRanges, [5 30]);
            % A range inside another changes nothing.
            testCase.verifyEqual(changed.excludeRange(21, 22).ExcludedRanges, [5 12; 20 30]);
        end

        function includeRangeShortensOrSplitsACut(testCase)
            c = patworks.Curation().excludeRange(5, 30);
            split = c.includeRange(10, 20);
            testCase.verifyEqual(split.ExcludedRanges, [5, 10 - eps(10); 20 + eps(20), 30]);
            % The values in [10, 20] are back, the ones just outside stay cut.
            axisValues = 0:0.5:40;
            expected = ~((axisValues >= 5 & axisValues < 10) | (axisValues > 20 & axisValues <= 30));
            testCase.verifyEqual(split.keepColumns(axisValues), expected);
            testCase.verifyEqual(c.includeRange(0, 40).ExcludedRanges, zeros(0, 2));
            testCase.verifyEqual(c.includeRange(5, 30).ExcludedRanges, zeros(0, 2));
            testCase.verifyEqual(c.includeRange(31, 40).ExcludedRanges, [5 30]);
            testCase.verifyEqual(c.includeRange(25, 40).ExcludedRanges, [5, 25 - eps(25)]);
            % Around zero the neighbouring doubles are subnormal.
            around = patworks.Curation().excludeRange(-1, 1).includeRange(0, 0);
            testCase.verifyLessThan(around.ExcludedRanges(1, 2), 0);
            testCase.verifyGreaterThan(around.ExcludedRanges(2, 1), 0);
            testCase.verifyEqual(around.keepColumns([-1 0 1]), [false true false]);
        end

        function applyKeepsTheRowsAndColumnsOutsideTheDecisions(testCase)
            [d, X] = exampleData();   % axis 1000:10:1090, IDs S1..S6
            c = patworks.Curation().excludeRange(1020, 1040).excludeRange(1080, 1100);
            c = c.excludeSamples(["S2" "S5"], Reason="failed scan");
            out = c.apply(d);
            testCase.verifyEqual(out.X, X([1 3 4 6], [1 2 6 7 8]));
            testCase.verifyEqual(out.Axis, [1000 1010 1050 1060 1070]);
            testCase.verifyEqual(out.SampleID, ["S1"; "S3"; "S4"; "S6"]);
            testCase.verifyEqual(out.Y, d.Y([1 3 4 6]));
            testCase.verifyEqual(out, d.rows([1 3 4 6]).select(':', [true true false false false true true true false false]));
            testCase.verifyEqual(c.keepRows(d), logical([1 0 1 1 0 1]).');
            % The original is untouched.
            testCase.verifyEqual(d.X, X);
        end

        function rangesWorkOnADescendingAxis(testCase)
            X = reshape(1:40, 4, 10);
            d = patworks.SpectralData(X, Axis=4000:-100:3100, AxisUnits="cm^-1");
            c = patworks.Curation().excludeRange(3300, 3500);   % inclusive: 3500, 3400, 3300
            out = c.apply(d);
            testCase.verifyEqual(out.Axis, [4000 3900 3800 3700 3600 3200 3100]);
            testCase.verifyEqual(out.X, X(:, [1:5, 9 10]));
            testCase.verifyEqual(c.excludeRange(3150, 3050).apply(d).Axis, [4000 3900 3800 3700 3600 3200]);
        end

        function excludedSamplesKeepTheirReasons(testCase)
            c = patworks.Curation().excludeSamples(["S3" "S1"], Reason=["air spectrum" "failed scan"]);
            testCase.verifyEqual(c.ExcludedSamples.SampleID, ["S3"; "S1"]);
            testCase.verifyEqual(c.ExcludedSamples.Reason, ["air spectrum"; "failed scan"]);
            % Excluding again replaces the reason and keeps the order.
            c = c.excludeSamples("S3", Reason="saturated").excludeSamples('S4');
            testCase.verifyEqual(c.ExcludedSamples.SampleID, ["S3"; "S1"; "S4"]);
            testCase.verifyEqual(c.ExcludedSamples.Reason, ["saturated"; "failed scan"; ""]);
            c = c.includeSamples(["S1" "S3"]);
            testCase.verifyEqual(c.ExcludedSamples.SampleID, "S4");
            % Numeric IDs compare as text.
            numeric = patworks.SpectralData(magic(4));   % SampleIDs 1..4
            out = patworks.Curation().excludeSamples([2 4]).apply(numeric);
            testCase.verifyEqual(out.X, numeric.X([1 3], :));
            % Per scan: without Occurrence, the first scan with the ID.
            replicates = patworks.SpectralData(magic(4), SampleIDs=["A"; "A"; "B"; "B"]);
            testCase.verifyEqual(patworks.Curation().excludeSamples("A").apply(replicates).X, ...
                replicates.X(2:4, :));
            testCase.verifyEqual(c.ExcludedSamples.Occurrence, 1);
            testCase.verifyEqual(patworks.Curation().excludeSamples(strings(0, 1)), patworks.Curation());
        end

        function invalidDecisionsHaveIdentifiers(testCase)
            d = exampleData();
            c = patworks.Curation();
            testCase.verifyError(@() c.excludeRange(NaN, 3), 'patworks:curation:InvalidRange');
            testCase.verifyError(@() c.excludeRange(1, Inf), 'patworks:curation:InvalidRange');
            testCase.verifyError(@() c.includeRange(NaN, 3), 'patworks:curation:InvalidRange');
            testCase.verifyError(@() c.excludeSamples(["S1" "S2"], Reason=["a" "b" "c"]), ...
                'patworks:curation:Reason');
            testCase.verifyError(@() c.excludeSamples(struct('a', 1)), 'patworks:curation:SampleID');
            testCase.verifyError(@() c.excludeSamples(string(missing)), 'patworks:curation:SampleID');
            testCase.verifyError(@() c.includeSamples("S1"), 'patworks:curation:NotExcluded');
            testCase.verifyError(@() c.excludeSamples("S99").apply(d), 'patworks:curation:UnknownSampleID');
            testCase.verifyError(@() c.excludeSamples("S99").keepRows(d), 'patworks:curation:UnknownSampleID');
            testCase.verifyError(@() c.excludeSamples(d.SampleID).apply(d), 'patworks:curation:EmptyResult');
            testCase.verifyError(@() c.excludeRange(0, 5000).apply(d), 'patworks:curation:EmptyResult');
            testCase.verifyError(@() c.generateCode("not a name"), 'patworks:curation:VariableName');
            testCase.verifyError(@() c.generateCode("d", magic(3)), 'patworks:curation:Data');
            testCase.verifyError(@() c.excludeSamples("S99").generateCode("d", d), ...
                'patworks:curation:UnknownSampleID');
        end

        function generatedCodeGivesTheSameDataExactly(testCase)
            [d, ~] = exampleData();
            both = patworks.Curation().excludeRange(1020, 1040).excludeRange(1080, 1100);
            both = both.excludeRange(1001, 1002).excludeSamples(["S2" "S5"], Reason=["air", ""]);
            cases = { ...
                patworks.Curation(), ...
                patworks.Curation().excludeSamples("S2", Reason="air spectrum"), ...
                patworks.Curation().excludeRange(1060, 1090), ...
                patworks.Curation().excludeRange(1030, 1040), ...
                patworks.Curation().excludeRange(1000, 1010).excludeRange(1080, 1090), ...
                both, ...
                patworks.Curation().excludeRange(1030, 1040).includeRange(1035, 1035)};
            for k = 1:numel(cases)
                c = cases{k};
                expected = c.apply(d);
                for withData = [false true]
                    if withData
                        code = c.generateCode("d", d);
                    else
                        code = c.generateCode("d");
                    end
                    testCase.verifyEqual(runCode(code, "d", d), expected, ...
                        sprintf('Case %d, with data %d:\n%s', k, withData, code));
                end
            end

            % The form of the code.
            code = cases{1}.generateCode("cal", d);
            testCase.verifySubstring(code, "calCurated = cal;");
            code = cases{2}.generateCode("cal", d);
            testCase.verifySubstring(code, "excluded = [""S2""];   % S2: air spectrum");
            testCase.verifySubstring(code, ...
                "calCurated = cal.rows(~ismember(string(cal.SampleID), excluded));");
            % One kept stretch of the axis: a window, else a column mask.
            testCase.verifySubstring(cases{3}.generateCode("cal", d), "calCurated = cal.window(1000, 1050);");
            testCase.verifySubstring(cases{3}.generateCode("cal"), "calCurated = cal.select(':', ~cut);");
            testCase.verifySubstring(cases{4}.generateCode("cal", d), "cut = (cal.Axis >= 1030 & cal.Axis <= 1040);");
            testCase.verifySubstring(cases{6}.generateCode("cal", d), "calCurated = calCurated.select(':', ~cut);");
        end

        function manyExclusionsAndOddIdsStillRun(testCase)
            ids = "S" + string(1:12).';
            ids(3) = "S""3";       % a quote in an ID
            ids(4) = "S 4; x";
            X = reshape(1:12 * 5, 12, 5);
            d = patworks.SpectralData(X, Axis=1:5, SampleIDs=ids);
            reasons = "reason " + string(1:8).';
            reasons(2) = "two" + newline + "lines";
            c = patworks.Curation().excludeSamples(ids(1:8), Reason=reasons);
            code = c.generateCode("d", d);
            testCase.verifySubstring(code, "excluded = [ ...");
            testCase.verifyEqual(runCode(code, "d", d), c.apply(d), code);
            testCase.verifyEqual(c.apply(d).X, X(9:12, :));
            % Without the data the scans are listed one per line.
            code = c.generateCode("d");
            testCase.verifySubstring(code, "excluded = [ ...   % SampleID, scan");
            testCase.verifyEqual(runCode(code, "d", d), c.apply(d), code);
        end

        function exclusionIsPerScan(testCase)
            % Three scans of S017, two of S043: one bad scan goes, the
            % other scans with its SampleID stay.
            X = reshape(1:7 * 4, 7, 4);
            ids = ["S001"; "S017"; "S017"; "S043"; "S017"; "S050"; "S043"];
            d = patworks.SpectralData(X, Axis=1:4, SampleIDs=ids);
            c = patworks.Curation().excludeSamples("S017", Occurrence=2, Reason="air spectrum");
            testCase.verifyEqual(c.ExcludedSamples.SampleID, "S017");
            testCase.verifyEqual(c.ExcludedSamples.Occurrence, 2);
            testCase.verifyEqual(c.keepRows(d), logical([1 1 0 1 1 1 1]).');
            out = c.apply(d);
            testCase.verifyEqual(out.X, X([1 2 4 5 6 7], :));
            testCase.verifyEqual(out.SampleID, ["S001"; "S017"; "S043"; "S017"; "S050"; "S043"]);

            % Rows of the data map to SampleID and occurrence in row order.
            byRows = patworks.Curation().excludeRows(d, [5 7], Reason=["failed scan" "air"]);
            testCase.verifyEqual(byRows.ExcludedSamples.SampleID, ["S017"; "S043"]);
            testCase.verifyEqual(byRows.ExcludedSamples.Occurrence, [3; 2]);
            testCase.verifyEqual(byRows.ExcludedSamples.Reason, ["failed scan"; "air"]);
            testCase.verifyEqual(byRows.keepRows(d), logical([1 1 1 1 0 1 0]).');
            testCase.verifyEqual(patworks.Curation().excludeRows(d, logical([1 0 0 0 0 0 1])).keepRows(d), ...
                logical([0 1 1 1 1 1 0]).');

            % A whole sample is every one of its scans.
            whole = patworks.Curation().excludeSamples(["S017" "S017" "S017"], Occurrence=[1 2 3]);
            testCase.verifyEqual(whole.apply(d).SampleID, ["S001"; "S043"; "S050"; "S043"]);
            testCase.verifyEqual(whole, patworks.Curation().excludeRows(d, ids == "S017"));
            testCase.verifyEqual(whole.includeSamples("S017", Occurrence=2).ExcludedSamples.Occurrence, [1; 3]);
            testCase.verifyEqual(height(whole.includeSamples("S017").ExcludedSamples), 0);

            % The generated code names the scans and gives the same data.
            for each = {c, byRows, whole}
                record = each{1};
                expected = record.apply(d);
                code = record.generateCode("d", d);
                testCase.verifyEqual(runCode(code, "d", d), expected, code);
                code = record.generateCode("d");
                testCase.verifyEqual(runCode(code, "d", d), expected, code);
            end
            testCase.verifySubstring(c.generateCode("d", d), ...
                "excluded = [""S017"" 2];   % S017 scan 2: air spectrum");

            testCase.verifyError(@() patworks.Curation().excludeSamples("S017", Occurrence=4).apply(d), ...
                'patworks:curation:UnknownScan');
            testCase.verifyError(@() whole.includeSamples("S017", Occurrence=4), 'patworks:curation:NotExcluded');
            testCase.verifyError(@() c.excludeSamples(["S1" "S2"], Occurrence=[1 2 3]), ...
                'patworks:curation:Occurrence');
            testCase.verifyError(@() c.excludeRows(d, 8), 'patworks:curation:Rows');
            testCase.verifyError(@() c.excludeRows(d, true(1, 3)), 'patworks:curation:Rows');
        end
    end
end

function [d, X] = exampleData()
    % Six spectra on a ten-point axis; no random numbers.
    X = (1:6).' * ones(1, 10) + ones(6, 1) * (0:9) / 10;
    d = patworks.SpectralData(X, Axis=1000:10:1090, AxisName="Wavelength", AxisUnits="nm", ...
        SampleIDs="S" + string(1:6).', Y=(1:6).' / 2, Name="example");
end

function out = runCode(code, name, value)
    % Run generated code with VALUE under NAME; return NAME + "Curated".
    eval(name + " = value;");
    eval(code);
    out = eval(name + "Curated");
end
