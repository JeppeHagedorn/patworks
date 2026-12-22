classdef SpectralDataTest < matlab.unittest.TestCase
    %SpectralDataTest - Container contract, estimator integration and study loading

    methods (TestClassSetup)
        function addProject(testCase)
            testCase.applyFixture(matlab.unittest.fixtures.PathFixture( ...
                fileparts(fileparts(mfilename('fullpath')))));
        end
    end

    methods (Test)
        function defaultsDescribeAPlainMatrix(testCase)
            d = patworks.SpectralData(magic(4));
            testCase.verifyEqual(d.Axis, 1:4);
            testCase.verifyEqual(d.NumSamples, 4);
            testCase.verifyEqual(d.NumVariables, 4);
            testCase.verifyEqual(d.NumResponses, 0);
            testCase.verifyEqual(d.SampleID, (1:4).');
            testCase.verifyEqual(d.AxisName, "Variable");
            testCase.verifyEqual(double(d), magic(4));
        end

        function responsesNamesAndUnitsAreAligned(testCase)
            d = patworks.SpectralData(rand(5,3), Y=(1:5), ResponseNames="API", ResponseUnits="mg");
            testCase.verifySize(d.Y, [5 1]);
            testCase.verifyEqual(d.responseLabel(), "API (mg)");
            two = patworks.SpectralData(rand(5,3), Y=rand(5,2));
            testCase.verifyEqual(two.ResponseNames, ["y1" "y2"]);
            testCase.verifyEqual(two.ResponseUnits, ["" ""]);
        end

        function invalidShapesAreRejected(testCase)
            testCase.verifyError(@() patworks.SpectralData(rand(4,3), Axis=1:2), 'patworks:data:Axis');
            testCase.verifyError(@() patworks.SpectralData(rand(4,3), Y=rand(3,1)), 'patworks:data:Responses');
            testCase.verifyError(@() patworks.SpectralData(rand(4,3), Y=rand(4,2), ResponseNames="a"), ...
                'patworks:data:Responses');
            testCase.verifyError(@() patworks.SpectralData(rand(4,3), SampleID=1:3), 'patworks:data:SampleID');
            testCase.verifyError(@() patworks.SpectralData(rand(4,3), Samples=table((1:3).')), ...
                'patworks:data:Samples');
        end

        function rowAndColumnSubsetsStayAligned(testCase)
            d = example();
            sub = d.rows([5 2]);
            testCase.verifyEqual(sub.X, d.X([5 2],:));
            testCase.verifyEqual(sub.Y, d.Y([5 2]));
            testCase.verifyEqual(sub.SampleID, ["S5";"S2"]);
            win = d.window(1100, 1300);
            testCase.verifyEqual(win.Axis, [1100 1200 1300]);
            testCase.verifyEqual(win.X, d.X(:,2:4));
            testCase.verifyEqual(win.Y, d.Y);
            both = d.select(logical([1 0 1 0 1 0]), [1 5]);
            testCase.verifyEqual(both.X, d.X([1 3 5],[1 5]));
            testCase.verifyEqual(both.Axis, [1000 1400]);
            testCase.verifyError(@() d.window(5000, 6000), 'patworks:data:EmptyWindow');
            testCase.verifyError(@() d.rows(9), 'patworks:data:Index');
        end

        function rolesAndMetadataColumnsSelectRows(testCase)
            d = example();
            cal = d.role("Calibration");
            testCase.verifyEqual(cal.NumSamples, 4);
            testCase.verifyTrue(all(cal.Samples.Role == "calibration"));
            batch = d.where("Batch", 2);
            testCase.verifyEqual(batch.SampleID, ["S2";"S4";"S6"]);
            testCase.verifyError(@() d.role("missing"), 'patworks:data:UnknownRole');
            testCase.verifyError(@() d.where("Nope", 1), 'patworks:data:NoColumn');
            plain = patworks.SpectralData(rand(3,2));
            testCase.verifyError(@() plain.role("calibration"), 'patworks:data:NoRole');
        end

        function responseKeepsNamedResponsesWithTheirUnits(testCase)
            X = magic(4);
            Y = [1 10 100; 2 20 200; 3 30 300; 4 40 400];
            d = patworks.SpectralData(X, Y=Y, ResponseNames=["A" "B" "C"], ...
                ResponseUnits=["mg" "%" "g/L"], SampleIDs=["s1" "s2" "s3" "s4"]);
            one = d.response("B");
            testCase.verifyEqual(one.Y, Y(:, 2));
            testCase.verifyEqual(one.ResponseNames, "B");
            testCase.verifyEqual(one.ResponseUnits, "%");
            testCase.verifyEqual(one.X, X);
            testCase.verifyEqual(one.SampleID, d.SampleID);
            two = d.response([3 1]);                       % by column, in the order given
            testCase.verifyEqual(two.Y, Y(:, [3 1]));
            testCase.verifyEqual(two.ResponseNames, ["C" "A"]);
            testCase.verifyEqual(d.NumResponses, 3);       % a value: d is unchanged
            testCase.verifyError(@() d.response("Nope"), 'patworks:data:UnknownResponse');
            testCase.verifyError(@() d.response(4), 'patworks:data:UnknownResponse');
        end

        function noRoleErrorPointsToMakeSplits(testCase)
            plain = patworks.SpectralData(rand(3,2));
            try
                plain.role("calibration");
                testCase.verifyFail("role on data without a Role column must error.");
            catch problem
                testCase.verifyEqual(string(problem.identifier), "patworks:data:NoRole");
                testCase.verifySubstring(problem.message, "makeSplits");
            end
        end

        function versionIsTheContentsVersion(testCase)
            value = patworks.version;
            testCase.verifyClass(value, 'string');
            testCase.verifyMatches(value, "^\d+\.\d+\.\d+");
            root = fileparts(fileparts(mfilename('fullpath')));
            contents = fileread(fullfile(root, '+patworks', 'Contents.m'));
            testCase.verifySubstring(contents, "Version " + value);
        end

        function withXKeepsSamplesAndChecksWidth(testCase)
            d = example();
            doubled = d.withX(2*d.X);
            testCase.verifyEqual(doubled.X, 2*d.X);
            testCase.verifyEqual(doubled.Samples, d.Samples);
            narrow = d.withX(d.X(:,1:2), [1 2]);
            testCase.verifyEqual(narrow.Axis, [1 2]);
            testCase.verifyError(@() d.withX(d.X(:,1:2)), 'patworks:data:Axis');
        end

        function labelsMetadataAndDisplay(testCase)
            d = example();
            testCase.verifyEqual(d.axisLabel(), "Wavelength (nm)");
            m = d.metadata();
            testCase.verifyEqual(m.XAxis, d.Axis);
            testCase.verifyEqual(m.XAxisUnits, "nm");
            testCase.verifyEqual(m.SampleIDs, d.SampleID);
            unitless = patworks.SpectralData(d.X, Axis=d.Axis);
            testCase.verifyFalse(isfield(unitless.metadata(), 'XAxisUnits'));
            schema = fit(patworks.io.FeatureSchema(), unitless.X, Metadata=unitless.metadata());
            testCase.verifyEqual(schema.Schema.XAxis, d.Axis);   % no empty unit name to reject
            text = evalc('disp(d)');
            testCase.verifyTrue(contains(text, "6 samples x 5 variables"));
            testCase.verifyTrue(contains(text, "calibration (4)"));
        end

        function preprocessingKeepsTheSpectralAxis(testCase)
            d = example();
            [out, fitted] = patworks.preprocessing.SNV().fitTransform(d);
            testCase.verifyClass(out, 'patworks.SpectralData');
            testCase.verifyEqual(out.X, patworks.preprocessing.SNV().fitTransform(d.X), AbsTol=1e-14);
            testCase.verifyEqual(out.Axis, d.Axis);
            testCase.verifyEqual(out.Samples, d.Samples);
            testCase.verifyClass(fitted.transform(d), 'patworks.SpectralData');
            testCase.verifyClass(fitted.transform(d.X), 'double');
        end

        function selectionSubsetsTheAxis(testCase)
            d = example();
            % Positions are axis values (nm) on SpectralData: [1100, 1300] inclusive.
            selected = patworks.preprocessing.RangeSelector(Start=1100, End=1300).fitTransform(d);
            testCase.verifyClass(selected, 'patworks.SpectralData');
            testCase.verifyEqual(selected.X, d.X(:,2:4));
            testCase.verifyEqual(selected.Axis, d.Axis(2:4));
        end

        function projectionsReturnNumericScores(testCase)
            d = example();
            scores = patworks.decomposition.PCA(NumComponents=2).fitTransform(d);
            testCase.verifyClass(scores, 'double');
            testCase.verifySize(scores, [6 2]);
        end

        function modelsTakeResponsesFromTheData(testCase)
            d = example();
            template = patworks.regression.PLS(NumComponents=2);
            fromData = template.fit(d);
            fromMatrix = template.fit(d.X, d.Y);
            testCase.verifyEqual(fromData.predict(d), fromMatrix.predict(d.X), AbsTol=1e-12);
            testCase.verifyEqual(fromData.score(d), fromMatrix.score(d.X, d.Y), AbsTol=1e-12);
            testCase.verifyEqual(fromData.predictAllComponents(d), ...
                fromMatrix.predictAllComponents(d.X), AbsTol=1e-12);
            explicit = template.fit(d, 10*d.Y);
            testCase.verifyEqual(explicit.predict(d), 10*fromData.predict(d), AbsTol=1e-9);
        end

        function pipelinesAcceptSpectralData(testCase)
            d = example();
            pipe = patworks.Pipeline({patworks.preprocessing.SNV(), ...
                patworks.preprocessing.MeanCenter(), patworks.regression.PLS(NumComponents=2)});
            fitted = pipe.fit(d);
            reference = pipe.fit(d.X, d.Y);
            testCase.verifyEqual(fitted.predict(d), reference.predict(d.X), AbsTol=1e-12);
            testCase.verifyEqual(fitted.score(d), reference.score(d.X, d.Y), AbsTol=1e-12);
            prep = patworks.Pipeline({patworks.preprocessing.SNV(), patworks.preprocessing.MeanCenter()});
            [out, fittedPrep] = prep.fitTransform(d);
            testCase.verifyClass(out, 'patworks.SpectralData');
            testCase.verifyEqual(out.Axis, d.Axis);
            [partial, metadata] = fittedPrep.transformThrough(d, 1);
            testCase.verifyClass(partial, 'double');
            testCase.verifyEqual(metadata.XAxis, d.Axis);
            testCase.verifyError(@() reference.score(patworks.SpectralData(d.X)), ...
                'patworks:estimator:MissingResponses');
        end

        function studiesLoadWithRolesAndMetadata(testCase)
            beer = patworks.datasets.load("beer");
            testCase.verifyEqual(beer.role("calibration").NumSamples, 40);
            testCase.verifyEqual(beer.role("test").NumSamples, 20);
            testCase.verifyEqual(beer.AxisUnits, "nm");
            raw = patworks.datasets.loadStudy("beer");
            testCase.verifyEqual(beer.role("calibration").X, raw.X);
            testCase.verifyEqual(beer.role("test").Y, raw.yTest(:));

            tablets = patworks.datasets.load("tablets");
            testCase.verifyEqual(tablets.NumSamples, 195 + 2*460 + 2*40);
            testCase.verifyEqual(tablets.role("calibration").NumSamples, 195);
            test2 = tablets.role("test").where("Instrument", 2);
            testCase.verifyEqual(test2.NumSamples, 460);
            rawTablets = patworks.datasets.loadStudy("tablets");
            testCase.verifyEqual(test2.X, rawTablets.XTest2);
            testCase.verifyEqual(tablets.role("test").where("Instrument", 1).SampleID, test2.SampleID);
            testCase.verifyEqual(tablets.Info.ReferenceUncertainty, rawTablets.ReferenceUncertainty);
            testCase.verifyTrue(all(ismember({'Weight','Hardness'}, tablets.Samples.Properties.VariableNames)));

            corn = patworks.datasets.load("corn");
            testCase.verifyEqual(corn.NumSamples, 240);
            testCase.verifyEqual(corn.NumResponses, 4);
            testCase.verifyEqual(unique(corn.Samples.Instrument), ["m5";"mp5";"mp6"]);

            barley = patworks.datasets.load("barley");
            testCase.verifyTrue(all(isnan(barley.role("unassayed").Y)));
            testCase.verifyFalse(any(isnan(barley.role("calibration").Y)));

            glucose = patworks.datasets.load("glucose");
            testCase.verifyNumElements(unique(glucose.Samples.Batch), 37);
            testCase.verifyEqual(unique(glucose.Samples.Set).', 1:5);
            testCase.verifyEqual(glucose.AxisName, "Wavenumber");   % cm^-1 axis, not a wavelength
            testCase.verifyEqual(glucose.Info.SignalLabel, "Raman intensity");
            testCase.verifyEqual(tablets.Info.SignalLabel, "Absorbance");

            iris = patworks.datasets.load("iris");
            testCase.verifyEqual(categories(iris.Samples.Class), {'setosa';'versicolor';'virginica'});
            testCase.verifyError(@() patworks.datasets.load("dorrit"), 'patworks:datasets:Multiway');
        end
    end
end

function d = example()
    X = [1 2 3 4 5; 2 3 5 4 6; 1 1 2 3 3; 4 2 5 1 3; 2 5 3 6 4; 3 3 4 4 5] + 0.1*(1:6).';
    samples = table(["S1";"S2";"S3";"S4";"S5";"S6"], ...
        ["calibration";"calibration";"test";"calibration";"test";"calibration"], ...
        [1;2;1;2;1;2], 'VariableNames', {'SampleID','Role','Batch'});
    d = patworks.SpectralData(X, Axis=1000:100:1400, AxisName="Wavelength", AxisUnits="nm", ...
        Y=[1.2;2.1;0.9;2.8;3.3;2.4], ResponseNames="API", ResponseUnits="mg", ...
        Samples=samples, Name="example");
end
