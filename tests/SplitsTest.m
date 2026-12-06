classdef SplitsTest < matlab.unittest.TestCase
    %SplitsTest - Verify reproducible partitions and forward-time validation

    properties (TestParameter)
        invalidSettings = struct( ...
            'missingGroups',struct('Count',12,'Options',{{'Method','group'}}, ...
                'ID','patworks:modelSelection:InvalidSplitSettings'), ...
            'missingLabels',struct('Count',12,'Options',{{'Method','stratified'}}, ...
                'ID','patworks:modelSelection:InvalidSplitSettings'), ...
            'groupLength',struct('Count',12,'Options',{{'Groups',[1;2;3]}}, ...
                'ID','patworks:modelSelection:InvalidSplitSettings'), ...
            'nonfiniteLabels',struct('Count',4,'Options',{{'Method','holdout','Labels',[1;1;2;NaN]}}, ...
                'ID','patworks:modelSelection:InvalidSplitSettings'), ...
            'fewGroups',struct('Count',6,'Options',{{'Method','group','Groups',[1;1;1;2;2;2],'NumFolds',3}}, ...
                'ID','patworks:modelSelection:InvalidSplitSettings'), ...
            'mixedGroupLabels',struct('Count',6,'Options',{{'Method','stratified','Groups',[1;1;2;2;3;3],'Labels',[1;2;1;1;2;2],'NumFolds',2}}, ...
                'ID','patworks:modelSelection:InvalidSplitSettings'), ...
            'fewClassRows',struct('Count',6,'Options',{{'Method','stratified','Labels',[1;1;1;1;2;2],'NumFolds',3}}, ...
                'ID','patworks:modelSelection:InsufficientClasses'), ...
            'singletonHoldoutClass',struct('Count',4,'Options',{{'Method','holdout','Labels',[1;1;1;2]}}, ...
                'ID','patworks:modelSelection:InsufficientClasses'), ...
            'singleHoldoutGroup',struct('Count',4,'Options',{{'Method','holdout','Groups',ones(4,1)}}, ...
                'ID','patworks:modelSelection:InvalidSplitSettings'), ...
            'timeRepeats',struct('Count',20,'Options',{{'Method','time','NumRepeats',2}}, ...
                'ID','patworks:modelSelection:InvalidSplitSettings'), ...
            'timeGroups',struct('Count',20,'Options',{{'Method','time','Groups',(1:20).'}}, ...
                'ID','patworks:modelSelection:InvalidSplitSettings'), ...
            'oversizedTime',struct('Count',20,'Options',{{'Method','time','InitialTrainSize',10,'TestSize',3,'NumFolds',4}}, ...
                'ID','patworks:modelSelection:InvalidSplitSettings'), ...
            'fractionalTime',struct('Count',20,'Options',{{'Method','time','InitialTrainSize',2.5}}, ...
                'ID','patworks:modelSelection:InvalidSplitSettings'), ...
            'nonScalarTime',struct('Count',20,'Options',{{'Method','time','InitialTrainSize',[2 3]}}, ...
                'ID','patworks:modelSelection:InvalidSplitSettings'), ...
            'ignoredTimeSetting',struct('Count',20,'Options',{{'Method','kfold','Gap',1}}, ...
                'ID','patworks:modelSelection:InvalidSplitSettings'), ...
            'ignoredLabels',struct('Count',20,'Options',{{'Method','kfold','Labels',ones(20,1)}}, ...
                'ID','patworks:modelSelection:InvalidSplitSettings'))
        invalidIndices = struct( ...
            'duplicateTrain',struct('TrainIndices',[1;1;2],'TestIndices',[3;4]), ...
            'duplicateTest',struct('TrainIndices',[1;2],'TestIndices',[3;3]), ...
            'overlap',struct('TrainIndices',[1;2],'TestIndices',[2;3]), ...
            'outside',struct('TrainIndices',[1;2],'TestIndices',[8;9]), ...
            'zeroIndex',struct('TrainIndices',[0;1],'TestIndices',[3;4]), ...
            'fractionalIndex',struct('TrainIndices',[1;2],'TestIndices',[3.5;4]), ...
            'emptyTrain',struct('TrainIndices',[],'TestIndices',[3;4]), ...
            'emptyTest',struct('TrainIndices',[1;2],'TestIndices',[]), ...
            'shortMask',struct('TrainIndices',logical([1;0]),'TestIndices',[3;4]))
    end

    methods (TestClassSetup)
        function addSource(testCase)
            root = fileparts(fileparts(mfilename('fullpath')));
            testCase.applyFixture(matlab.unittest.fixtures.PathFixture(root));
        end
    end

    methods (Test)
        function seededPartitionsPreserveTheGlobalRandomState(testCase)
            before = rng;
            first = patworks.modelSelection.makeSplits(20,Seed=13);
            repeated = patworks.modelSelection.makeSplits(20,Seed=13);
            other = patworks.modelSelection.makeSplits(20,Seed=14);

            testCase.verifyEqual(rng,before);
            testCase.verifyEqual(first,repeated);
            testCase.verifyNotEqual(first,other);
            testCase.verifySize(first,[1 5]);
        end

        function repeatedFoldsCoverEverySampleOncePerRepeat(testCase)
            splits = patworks.modelSelection.makeSplits(18,NumFolds=3,NumRepeats=2);
            summary = splitSummary(splits,18,[],[]);

            testCase.verifySize(splits,[1 6]);
            testCase.verifyEqual(summary.Coverage,2*ones(18,1));
            testCase.verifyEqual(summary.TestSizes,6*ones(6,1));
            testCase.verifyEqual(summary.Overlaps,zeros(6,1));
        end

        function unequalGroupsStayTogetherAcrossFolds(testCase)
            groups = repelem((1:8).',[2;5;3;4;2;6;3;7]);
            splits = patworks.modelSelection.makeSplits(32, ...
                Method='group',NumFolds=4,Groups=groups);
            summary = splitSummary(splits,32,groups,[]);

            testCase.verifyEqual(summary.GroupOverlaps,zeros(4,1));
            testCase.verifyEqual(summary.Coverage,ones(32,1));
            testCase.verifyLessThanOrEqual(max(summary.TestSizes)- ...
                min(summary.TestSizes),max(accumarray(groups,1)));
        end

        function kfoldAlsoHonorsSuppliedGroups(testCase)
            groups = repelem((1:10).',2);
            splits = patworks.modelSelection.makeSplits(20,Groups=groups);
            summary = splitSummary(splits,20,groups,[]);

            testCase.verifyEqual(summary.GroupOverlaps,zeros(5,1));
            testCase.verifyEqual(summary.TestSizes,4*ones(5,1));
        end

        function stratificationIncludesEveryClassInEveryFold(testCase)
            labels = repelem((1:3).',15);
            splits = patworks.modelSelection.makeSplits(45, ...
                Method='stratified',NumFolds=5,Labels=labels);
            summary = splitSummary(splits,45,[],labels);

            testCase.verifyEqual(summary.TestClassCounts,3*ones(5,3));
            testCase.verifyEqual(summary.TrainClassCounts,12*ones(5,3));
            testCase.verifyEqual(summary.Coverage,ones(45,1));
        end

        function groupedStratificationKeepsReplicatesTogether(testCase)
            groups = repelem((1:18).',2);
            labels = repelem((1:3).',12);
            splits = patworks.modelSelection.makeSplits(36, ...
                Method='stratified',NumFolds=3,Groups=groups,Labels=labels);
            summary = splitSummary(splits,36,groups,labels);

            testCase.verifyEqual(summary.GroupOverlaps,zeros(3,1));
            testCase.verifyEqual(summary.TestClassCounts,4*ones(3,3));
            testCase.verifyEqual(summary.TrainClassCounts,8*ones(3,3));
        end

        function stratifiedHoldoutRetainsAllClassesInBothParts(testCase)
            labels = [ones(10,1);2*ones(10,1)];
            textLabels = [repmat("low",10,1);repmat("high",10,1)];
            splits = patworks.modelSelection.makeSplits(20, ...
                Method='holdout',Labels=textLabels,TestFraction=.2,NumRepeats=3);
            summary = splitSummary(splits,20,[],labels);

            testCase.verifyEqual(summary.TestClassCounts,2*ones(3,2));
            testCase.verifyEqual(summary.TrainClassCounts,8*ones(3,2));
            testCase.verifyEqual(summary.Overlaps,zeros(3,1));
        end

        function groupedHoldoutSelectsWholeGroups(testCase)
            groups = repelem((1:6).',[2;3;4;5;6;7]);
            splits = patworks.modelSelection.makeSplits(27, ...
                Method='holdout',Groups=groups,TestFraction=.5,NumRepeats=4);
            summary = splitSummary(splits,27,groups,[]);

            testCase.verifyEqual(summary.GroupOverlaps,zeros(4,1));
            testCase.verifyEqual(summary.TestGroupCounts,3*ones(4,1));
            testCase.verifyEqual(summary.TrainGroupCounts,3*ones(4,1));
        end

        function forwardTimeSplitsExcludeTheFutureAndTheGap(testCase)
            splits = patworks.modelSelection.makeSplits(30,Method='time', ...
                NumFolds=3,InitialTrainSize=10,TestSize=5,Gap=2);
            summary = splitSummary(splits,30,[],[]);

            testCase.verifyEqual(splits(1).TrainIndices,(1:10).');
            testCase.verifyEqual(splits(1).TestIndices,(13:17).');
            testCase.verifyEqual(splits(3).TrainIndices,(1:20).');
            testCase.verifyEqual(splits(3).TestIndices,(23:27).');
            testCase.verifyEqual(summary.TimeGaps,2*ones(3,1));
            testCase.verifyEqual(summary.Coverage, ...
                [zeros(12,1);ones(15,1);zeros(3,1)]);
        end

        function timeDefaultsKeepInitialRowsForTraining(testCase)
            splits = patworks.modelSelection.makeSplits(30,Method='time');
            summary = splitSummary(splits,30,[],[]);

            testCase.verifyEqual(summary.Coverage,[zeros(5,1);ones(25,1)]);
            testCase.verifyEqual(summary.TimeGaps,zeros(5,1));
        end

        function invalidConstructionSettingsAreRejected(testCase,invalidSettings)
            testCase.verifyError(@() patworks.modelSelection.makeSplits( ...
                invalidSettings.Count,invalidSettings.Options{:}),invalidSettings.ID);
        end

        function publicValidationRejectsInvalidRowIndices(testCase,invalidIndices)
            [X,y,template] = regressionFixture();

            testCase.verifyError(@() patworks.modelSelection.crossValidate( ...
                template,X,y,Splits=invalidIndices),'patworks:modelSelection:InvalidSplits');
        end

        function publicValidationAcceptsLogicalMasks(testCase)
            [X,y,template] = regressionFixture();
            splits = struct('TrainIndices',logical([1 1 1 1 0 0 0 0]), ...
                'TestIndices',logical([0 0 0 0 1 1 1 1]));
            actual = patworks.modelSelection.crossValidate( ...
                template,X,y,Splits=splits,Scoring='rmse');

            testCase.verifyFalse(actual.IsPartition);
            testCase.verifyEqual(actual.TestCounts,[zeros(4,1);ones(4,1)]);
            testCase.verifyEqual(actual.TestIndices{1},(5:8).');
            testCase.verifyEmpty(actual.OutOfFoldPredictions);
        end

        function repeatedValidationRetainsPredictionsWithoutOverwriting(testCase)
            [X,y,template] = regressionFixture();
            splits = patworks.modelSelection.makeSplits(8,NumFolds=2,NumRepeats=2);
            actual = patworks.modelSelection.crossValidate( ...
                template,X,y,Splits=splits,Scoring='rmse');

            testCase.verifyFalse(actual.IsPartition);
            testCase.verifyEqual(actual.TestCounts,2*ones(8,1));
            testCase.verifyNumElements(actual.SplitPredictions,4);
            testCase.verifyEmpty(actual.OutOfFoldPredictions);
        end
    end
end

function summary = splitSummary(splits, count, groups, labels)
    number = numel(splits);
    summary = struct('Coverage',zeros(count,1),'Overlaps',zeros(number,1), ...
        'GroupOverlaps',zeros(number,1),'TestSizes',zeros(number,1), ...
        'TrainGroupCounts',zeros(number,1),'TestGroupCounts',zeros(number,1), ...
        'TimeGaps',zeros(number,1),'TestClassCounts',[],'TrainClassCounts',[]);
    if ~isempty(labels)
        summary.TestClassCounts = zeros(number,max(labels));
        summary.TrainClassCounts = zeros(number,max(labels));
    end
    for index = 1:number
        train = splits(index).TrainIndices;
        test = splits(index).TestIndices;
        summary.Coverage(test) = summary.Coverage(test)+1;
        summary.Overlaps(index) = numel(intersect(train,test));
        summary.TestSizes(index) = numel(test);
        summary.TimeGaps(index) = min(test)-max(train)-1;
        if ~isempty(groups)
            trainGroups = unique(groups(train));
            testGroups = unique(groups(test));
            summary.GroupOverlaps(index) = numel(intersect(trainGroups,testGroups));
            summary.TrainGroupCounts(index) = numel(trainGroups);
            summary.TestGroupCounts(index) = numel(testGroups);
        end
        if ~isempty(labels)
            summary.TestClassCounts(index,:) = accumarray( ...
                labels(test),1,[max(labels) 1]).';
            summary.TrainClassCounts(index,:) = accumarray( ...
                labels(train),1,[max(labels) 1]).';
        end
    end
end

function [X,y,template] = regressionFixture()
    first = (-3:4).';
    second = [1;-1;2;0;-2;1;0;2];
    X = [first second];
    y = 2*first+.2*second;
    template = patworks.regression.PLS(NumComponents=1);
end
