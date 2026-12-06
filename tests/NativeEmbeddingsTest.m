classdef NativeEmbeddingsTest < matlab.unittest.TestCase
    %NativeEmbeddingsTest - Check native embedding mathematics and contracts
    methods (TestClassSetup)
        function addProject(testCase)
            testCase.applyFixture(matlab.unittest.fixtures.PathFixture(fileparts(fileparts(mfilename('fullpath')))));
        end
    end
    methods (Test)
        function tsneAffinitiesAreSymmetricAndMatchPerplexity(testCase)
            X=embeddingData();
            fitted=patworks.decomposition.TSNE(Perplexity=5,MaxIterations=300,NJobs=1).fit(X);
            testCase.verifyEqual(fitted.ProbabilityMatrix,fitted.ProbabilityMatrix.',AbsTol=1e-14);
            testCase.verifyEqual(sum(fitted.ProbabilityMatrix,'all'),1,AbsTol=1e-13);
            testCase.verifyEqual(diag(fitted.ProbabilityMatrix),zeros(size(X,1),1));
            testCase.verifyLessThan(max(abs(fitted.ConditionalEntropy-log(5))),2e-5);
            testCase.verifyTrue(all(fitted.EntropyConverged));
        end
        function tsneObjectiveGradientMatchesFiniteDifferences(testCase)
            fitted=patworks.decomposition.TSNE(Perplexity=3,MaxIterations=20,ExaggerationIterations=5,NJobs=1).fit(embeddingData(12));
            Y=reshape(sin(1:24),12,2);
            [cost,gradient]=fitted.objective(Y);
            approximation=finiteGradient(@(Z) fitted.objective(Z),Y);
            testCase.verifyTrue(isfinite(cost));
            testCase.verifyEqual(gradient,approximation,AbsTol=2e-6);
        end
        function tsnePreservesRngAndFitsAValue(testCase)
            state=rng;
            original=patworks.decomposition.TSNE(Perplexity=4,MaxIterations=50,ExaggerationIterations=10,NJobs=1);
            [Y,fitted]=original.fitTransform(embeddingData());
            testCase.verifyFalse(original.IsFitted);
            testCase.verifyTrue(fitted.IsFitted);
            testCase.verifyEqual(rng,state);
            testCase.verifyEqual(fitted.transform(embeddingData()),Y);
            testCase.verifyError(@() fitted.transform(embeddingData()+1e-3),'patworks:decomposition:TransductiveEmbedding');
        end
        function tsneImprovesLocalNeighborhoods(testCase)
            X=embeddingData();
            [Y,fitted]=patworks.decomposition.TSNE(Perplexity=5,MaxIterations=500,ExaggerationIterations=100,LearningRate=50,NJobs=1).fitTransform(X);
            testCase.verifyGreaterThan(neighborAgreement(X,Y,4),neighborAgreement(X,Y(mod((0:size(Y,1)-1)*7,size(Y,1))+1,:),4)+0.2);
            testCase.verifyLessThan(fitted.KLDivergence,fitted.InitialKLDivergence);
            testCase.verifyTrue(all(isfinite(Y),'all'));
        end
        function tsneRejectsUnboundedMemoryBeforeAllocation(testCase)
            model=patworks.decomposition.TSNE(Perplexity=3,MaxMemoryMB=.001,NJobs=1);
            testCase.verifyError(@() model.fit(embeddingData()),'patworks:decomposition:EmbeddingMemoryLimit');
        end
        function umapGraphHasFuzzyUnionWeightsAndNoSelfEdges(testCase)
            fitted=patworks.decomposition.UMAP(NumNeighbors=5,MaxIterations=50,NJobs=1).fit(embeddingData());
            graph=fitted.Graph;
            testCase.verifyTrue(issparse(graph));
            testCase.verifyEqual(graph,graph.',AbsTol=1e-14);
            testCase.verifyEqual(full(diag(graph)),zeros(size(graph,1),1));
            testCase.verifyGreaterThanOrEqual(min(nonzeros(graph)),0);
            testCase.verifyLessThanOrEqual(max(nonzeros(graph)),1+eps);
            testCase.verifyGreaterThan(min(fitted.Sigma),0);
        end
        function umapPreservesNeighborhoodsAndTransformsNewRows(testCase)
            X=embeddingData();
            [Y,fitted]=patworks.decomposition.UMAP(NumNeighbors=6,MaxIterations=250,TransformEpochs=60,NJobs=1).fitTransform(X);
            before=fitted.Embedding;
            newRows=X(2:4,:)+.002;
            actual=fitted.transform(newRows);
            testCase.verifyGreaterThan(neighborAgreement(X,Y,4),neighborAgreement(X,Y(mod((0:size(Y,1)-1)*7,size(Y,1))+1,:),4)+0.15);
            testCase.verifySize(actual,[3 2]);
            testCase.verifyTrue(all(isfinite(actual),'all'));
            testCase.verifyEqual(fitted.Embedding,before);
            testCase.verifyEqual(fitted.transform(X),Y);
            testCase.verifyEqual(fitted.transform(newRows),actual);
            testCase.verifyEqual(fitted.transform(newRows(2,:)),actual(2,:),AbsTol=1e-12);
        end
        function duplicateAndDisconnectedRowsRemainFinite(testCase)
            X=[zeros(6,3);10*ones(6,3);20*ones(6,3)];
            [first,~]=patworks.decomposition.UMAP(NumNeighbors=4,MaxIterations=30,NJobs=1).fitTransform(X);
            [second,fitted]=patworks.decomposition.TSNE(Perplexity=3,MaxIterations=40,ExaggerationIterations=10,NJobs=1).fitTransform(X);
            testCase.verifyTrue(all(isfinite(first),'all'));
            testCase.verifyTrue(all(isfinite(second),'all'));
            testCase.verifyFalse(all(fitted.EntropyConverged));
        end
        function embeddingMetadataNamesReplaceSpectralAxes(testCase)
            fitted=patworks.decomposition.UMAP(NumNeighbors=5,MaxIterations=20,NJobs=1).fit(embeddingData());
            metadata=fitted.transformMetadata(struct('XAxis',1:4,'SampleID',(1:36).'));
            testCase.verifyFalse(isfield(metadata,'XAxis'));
            testCase.verifyEqual(metadata.FeatureNames,["umap0","umap1"]);
            testCase.verifyEqual(metadata.SampleID,(1:36).');
        end
        function umapFitsLocallyWithoutMutatingGlobalRandomStream(testCase)
            state=rng;
            original=patworks.decomposition.UMAP(NumNeighbors=5,MaxIterations=30,NJobs=1);
            fitted=original.fit(embeddingData());
            repeated=original.fit(embeddingData());
            testCase.verifyFalse(original.IsFitted);
            testCase.verifyEqual(fitted.Embedding,repeated.Embedding);
            testCase.verifyEqual(rng,state);
            testCase.verifyEqual(fitted.Execution.Backend,"for");
        end
        function unfittedAndWrongWidthReject(testCase)
            original=patworks.decomposition.UMAP(NumNeighbors=5,MaxIterations=10,NJobs=1);
            testCase.verifyError(@() original.transform(ones(2,4)),'patworks:estimator:NotFitted');
            fitted=original.fit(embeddingData());
            testCase.verifyError(@() fitted.transform(ones(2,3)),'patworks:estimator:FeatureMismatch');
        end
        function umapRetainsSmallDistancesAcrossWidelySeparatedClusters(testCase)
            X=[0;1;2;1e9;1e9+1;1e9+2];
            fitted=patworks.decomposition.UMAP(NumNeighbors=2,MaxIterations=5,NJobs=1).fit(X);
            expected=[1 2;1 1;1 2;1 2;1 1;1 2];
            testCase.verifyEqual(fitted.NeighborDistances,expected,AbsTol=1e-12);
        end
        function tsneObjectivePreservesWideClusterGeometryAndTranslation(testCase)
            X=[0;1;2;1e9;1e9+1;1e9+2];
            fitted=patworks.decomposition.TSNE(Perplexity=1.5,MaxIterations=15, ...
                ExaggerationIterations=5,NJobs=1).fit(X);
            Y=[0 2;1 0;2 1;1e9 1e9+2;1e9+1 1e9;1e9+2 1e9+1];
            [expected,expectedGradient]=independentObjective(fitted.ProbabilityMatrix,Y);
            [actual,gradient]=fitted.objective(Y);
            [shifted,shiftedGradient]=fitted.objective(Y+[1e9 -1e9]);
            testCase.verifyEqual(actual,expected,AbsTol=1e-13);
            testCase.verifyEqual(gradient,expectedGradient,AbsTol=1e-13);
            testCase.verifyEqual(shifted,actual,AbsTol=1e-13);
            testCase.verifyEqual(shiftedGradient,gradient,AbsTol=1e-13);
        end
        function tsneWideClustersDoNotCreateFalseDuplicateEntropyFloors(testCase)
            X=[0;1;2;1e9;1e9+1;1e9+2];
            fitted=patworks.decomposition.TSNE(Perplexity=1.5,MaxIterations=15, ...
                ExaggerationIterations=5,NJobs=1).fit(X);
            testCase.verifyEqual(fitted.ConditionalEntropy([1 3 4 6]),repmat(log(1.5),4,1),AbsTol=2e-5);
            testCase.verifyTrue(all(fitted.EntropyConverged([1 3 4 6])));
            testCase.verifyFalse(any(fitted.EntropyConverged([2 5])));
            testCase.verifyEqual(fitted.ConditionalEntropy([2 5]),repmat(log(2),2,1),AbsTol=2e-5);
        end
        function umapRejectsGraphMemoryBeforeAllocation(testCase)
            model=patworks.decomposition.UMAP(NumNeighbors=5,MaxMemoryMB=.001,NJobs=1);
            testCase.verifyError(@() model.fit(embeddingData()),'patworks:decomposition:EmbeddingMemoryLimit');
        end
        function tsneOneDimensionalInputDoesNotBecomeOneSample(testCase)
            fitted=patworks.decomposition.TSNE(NumComponents=1,Perplexity=3,MaxIterations=30,ExaggerationIterations=5,NJobs=1).fit((1:12).');
            testCase.verifySize(fitted.Embedding,[12 1]);
        end
    end
    methods (Test,TestTags={'Parallel'})
        function parallelUmapMatchesSerialFitAndPrediction(testCase)
            testCase.assumeTrue(exist('gcp','file')==2 && license('test','Distrib_Computing_Toolbox'));
            X=embeddingData();
            serial=patworks.decomposition.UMAP(NumNeighbors=5,MaxIterations=30,TransformEpochs=10,NJobs=1,BlockSize=12).fit(X);
            parallel=patworks.decomposition.UMAP(NumNeighbors=5,MaxIterations=30,TransformEpochs=10,NJobs=6,BlockSize=12).fit(X);
            query=X([3 15 30],:)+.001;
            testCase.verifyEqual(parallel.Graph,serial.Graph,AbsTol=1e-14);
            testCase.verifyEqual(parallel.Embedding,serial.Embedding,AbsTol=1e-12);
            testCase.verifyEqual(parallel.transform(query),serial.transform(query),AbsTol=1e-12);
            testCase.verifyEqual(parallel.Execution.Backend,"parfor");
        end
        function parallelNeighborAndProbabilityWorkMatchesSerial(testCase)
            testCase.assumeTrue(exist('gcp','file')==2 && license('test','Distrib_Computing_Toolbox'));
            X=embeddingData();
            serial=patworks.decomposition.TSNE(Perplexity=5,MaxIterations=30,ExaggerationIterations=5,NJobs=1,BlockSize=12).fit(X);
            parallel=patworks.decomposition.TSNE(Perplexity=5,MaxIterations=30,ExaggerationIterations=5,NJobs=6,BlockSize=12).fit(X);
            testCase.verifyEqual(parallel.ProbabilityMatrix,serial.ProbabilityMatrix,AbsTol=1e-14);
            testCase.verifyEqual(parallel.Embedding,serial.Embedding,AbsTol=1e-12);
            testCase.verifyEqual(parallel.Execution.Backend,"parfor");
        end
    end
end
function X=embeddingData(n)
    if nargin<1,n=36;end
    t=linspace(-2.8,2.8,n).';
    X=[sin(t) cos(t) .12*t .1*sin(3*t)];
end
function value=neighborAgreement(X,Y,k)
    a=neighborRows(X,k);b=neighborRows(Y,k);
    value=sum(any(a==reshape(b,size(b,1),1,k),3),'all')/numel(a);
end
function indices=neighborRows(X,k)
    distances=max(sum(X.^2,2)+sum(X.^2,2).'-2*(X*X.'),0);
    distances(1:size(X,1)+1:end)=Inf;
    [~,indices]=sort(distances,2,'ascend');indices=indices(:,1:k);
end
function gradient=finiteGradient(fun,Y)
    gradient=zeros(size(Y));h=1e-6;
    for index=1:numel(Y)
        left=Y;right=Y;left(index)=left(index)-h;right(index)=right(index)+h;
        gradient(index)=(fun(right)-fun(left))/(2*h);
    end
end

function [cost,gradient]=independentObjective(P,Y)
    n=size(Y,1);student=zeros(n,n);
    for row=1:n
        for column=1:n
            if row~=column
                difference=Y(row,:)-Y(column,:);
                student(row,column)=1/(1+sum(difference.^2));
            end
        end
    end
    Q=student/sum(student,'all');positive=P>0;
    cost=sum(P(positive).*log(P(positive)./Q(positive)));
    gradient=zeros(size(Y));
    for row=1:n
        for column=1:n
            gradient(row,:)=gradient(row,:)+4*(P(row,column)-Q(row,column))*student(row,column)*(Y(row,:)-Y(column,:));
        end
    end
end
