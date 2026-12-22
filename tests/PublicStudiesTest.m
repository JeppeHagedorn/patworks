classdef PublicStudiesTest < matlab.unittest.TestCase
    %PublicStudiesTest - Verify credited native study data and identities
    %   Numeric pins come from the original public data, independently read
    %   during preparation. Tests require only the bundled study resources.

    properties (TestParameter)
        studyName=struct('beer',"beer",'iris',"iris", ...
            'corn',"corn",'dorrit',"dorrit", ...
            'tablets',"tablets",'barley',"barley",'straw',"straw",'glucose',"glucose")
    end

    methods (TestClassSetup)
        function addSourceFolder(testCase)
            root=fileparts(fileparts(mfilename('fullpath')));
            testCase.applyFixture(matlab.unittest.fixtures.PathFixture(root));
        end
    end

    methods (Test,TestTags={'Unit','Datasets'})
        function beerRetainsSuppliedCalibrationAndTestSplit(testCase)
            data=patworks.datasets.loadStudy("beer");
            testCase.verifyEqual(data.Task,"regression");
            testCase.verifySize(data.X,[40 926]);
            testCase.verifySize(data.y,[40 1]);
            testCase.verifySize(data.XTest,[20 926]);
            testCase.verifySize(data.yTest,[20 1]);
            testCase.verifyEqual(data.XAxis,400:2:2250);
            testCase.verifyEqual(data.X(1,1:5), ...
                [.809228 .839166 .857076 .874258 .884267],AbsTol=1e-9);
            testCase.verifyEqual(data.XTest(1,1:5), ...
                [.819094 .846816 .864817 .886129 .899723],AbsTol=1e-9);
            testCase.verifyEqual(data.X(end,end),3.618264,AbsTol=1e-9);
            testCase.verifyEqual(data.XTest(end,end),3.6110899,AbsTol=1e-9);
            testCase.verifyEqual(data.y(1:5), ...
                [4.23;6.02;6.4899998;8.9200001;8.9799995],AbsTol=1e-7);
            testCase.verifyEqual(data.yTest(1:5), ...
                [4.2399998;7.1399999;10.0699997;10.3900003;10.5100002],AbsTol=1e-7);
            testCase.verifyEqual(data.y(end),18.7600002,AbsTol=1e-7);
            testCase.verifyEqual(data.yTest(end),16.1700001,AbsTol=1e-7);
            merged=zeros(60,1);
            testRows=2:3:59;
            calibrationRows=setdiff(1:60,testRows);
            merged(testRows)=data.yTest;
            merged(calibrationRows)=data.y;
            testCase.verifyGreaterThanOrEqual(diff(merged),zeros(59,1));
            testCase.verifyEmpty(data.ClassValues);
            testCase.verifyEmpty(data.ClassNames);
        end

        function irisUsesCorrectedPublicMeasurementsAndOriginalClasses(testCase)
            data=patworks.datasets.loadStudy("iris");
            testCase.verifyEqual(data.Task,"classification");
            testCase.verifySize(data.X,[150 4]);
            testCase.verifyEqual(data.X(1,:),[5.1 3.5 1.4 .2]);
            testCase.verifyEqual(data.X(35,:),[4.9 3.1 1.5 .2]);
            testCase.verifyEqual(data.X(38,:),[4.9 3.6 1.4 .1]);
            testCase.verifyEqual(data.X(150,:),[5.9 3 5.1 1.8]);
            testCase.verifyEqual(data.y,[ones(50,1);2*ones(50,1);3*ones(50,1)]);
            testCase.verifyEqual(data.ClassValues,[1;2;3]);
            testCase.verifySize(data.ClassNames,[3 1]);
            testCase.verifyTrue(all(contains(lower(data.ClassNames), ...
                ["setosa";"versicolor";"virginica"])));
            testCase.verifyNumElements(data.XAxis,4);
            testCase.verifyEmpty(data.XTest);
            testCase.verifyEmpty(data.yTest);
        end


        function cornRetainsThreeAlignedInstrumentsAndFourResponses(testCase)
            data=patworks.datasets.loadStudy("corn");
            testCase.verifyEqual(data.Task,"regression");
            testCase.verifySize(data.X,[80 700]);
            testCase.verifySize(data.Blocks.m5,[80 700]);
            testCase.verifySize(data.Blocks.mp5,[80 700]);
            testCase.verifySize(data.Blocks.mp6,[80 700]);
            testCase.verifyEqual(data.X,data.Blocks.m5);
            testCase.verifyEqual(data.XAxis,1100:2:2498);
            testCase.verifyEqual(data.Blocks.m5(1,1:5), ...
                [.0444948 .0443834 .0442581 .0442124 .0441836],AbsTol=1e-10);
            testCase.verifyEqual(data.Blocks.mp5(1,1:5), ...
                [-.0124404 -.0125138 -.0125496 -.0125191 -.0124683],AbsTol=1e-10);
            testCase.verifyEqual(data.Blocks.mp6(1,1:5), ...
                [-.0227014 -.0228025 -.0228795 -.0229137 -.0229022],AbsTol=1e-10);
            testCase.verifyEqual( ...
                [data.Blocks.m5(end,end),data.Blocks.mp5(end,end),data.Blocks.mp6(end,end)], ...
                [.728245 .712129 .702071],AbsTol=1e-10);
            testCase.verifySize(data.Responses,[80 4]);
            testCase.verifyEqual(data.Responses(1,:),[10.448 3.687 8.746 64.838],AbsTol=1e-10);
            testCase.verifyEqual(data.Responses(80,:),[10.977 3.328 8.428 64.853],AbsTol=1e-10);
            testCase.verifyEqual(data.y,data.Responses(:,1));
            testCase.verifyEqual(data.ResponseNames,["moisture","oil","protein","starch"]);
            testCase.verifySize(data.ResponseUnits,[1 4]);
            testCase.verifyTrue(all(strlength(data.ResponseUnits)>0));
            testCase.verifyEqual(data.OriginalRows,(1:80)');
            testCase.verifyEqual(data.SampleIDs,string((1:80)'));
            testCase.verifyEmpty(data.XTest);
            testCase.verifyEmpty(data.yTest);
        end

        function dorritPreservesIncludedRowsTensorModesAndReferences(testCase)
            data=patworks.datasets.loadStudy("dorrit");
            includedRows=[1 4 6 7 8 9 11:27]';
            sampleCodes=[10 4 13 14 15 16 6 2 3 11 8 5 17:27];
            testCase.verifyEqual(data.Task,"multiway");
            testCase.verifySize(data.Tensor,[23 116 18]);
            testCase.verifyEqual(data.SampleMode,1);
            testCase.verifyEqual(data.ModeNames,["sample","emission","excitation"]);
            testCase.verifyEqual(data.AxisUnits,["sample code","nm","nm"]);
            testCase.verifyEqual(data.Axes{1},sampleCodes);
            testCase.verifyEqual(data.Axes{2},251:2:481);
            testCase.verifyEqual(data.Axes{3},230:5:315);
            testCase.verifyEqual(data.OriginalRows,includedRows);
            testCase.verifyEqual(data.SampleIDs,string(includedRows));
            testCase.verifyEqual(data.Tensor(1,1,1),3.119,AbsTol=1e-10);
            testCase.verifyEqual(data.Tensor(1,1,5),28.929,AbsTol=1e-10);
            testCase.verifyEqual(data.Tensor(8,53,10),246.583,AbsTol=1e-10);
            testCase.verifyEqual(data.Tensor(23,116,18),.379,AbsTol=1e-10);
            testCase.verifySize(data.Responses,[23 4]);
            testCase.verifyEqual(data.Responses(1,:),[0 0 0 55]);
            testCase.verifyEqual(data.Responses(end,:),[3.5 2 700 80]);
            testCase.verifyEmpty(data.X);
            testCase.verifyEmpty(data.y);
            testCase.verifyEmpty(data.XTest);
            testCase.verifyEmpty(data.yTest);
        end

        function tabletsBarleyStrawAndGlucosePreservePartitionsAndMetadata(testCase)
            tab = patworks.datasets.loadStudy("tablets");
            testCase.verifySize(tab.X, [195, 650]);
            testCase.verifySize(tab.y, [195, 1]);
            testCase.verifySize(tab.XTest, [460, 650]);
            testCase.verifySize(tab.yTest, [460, 1]);
            testCase.verifySize(tab.XTest2, [460, 650]);
            testCase.verifySize(tab.TransferStandards.Primary, [40, 650]);
            testCase.verifySize(tab.TransferStandards.Secondary, [40, 650]);
            testCase.verifyEqual(tab.XAxis, 600:2:1898);
            testCase.verifyEqual(tab.ReferenceUncertainty, 1.3, AbsTol=1e-12);
            testCase.verifyEqual(tab.ResponseNames, ["weight", "hardness", "assay"]);

            bar = patworks.datasets.loadStudy("barley");
            testCase.verifySize(bar.X, [308, 700]);
            testCase.verifySize(bar.XUnassayed, [80, 700]);
            testCase.verifyEqual(bar.XAxis, 1100:2:2498);
            testCase.verifyTrue(all(ismember(["Greenhouse"; "Outdoor"; "Field"], bar.GrowthLocation)));

            str = patworks.datasets.loadStudy("straw");
            testCase.verifySize(str.X, [909, 1049]);
            testCase.verifySize(str.XUnassayed, [203, 1049]);
            testCase.verifyEqual(str.XAxis, 400:2:2496);
            testCase.verifyEqual(str.DroppedNaNWavelengthsNm, 2498);

            glc = patworks.datasets.loadStudy("glucose");
            testCase.verifySize(glc.X, [786, 2729]);
            testCase.verifyEqual(unique(glc.BatchID), (1:5).');
        end

        function glucoseFileIsAsDocumented(testCase)
            % The raw file: what docs/DATA.md and the help of load say about
            % its repeated spectra and about sets 1 and 2. The numbers were
            % counted from glucose.mat in Python, outside PATworks.
            s = patworks.datasets.loadStudy("glucose");
            [~, order] = sort(s.SampleIDs);
            id = s.SampleIDs(order);
            repeated = find(id(1:end - 1) == id(2:end));
            first = order(repeated);
            second = order(repeated + 1);
            testCase.verifyNumElements(unique([first; second]), 2 * 58);
            testCase.verifyEqual(s.X(first, :), s.X(second, :));
            testCase.verifyEqual(size(unique(s.X, 'rows'), 1), 728);
            set = double(s.BatchID(:));
            testCase.verifyEqual(accumarray(set, 1).', [333 171 122 129 31]);
            testCase.verifyEqual(nnz(set(first) == 1 & set(second) == 2), 24);
            testCase.verifyEqual(nnz(set(first) ~= set(second)), 24);
            difference = abs(s.y(first) - s.y(second));
            testCase.verifyEqual(nnz(difference), 54);
            testCase.verifyEqual(median(difference), 0.4, AbsTol=1e-12);
            testCase.verifyEqual(max(difference), 7.9, AbsTol=1e-12);
            testCase.verifyEqual(nnz(difference > 2 + 1e-9), 4);
            code = extractBefore(lower(s.SampleIDs), 8);   % "bio" and four digits
            testCase.verifyNumElements(unique(code), 37);
            testCase.verifyEqual(unique(code(set == 1)), unique(code(set == 2)));
            perSet = arrayfun(@(k) numel(unique(code(set == k))), 1:5);
            testCase.verifyEqual(perSet, [22 22 4 9 2]);
        end

        function glucoseBatchesAreRealAndSpectraAreNotRepeated(testCase)
            % load: Batch is the code of the SampleID, Set the stored label,
            % one row per spectrum. Counts and sums from Python.
            d = patworks.datasets.load("glucose");
            testCase.verifyEqual([d.NumSamples, d.NumVariables], [728 2729]);
            testCase.verifyNumElements(unique(d.SampleID), 728);
            batch = d.Samples.Batch;
            set = d.Samples.Set;
            testCase.verifyClass(batch, 'string');
            testCase.verifyEqual(batch, extractBefore(lower(d.SampleID), 8));
            [names, ~, position] = unique(batch);
            testCase.verifyNumElements(names, 37);
            % Smallest and largest batch, and one whose IDs read "bio8125 ny".
            sizes = accumarray(position, 1);
            testCase.verifyEqual(sizes(ismember(names, ["bio8125" "bio8164" "bio8287"])).', [16 7 35]);
            testCase.verifyEqual([min(sizes) max(sizes)], [7 35]);
            testCase.verifyEqual(accumarray(set, 1).', [306 141 122 128 31]);
            perSet = arrayfun(@(k) numel(unique(batch(set == k))), 1:5);
            testCase.verifyEqual(perSet, [22 21 4 9 2]);
            testCase.verifyEmpty(setdiff(batch(set == 2), batch(set == 1)));
            testCase.verifyEqual(setdiff(batch(set == 1), batch(set == 2)), "bio8164");
            testCase.verifyNumElements(unique(batch(set <= 3)), 26);
            testCase.verifyNumElements(unique(batch(set >= 4)), 11);
            testCase.verifyEmpty(intersect(batch(set <= 3), batch(set >= 4)));
            testCase.verifyEqual(sum(d.Y), 13644.2, AbsTol=1e-8);
            testCase.verifyEqual([min(d.Y) max(d.Y)], [0.1 47.8], AbsTol=1e-12);
        end

        function glucoseSampleIDsSortBatchesIntoTimeOrder(testCase)
            % docs/MONITORING.md and glucoseMonitoring sort the new batches
            % by SampleID: two of them are not stored in time order.
            d = patworks.datasets.load("glucose").where("Set", [4 5]);
            testCase.verifyEqual(batchesOutOfOrder(d), ["bio8436"; "bio8438"]);
            [~, order] = sort(d.SampleID);
            d = d.rows(order);
            testCase.verifyEmpty(batchesOutOfOrder(d));
            batch = d.Samples.Batch;
            testCase.verifyEqual(nnz(batch(1:end - 1) ~= batch(2:end)), 10);   % 11 unbroken blocks
        end

        function glucoseAveragedReferencesCanBeTraced(testCase)
            d = patworks.datasets.load("glucose");
            s = patworks.datasets.loadStudy("glucose");
            averaged = d.Info.AveragedReferences;
            testCase.verifyEqual(height(averaged), 58);
            testCase.verifyEqual(d.SampleID(d.Samples.NumReferences == 2), averaged.SampleID);
            testCase.verifyEqual(accumarray(d.Samples.NumReferences, 1).', [670 58]);
            for copy = 1:2
                rows = averaged.SourceRows(:, copy);
                testCase.verifyEqual(s.SampleIDs(rows), averaged.SampleID);
                testCase.verifyEqual(s.y(rows), averaged.References(:, copy));
                testCase.verifyEqual(double(s.BatchID(rows)), averaged.Sets(:, copy));
            end
            [~, row] = ismember(averaged.SampleID, d.SampleID);
            testCase.verifyEqual(d.Y(row), sum(averaged.References, 2) / 2, AbsTol=1e-12);
            testCase.verifyEqual(d.Samples.Set(row), min(averaged.Sets, [], 2));
            testCase.verifyEqual(nnz(averaged.Sets(:, 1) ~= averaged.Sets(:, 2)), 24);
            % One pair by hand: file rows 235 (25.0 g/L) and 254 (22.7 g/L).
            one = averaged(averaged.SampleID == "bio8159_20200111-093207", :);
            testCase.verifyEqual(one.SourceRows, [235 254]);
            testCase.verifyEqual(d.Y(d.SampleID == one.SampleID), 23.85, AbsTol=1e-12);
            % Every spectrum and every single reference is the stored one.
            [~, source] = ismember(d.SampleID, s.SampleIDs);
            testCase.verifyEqual(d.X, s.X(source, :));
            single = d.Samples.NumReferences == 1;
            testCase.verifyEqual(d.Y(single), s.y(source(single)));
        end

        function everyStudyIdentifiesBundledResourceAndOriginalCredit(testCase,studyName)
            data=patworks.datasets.loadStudy(studyName);
            studyFolder=fullfile(fileparts(which('patworks.datasets.loadStudy')),'data','studies');
            testCase.verifyEqual(data.Name,studyName);
            testCase.verifyClass(data.Name,'string');
            testCase.verifySize(data.Task,[1 1]);
            testCase.verifyClass(data.Task,'string');
            testCase.verifyEqual(data.SourceFile,string(fullfile(studyFolder,studyName+".mat")));
            testCase.verifyTrue(isfile(data.SourceFile));
            testCase.verifyClass(data.Citation,'string');
            testCase.verifySize(data.Citation,[1 1]);
            testCase.verifyGreaterThan(strlength(data.Citation),0);
            testCase.verifyClass(data.SourceURL,'string');
            testCase.verifySize(data.SourceURL,[1 1]);
            testCase.verifyTrue(startsWith(data.SourceURL,["https://","http://"]));
            testCase.verifyClass(data.Authors,'string');
            testCase.verifyEqual(size(data.Authors,1),1);
            testCase.verifyNotEmpty(data.Authors);
            testCase.verifyTrue(all(strlength(data.Authors)>0));
            testCase.verifyClass(data.ResourceSHA256,'string');
            testCase.verifySize(data.ResourceSHA256,[1 1]);
            testCase.verifyNotEmpty(regexp(char(data.ResourceSHA256),'^[0-9a-f]{64}$','once'));
            testCase.verifyClass(data.Provenance,'struct');
            testCase.verifySize(data.Provenance,[1 1]);
            testCase.verifyEqual(string(data.Provenance.Name),studyName);
            testCase.verifyEqual(string(data.Provenance.SHA256),data.ResourceSHA256);
            testCase.verifyEqual(string(data.Provenance.Citation),data.Citation);
            testCase.verifyEqual(string(data.Provenance.SourceURL),data.SourceURL);
            testCase.verifyGreaterThan(strlength(string(data.Provenance.Terms)),0);
            testCase.verifyClass(data.X,'double');
            testCase.verifyClass(data.y,'double');
            testCase.verifyClass(data.XTest,'double');
            testCase.verifyClass(data.yTest,'double');
            testCase.verifyClass(data.XAxis,'double');
            testCase.verifyClass(data.ClassValues,'double');
            testCase.verifyClass(data.ClassNames,'string');
            testCase.verifyEqual(size(data.ClassNames,2),1);
        end

        function loadingPreservesCallerRandomStreamPathAndFolder(testCase,studyName)
            stream=RandStream.getGlobalStream;
            streamState=stream.State;
            randomState=rng;
            previousPath=path;
            previousFolder=pwd;
            patworks.datasets.loadStudy(studyName);
            testCase.verifyEqual(RandStream.getGlobalStream,stream);
            testCase.verifyEqual(stream.State,streamState);
            testCase.verifyEqual(rng,randomState);
            testCase.verifyEqual(path,previousPath);
            testCase.verifyEqual(pwd,previousFolder);
        end

        function returnedValueMutationCannotChangeFutureLoads(testCase,studyName)
            original=patworks.datasets.loadStudy(studyName);
            modified=patworks.datasets.loadStudy(studyName);
            modified.X=pi;
            modified.y=-1;
            modified.Citation="Caller edit";
            modified.Authors="Caller";
            modified.Provenance.Name="Caller edit";
            reloaded=patworks.datasets.loadStudy(studyName);
            testCase.verifyNotEqual(modified,original);
            testCase.verifyEqual(reloaded,original);
        end

        function nestedCornBlocksAndDorritTensorAlsoHaveValueSemantics(testCase)
            corn=patworks.datasets.loadStudy("corn");
            dorrit=patworks.datasets.loadStudy("dorrit");
            corn.Blocks.mp5(1,1)=999;
            dorrit.Tensor(1,1,1)=999;
            reloadedCorn=patworks.datasets.loadStudy("corn");
            reloadedDorrit=patworks.datasets.loadStudy("dorrit");
            testCase.verifyEqual(reloadedCorn.Blocks.mp5(1,1),-.0124404,AbsTol=1e-10);
            testCase.verifyEqual(reloadedDorrit.Tensor(1,1,1),3.119,AbsTol=1e-10);
        end

        function unknownStudyReportsSupportedNames(testCase)
            testCase.verifyError(@()patworks.datasets.loadStudy("unknown"), ...
                'patworks:datasets:UnknownStudy');
        end

        function numericStudyNameIsRejected(testCase)
            testCase.verifyError(@()patworks.datasets.loadStudy(1), ...
                'MATLAB:validators:mustBeTextScalar');
        end
    end
end

function names = batchesOutOfOrder(d)
    % Batches whose rows are not in the order of their time stamps.
    stamp = extractAfter(d.SampleID, "_");
    names = unique(d.Samples.Batch);
    names = names(arrayfun(@(b) ~issorted(stamp(d.Samples.Batch == b)), names));
end
