classdef SelectionStabilityTest < matlab.unittest.TestCase
    %SelectionStabilityTest - Check training-resample selection summaries
    methods (TestClassSetup)
        function addProject(testCase)
            root=fileparts(fileparts(mfilename('fullpath')));
            testCase.applyFixture(matlab.unittest.fixtures.PathFixture(root));
        end
    end
    methods (Test)
        function explicitResamplesHaveAnalyticalFrequenciesAndJaccard(testCase)
            result=patworks.modelSelection.selectionStability(@fixedSelection, ...
                reshape(1:12,4,3),(1:4).',Resamples={[1 2],[2 3],[3 4]});
            testCase.verifyEqual(result.Supports,logical([1 0 1;0 0 1;0 1 1]));
            testCase.verifyEqual(result.SelectionFrequency,[1/3 1/3 1],AbsTol=1e-14);
            testCase.verifyEqual(result.MeanPairwiseJaccard,4/9,AbsTol=1e-14);
            testCase.verifyEqual(result.StableIndices,3);
            testCase.verifyEqual(result.SuccessfulResamples,3);
        end
        function contextContainsOnlySelectedRowsAndWeights(testCase)
            X=reshape(1:18,6,3); rows=[2 4 6].';
            result=patworks.modelSelection.selectionStability(@inspectContext,X, ...
                (101:106).',Resamples={rows},Metadata=struct('XAxis',[10 20 30]), ...
                SampleMetadata=struct('OriginalRow',(1:6).'),SampleWeights=(1:6).');
            testCase.verifyEqual(result.TrainIndices{1},rows);
            testCase.verifyEqual(result.SelectionFrequency,[0 1 0]);
            testCase.verifyEqual(result.XAxis,[10 20 30]);
        end
        function multidimensionalRowMetadataKeepsTrailingDimensions(testCase)
            metadata=struct('Tensor',reshape(1:36,6,2,3));
            result=patworks.modelSelection.selectionStability(@tensorMetadata, ...
                ones(6,2),ones(6,1),Resamples={[2 4]},SampleMetadata=metadata);
            testCase.verifyEqual(result.SelectionFrequency,[1 0]);
        end
        function unseenRowsCannotChangeExplicitTrainingSelection(testCase)
            X=[1 1;2 1;3 1;4 1000];
            first=patworks.modelSelection.selectionStability(@largestVariance,X, ...
                zeros(4,1),Resamples={[1 2 3]});
            X(4,:)=[-1e9 1e9];
            second=patworks.modelSelection.selectionStability(@largestVariance,X, ...
                zeros(4,1),Resamples={[1 2 3]});
            testCase.verifyEqual(first.Supports,second.Supports);
            testCase.verifyEqual(first.StableIndices,1);
        end
        function groupsStayIntactAndSamplingIsReproducible(testCase)
            groups=repelem((1:8).',3);
            first=patworks.modelSelection.selectionStability(@allFeatures, ...
                reshape(1:72,24,3),(1:24).',Groups=groups, ...
                NumResamples=12,SampleFraction=.5,Seed=20);
            second=patworks.modelSelection.selectionStability(@allFeatures, ...
                reshape(1:72,24,3),(1:24).',Groups=groups, ...
                NumResamples=12,SampleFraction=.5,Seed=20);
            testCase.verifyTrue(wholeGroups(first.TrainIndices,groups));
            testCase.verifyEqual(first.TrainIndices,second.TrainIndices);
            testCase.verifyEqual(first.SelectionFrequency,ones(1,3));
            testCase.verifyEqual(first.MeanPairwiseJaccard,1);
        end
        function partialGroupsAndDuplicateRowsAreRejected(testCase)
            testCase.verifyError(@() patworks.modelSelection.selectionStability( ...
                @allFeatures,ones(4,2),ones(4,1),Groups=[1;1;2;2],Resamples={[1 3 4]}), ...
                'patworks:modelSelection:StabilityGroups');
            testCase.verifyError(@() patworks.modelSelection.selectionStability( ...
                @allFeatures,ones(4,2),ones(4,1),Resamples={[1 1 2]}), ...
                'patworks:modelSelection:StabilityRows');
        end
        function failuresAreRecordedWithoutCountingAsUnselectedFeatures(testCase)
            result=patworks.modelSelection.selectionStability(@sometimesFails, ...
                ones(4,2),ones(4,1),Resamples={[1 2],[3 4]},ErrorAction='record');
            testCase.verifyEqual(result.SuccessfulResamples,1);
            testCase.verifyEqual(result.SelectionFrequency,[1 0]);
            testCase.verifyEqual(result.ValidResamples,[true;false]);
            testCase.verifyEqual(result.Failures(2).Identifier,"patworks:test:RejectedResample");
        end
        function emptySelectionsRemainDefinedAndMalformedSupportsFail(testCase)
            result=patworks.modelSelection.selectionStability(@noFeatures, ...
                ones(4,2),ones(4,1),Resamples={[1 2],[3 4]});
            testCase.verifyEqual(result.SelectionFrequency,[0 0]);
            testCase.verifyEqual(result.MeanPairwiseJaccard,1);
            testCase.verifyError(@() patworks.modelSelection.selectionStability( ...
                @badSupport,ones(4,2),ones(4,1),Resamples={[1 2]}), ...
                'patworks:modelSelection:StabilitySupport');
        end
        function callerRandomStreamSurvivesRandomCallbacksAndErrors(testCase)
            stream=RandStream.getGlobalStream(); state=stream.State;
            patworks.modelSelection.selectionStability(@randomSelection, ...
                ones(6,3),ones(6,1),NumResamples=3,Seed=42);
            testCase.verifySameHandle(RandStream.getGlobalStream(),stream);
            testCase.verifyEqual(stream.State,state);
            testCase.verifyError(@() patworks.modelSelection.selectionStability( ...
                @randomError,ones(6,3),ones(6,1),NumResamples=2), ...
                'patworks:test:RandomError');
            testCase.verifySameHandle(RandStream.getGlobalStream(),stream);
            testCase.verifyEqual(stream.State,state);
        end
        function allFailedAndMetadataOverlapAreExplicit(testCase)
            testCase.verifyError(@() patworks.modelSelection.selectionStability( ...
                @randomError,ones(6,3),ones(6,1),NumResamples=2,ErrorAction='record'), ...
                'patworks:modelSelection:StabilityNoSuccess');
            testCase.verifyError(@() patworks.modelSelection.selectionStability( ...
                @allFeatures,ones(6,3),ones(6,1), ...
                Metadata=struct('ID',1),SampleMetadata=struct('ID',(1:6).')), ...
                'patworks:modelSelection:MetadataOverlap');
        end
        function axisMustHaveOneFiniteValuePerVariable(testCase)
            % XAxis is a per-variable field: it stays in Metadata whole and
            % is checked against the three columns before any subset runs.
            testCase.verifyError(@() patworks.modelSelection.selectionStability( ...
                @allFeatures,ones(6,3),ones(6,1),NumResamples=2, ...
                Metadata=struct('XAxis',1:4)), ...
                'patworks:modelSelection:StabilityAxis');
            testCase.verifyError(@() patworks.modelSelection.selectionStability( ...
                @allFeatures,ones(6,3),ones(6,1),NumResamples=2, ...
                Metadata=struct('XAxis',[1100 NaN 1104])), ...
                'patworks:modelSelection:StabilityAxis');
            result=patworks.modelSelection.selectionStability( ...
                @allFeatures,ones(6,3),ones(6,1),NumResamples=2,NJobs=1, ...
                Metadata=struct('XAxis',[1100;1102;1104]));
            testCase.verifyEqual(result.XAxis,[1100 1102 1104]);
        end
    end
end

function selected=fixedSelection(~,~,context)
    selected=logical([ismember(1,context.TrainIndices),ismember(4,context.TrainIndices),true]);
end
function selected=inspectContext(X,y,context)
    assert(isequal(context.TrainIndices,context.SampleMetadata.OriginalRow));
    assert(isequal(context.SampleWeights,context.TrainIndices));
    assert(isequal(y,100+context.TrainIndices));
    assert(size(X,1)==numel(context.TrainIndices));
    selected=2;
end
function selected=largestVariance(X,~,~)
    [~,selected]=max(var(X,0,1));
end
function selected=tensorMetadata(~,~,context)
    assert(isequal(size(context.SampleMetadata.Tensor),[2 2 3]));
    full=reshape(1:36,6,2,3);
    assert(isequal(context.SampleMetadata.Tensor,full([2 4],:,:)));
    selected=1;
end
function selected=allFeatures(X,~,~)
    selected=true(1,size(X,2));
end
function selected=noFeatures(X,~,~)
    selected=false(1,size(X,2));
end
function selected=badSupport(~,~,~)
    selected=logical([1 0 1]);
end
function selected=sometimesFails(~,~,context)
    if any(context.TrainIndices==4)
        error('patworks:test:RejectedResample','Controlled resample failure.');
    end
    selected=1;
end
function selected=randomSelection(X,~,~)
    selected=randi(size(X,2));
end
function selected=randomError(~,~,~)
    rng(9); rand(1); %#ok<RAND>
    error('patworks:test:RandomError','Controlled random callback failure.');
    selected=[]; %#ok<UNRCH>
end
function result=wholeGroups(resamples,groups)
    result=true;
    for index=1:numel(resamples)
        rows=resamples{index}; selected=unique(groups(rows));
        result=result && numel(selected)==4 && ...
            isequal(sort(rows),find(ismember(groups,selected)));
    end
end
