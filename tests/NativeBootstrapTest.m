classdef NativeBootstrapTest < matlab.unittest.TestCase
    %NativeBootstrapTest - Verify native latent bootstrap mathematics and state
    methods (TestClassSetup)
        function source(testCase)
            root=fileparts(fileparts(mfilename('fullpath')));
            testCase.applyFixture(matlab.unittest.fixtures.PathFixture(root));
        end
    end
    methods (Test)
        function pcaReferenceMatchesFreshNativeFit(testCase)
            [X,~]=data();template=patworks.decomposition.PCA(NumComponents=2);
            [result,model]=patworks.modelSelection.bootstrapPCA(template,X, ...
                NumBootstraps=50,Method="percentile",Seed=19,NJobs=1);
            reference=fit(template,X);
            testCase.verifyEqual(result.Loadings.Original,reference.XLoadings,AbsTol=1e-13);
            testCase.verifyEqual(result.Scores.Original,reference.XScores,AbsTol=1e-13);
            testCase.verifyEqual(model.XLoadings,reference.XLoadings,AbsTol=1e-13);
            testCase.verifyFalse(template.IsFitted);
            testCase.verifyEqual(result.NumValid+result.NumFailed,50);
        end
        function caseDrawsUseIndependentMrgSubstreamsWithoutChangingRng(testCase)
            [X,~]=data();before=rng;
            result=patworks.modelSelection.bootstrapPCA(2,X,NumBootstraps=50, ...
                Method="percentile",Seed=31,NJobs=1);
            stream=RandStream('mrg32k3a','Seed',31);stream.Substream=7;
            expected=randi(stream,size(X,1),size(X,1),1);
            testCase.verifyEqual(result.ResampleIndices{7},expected);
            testCase.verifyEqual(rng,before);
        end
        function pcaPercentilesMatchIndependentInterpolation(testCase)
            [X,~]=data();
            result=patworks.modelSelection.bootstrapPCA(2,X,NumBootstraps=60, ...
                Method="percentile",Confidence=.9,KeepBootstraps=true,Seed=19,NJobs=1);
            values=reshape(result.Loadings.Bootstraps(2,1,:),[],1);
            testCase.verifyEqual(result.Loadings.Lower(2,1),independentQuantile(values,.05),AbsTol=1e-12);
            testCase.verifyEqual(result.Loadings.Upper(2,1),independentQuantile(values,.95),AbsTol=1e-12);
            testCase.verifyEqual(result.Loadings.ValidCounts(2,1),nnz(isfinite(values)));
        end
        function basicIntervalsReflectEmpiricalQuantiles(testCase)
            [X,~]=data();
            result=patworks.modelSelection.bootstrapPCA(2,X,NumBootstraps=60, ...
                Method="basic",Confidence=.9,KeepBootstraps=true,Seed=19,NJobs=1);
            values=reshape(result.Loadings.Bootstraps(2,1,:),[],1);theta=result.Loadings.Original(2,1);
            testCase.verifyEqual(result.Loadings.Lower(2,1),2*theta-independentQuantile(values,.95),AbsTol=1e-12);
            testCase.verifyEqual(result.Loadings.Upper(2,1),2*theta-independentQuantile(values,.05),AbsTol=1e-12);
        end
        function bcaMatchesIndependentTextbookFormula(testCase)
            [X,~]=data();
            result=patworks.modelSelection.bootstrapPCA(2,X,NumBootstraps=60, ...
                Method="bca",Confidence=.9,KeepBootstraps=true,Seed=19,NJobs=1);
            block=result.Loadings;values=reshape(block.Bootstraps(2,1,:),[],1);
            jack=reshape(block.JackknifeEstimates(2,1,:),[],1);
            expected=independentBca(block.Original(2,1),values,jack,.1);
            testCase.verifyEqual(block.Lower(2,1),expected(1),AbsTol=1e-11);
            testCase.verifyEqual(block.Upper(2,1),expected(2),AbsTol=1e-11);
            testCase.verifyEqual(result.Jackknife.NumFits,size(X,1));
            testCase.verifyEqual(result.Method,"bca");
        end
        function disabledJackknifeReportsBcFallback(testCase)
            [X,~]=data();
            result=patworks.modelSelection.bootstrapPCA(2,X,NumBootstraps=50, ...
                Method="bca",Jackknife="off",Seed=19,NJobs=1);
            testCase.verifyEqual(result.RequestedMethod,"bca");
            testCase.verifyEqual(result.Method,"bc");
            testCase.verifyFalse(result.Jackknife.Used);
            testCase.verifyEqual(result.Loadings.Acceleration,zeros(size(result.Loadings.Original)));
        end
        function degenerateJackknifeAndGlobalScoresAreLabelledHonestly(testCase)
            t=(-8:9).';X=[t zeros(size(t)) zeros(size(t))];
            result=patworks.modelSelection.bootstrapPCA(1,X,NumBootstraps=50, ...
                Method="bca",KeepBootstraps=true,Seed=3,NJobs=1);
            testCase.verifyTrue(all(result.Loadings.DegenerateJackknife,'all'));
            testCase.verifyEqual(result.Loadings.Acceleration,zeros(3,1));
            testCase.verifyEqual(result.Loadings.Lower,result.Loadings.Original,AbsTol=1e-12);
            testCase.verifyEqual(result.ScoreGlobalLimits.Method,"pooled-percentile");
            testCase.verifyFalse(isfield(result.ScoreGlobalLimits,'Acceleration'));
        end
        function groupsRemainWholeAndJackknifeDeletesGroups(testCase)
            [X,~]=data();groups=repelem(["A";"B";"C";"D";"E";"F"],3);
            result=patworks.modelSelection.bootstrapPCA(2,X,NumBootstraps=50, ...
                Resample="groups",Groups=groups,Method="bca",Seed=7,NJobs=1);
            testCase.verifyTrue(all(cellfun(@(i)wholeGroups(i,groups),result.ResampleIndices)));
            testCase.verifyEqual(result.Jackknife.NumFits,6);
            testCase.verifyEqual(result.NumGroups,6);
        end
        function inBagScoreCountsRetainOriginalRowsAndMultiplicity(testCase)
            [X,~]=data();
            result=patworks.modelSelection.bootstrapPCA(2,X,NumBootstraps=50, ...
                Method="percentile",KeepBootstraps=true,Seed=8,NJobs=1);
            expected=accumarray(vertcat(result.ResampleIndices{result.Diagnostics.Success}),1,[size(X,1) 1]);
            testCase.verifyEqual(result.Scores.ValidCounts(:,1),expected);
            testCase.verifyEqual(result.Scores.SampleIndices,(1:size(X,1)).');
            testCase.verifyEqual(size(result.Scores.Lower),[size(X,1) 2]);
        end
        function nativePreprocessingIsRefittedForEveryBootstrapDraw(testCase)
            [X,Y]=data();template=patworks.Pipeline({patworks.preprocessing.StandardScaler(), ...
                patworks.regression.PLS(NumComponents=2,Scale=false)});
            [result,reference]=patworks.modelSelection.bootstrapPLS(template,X,Y, ...
                NumBootstraps=50,Method="percentile",KeepBootstraps=true,Seed=12,NJobs=1);
            rows=result.ResampleIndices{1};independent=fit(template,X(rows,:),Y(rows,:));
            testCase.verifyEqual(result.RegressionCoefficients.Bootstraps(:,:,1), ...
                independent.Steps{end}.Coef.',AbsTol=1e-12);
            testCase.verifyEqual(reference.Steps{1}.Mean,mean(X,1),AbsTol=1e-13);
        end
        function learnedVariableSelectionFailsWithAClearError(testCase)
            % A selector refitted per replicate keeps other variables than the
            % full fit: every replicate fails, and the bootstrap says so. On 200
            % noise variables, VIP > 1 keeps dozens of them, and a replicate
            % that repeats the full fit's exact set does not occur.
            stream=RandStream('mt19937ar','Seed',41);
            X=randn(stream,30,200);Y=randn(stream,30,1);
            template=patworks.Pipeline({patworks.featureSelection.FoldPLSSelector(), ...
                patworks.regression.PLS(NumComponents=2,Scale=false)});
            testCase.verifyError(@() patworks.modelSelection.bootstrapPLS(template,X,Y, ...
                NumBootstraps=50,Method="percentile",Seed=5,NJobs=1), ...
                'patworks:modelSelection:AllReplicatesFailed');
            try
                patworks.modelSelection.bootstrapPLS(template,X,Y,NumBootstraps=50, ...
                    Method="percentile",Seed=5,NJobs=1);
            catch problem
                testCase.verifySubstring(problem.message,'patworks:modelSelection:FeatureIdentity');
                testCase.verifySubstring(problem.message,'FoldPLSSelector');
            end
        end
        function tensorSampleMetadataPreservesDimensionsAndDrawOrder(testCase)
            [X,Y]=data();n=size(X,1);tensor=reshape(1:n*6,n,2,3)/1000;
            prefix=patworks.adaptation.MetadataFunctionTransformer( ...
                Func=@tensorAdjusted,MetadataFields="Tensor");
            template=patworks.Pipeline({prefix, ...
                patworks.regression.PLS(NumComponents=2,Scale=false)});
            [result,reference]=patworks.modelSelection.bootstrapPLS(template,X,Y, ...
                NumBootstraps=50,Method="bca",Quantities="reg",KeepBootstraps=true, ...
                SampleMetadata=struct('Tensor',tensor),Seed=12,NJobs=1);
            full=fit(template,X,Y,Metadata=struct('Tensor',tensor));
            rows=result.ResampleIndices{7};
            draw=fit(template,X(rows,:),Y(rows,:),Metadata=struct('Tensor',tensor(rows,:,:)));
            testCase.verifyEqual(reference.Steps{1}.transform(X,Metadata=struct('Tensor',tensor)), ...
                X+tensor(:,2,3),AbsTol=1e-14);
            testCase.verifyEqual(result.RegressionCoefficients.Original,full.Steps{end}.Coef.',AbsTol=1e-12);
            testCase.verifyEqual(result.RegressionCoefficients.Bootstraps(:,:,7),draw.Steps{end}.Coef.',AbsTol=1e-12);
            testCase.verifyEqual(result.NumValid,50);
            testCase.verifyEqual(result.Jackknife.NumFailed,0);
        end
        function plsRegressionAndVipAreInvariantToComponentAlignment(testCase)
            [X,Y]=data();template=patworks.regression.PLS(NumComponents=2,Scale=false);
            plain=patworks.modelSelection.bootstrapPLS(template,X,Y,NumBootstraps=50, ...
                Method="percentile",Alignment="none",KeepBootstraps=true,Seed=9,NJobs=1);
            aligned=patworks.modelSelection.bootstrapPLS(template,X,Y,NumBootstraps=50, ...
                Method="percentile",Alignment="procrustes",KeepBootstraps=true,Seed=9,NJobs=1);
            testCase.verifyEqual(aligned.RegressionCoefficients.Bootstraps,plain.RegressionCoefficients.Bootstraps);
            testCase.verifyEqual(aligned.VIP.Bootstraps,plain.VIP.Bootstraps);
            reference=template.fit(X,Y);
            testCase.verifyEqual(aligned.RegressionCoefficients.Original,reference.Coef.');
        end
        function correlationAlignmentHasNonnegativeMatchedCorrelations(testCase)
            [X,~]=data();
            result=patworks.modelSelection.bootstrapPCA(2,X,NumBootstraps=50, ...
                Method="percentile",ExtraComponents=1,Alignment="correlation",Seed=13,NJobs=1);
            correlations=result.Diagnostics.CorrelationsAfter(result.Diagnostics.Success,:);
            testCase.verifyGreaterThanOrEqual(min(correlations,[],'all'),-1e-12);
            testCase.verifyEqual(size(result.Loadings.Original),[size(X,2) 2]);
        end
        function procrustesDoesNotIncreaseItsAlignmentObjective(testCase)
            [X,~]=data();
            result=patworks.modelSelection.bootstrapPCA(2,X,NumBootstraps=50, ...
                Method="percentile",Alignment="procrustes",ProcrustesMode="both", ...
                AllowReflection=false,Seed=13,NJobs=1);
            ok=result.Diagnostics.Success;
            testCase.verifyLessThanOrEqual(result.Diagnostics.AlignmentObjectiveAfter(ok), ...
                result.Diagnostics.AlignmentObjectiveBefore(ok)+1e-12);
            testCase.verifyGreaterThan(result.Diagnostics.RotationDeterminant(ok),0);
        end
        function properProcrustesUndoesASingleSignFlip(testCase)
            % Orthogonal loadings with distinct norms 3, 2, 1; the replicate
            % is the reference with component 2 negated (m = k, no extra
            % components). A flip is a reflection: up to 1.0 a proper
            % rotation (AllowReflection=false) could not undo it and
            % flipped the weakest direction instead, leaving component 3
            % reversed (correlations after alignment [1 1 -1]). Signed
            % matching now resolves the flip before the rotation.
            stream=RandStream('mt19937ar','Seed',5);
            [basis,~]=qr(randn(stream,10,3),0);
            reference=basis*diag([3 2 1]);
            replicate=reference*diag([1 -1 1]);
            for mode=["loadings","scores","both"]
                [Q,info]=patworks.modelSelection.internal.alignLatentFactors( ...
                    reference,replicate,"procrustes",reference,replicate,mode,false);
                testCase.verifyEqual(replicate*Q,reference,'AbsTol',1e-12,mode);
                testCase.verifyEqual(Q,diag([1 -1 1]),'AbsTol',1e-12,mode);
                testCase.verifyEqual(info.CorrelationsAfter,[1 1 1],'AbsTol',1e-12,mode);
                testCase.verifyEqual(info.RotationDeterminant,1,'AbsTol',1e-12,mode);
                testCase.verifyEqual(info.AlignmentObjectiveAfter,0,'AbsTol',1e-20,mode);
            end
            % A genuine rotation of the subspace is still taken up by the
            % proper rotation after the signs are resolved.
            angle=0.3;
            G=[cos(angle) -sin(angle) 0;sin(angle) cos(angle) 0;0 0 1];
            rotated=reference*G*diag([1 1 -1]);
            [Q,info]=patworks.modelSelection.internal.alignLatentFactors( ...
                reference,rotated,"procrustes",[],[],"loadings",false);
            testCase.verifyGreaterThan(info.RotationDeterminant,0);
            testCase.verifyGreaterThan(info.CorrelationsAfter,0.9);
            testCase.verifyLessThan(norm(rotated*Q-reference,'fro'), ...
                norm(rotated*diag([1 1 -1])-reference,'fro'));
            % Reflections allowed: unchanged, Q is the reflection itself.
            [Q,~]=patworks.modelSelection.internal.alignLatentFactors( ...
                reference,replicate,"procrustes",[],[],"loadings",true);
            testCase.verifyEqual(Q,diag([1 -1 1]),AbsTol=1e-12);
        end
        function jackknifePlusLimitsAreInfiniteWhenTheRankDoesNotExist(testCase)
            % Kim, Xu & Barber (2020): the lower limit is the
            % floor(alpha*(n+1))-th smallest candidate, which does not exist
            % when alpha*(n+1) < 1; the limits are then -Inf and +Inf (up to
            % 1.0 the rank was clamped to 1, giving finite limits). With the
            % 18 rows of data() at Confidence 0.95, alpha*(n+1) = 0.95; at
            % 0.9 it is 1.9 and the limits are finite.
            [X,Y]=data();query=X(1:3,:)+0.01;
            wide=patworks.modelSelection.bootstrapPLS(2,X,Y,NumBootstraps=50, ...
                Method="percentile",Confidence=0.95,QueryX=query,Seed=21,NJobs=1);
            testCase.assertEqual(size(X,1),18);
            testCase.verifyEqual(wide.QueryPrediction.Lower,-inf(3,2));
            testCase.verifyEqual(wide.QueryPrediction.Upper,inf(3,2));
            narrow=patworks.modelSelection.bootstrapPLS(2,X,Y,NumBootstraps=50, ...
                Method="percentile",Confidence=0.9,QueryX=query,Seed=21,NJobs=1);
            testCase.verifyTrue(all(isfinite(narrow.QueryPrediction.Lower),'all'));
            testCase.verifyTrue(all(isfinite(narrow.QueryPrediction.Upper),'all'));
            testCase.verifyTrue(all(narrow.QueryPrediction.Lower<narrow.QueryPrediction.Upper,'all'));
            % 19 rows at 0.95: alpha*(n+1) = 1 (1.0000000000000009 in
            % floating point, as 1 - 0.95 rounds up), the smallest
            % candidate, finite.
            stream=RandStream('mt19937ar','Seed',318);
            X19=[X;X(1,:)+0.01*randn(stream,1,size(X,2))];
            Y19=[Y;Y(1,:)];
            edge=patworks.modelSelection.bootstrapPLS(2,X19,Y19,NumBootstraps=50, ...
                Method="percentile",Confidence=0.95,QueryX=query,Seed=21,NJobs=1);
            testCase.verifyTrue(all(isfinite(edge.QueryPrediction.Lower),'all'));
            testCase.verifyTrue(all(isfinite(edge.QueryPrediction.Upper),'all'));
        end
        function jackknifePlusRanksAreTheExactOrderStatistics(testCase)
            % Ranks floor(alpha*(n+1)) and ceil((1-alpha)*(n+1)) computed in
            % exact decimal arithmetic (independent of 1 - C in binary).
            % Up to 1.0 the lower rank was one too small where alpha*(n+1)
            % is an integer that 1 - C rounds below: C = 0.9, n = 19 gave
            % (1, 18), C = 0.8, n = 9 gave (1, 8).
            cases=[ ...  % n, C*100, lower, upper (0 0: limits are -Inf, +Inf)
                18 95 0 0; 19 95 1 19; 39 95 2 38; ...
                8 90 0 0; 9 90 1 9; 18 90 1 18; 19 90 2 18; 29 90 3 27; 39 90 4 36; ...
                4 80 1 4; 9 80 2 8; 14 80 3 12; 19 80 4 16; ...
                98 99 0 0; 99 99 1 99; 199 99 2 198; ...
                399 99.75 1 399; 398 99.75 0 0];   % 0.0025*400 = 1: once (0, 0)
            for k=1:size(cases,1)
                [lo,hi]=patworks.modelSelection.internal.jackknifePlusRanks(cases(k,1),cases(k,2)/100);
                testCase.verifyEqual([lo hi],cases(k,3:4),sprintf('n = %d, C = %g',cases(k,1),cases(k,2)/100));
            end
        end
        function rankDeficientReplicatesAreRecordedAndNotRethrown(testCase)
            X=[zeros(4,3);ones(4,3)];groups=repelem(["a";"b"],4);
            result=patworks.modelSelection.bootstrapPCA(1,X,NumBootstraps=50, ...
                Method="percentile",Resample="groups",Groups=groups,Seed=3,NJobs=1);
            testCase.verifyGreaterThan(result.NumFailed,0);
            testCase.verifyGreaterThan(result.NumValid,0);
            testCase.verifyEqual(result.NumValid+result.NumFailed,50);
            testCase.verifyEqual(nnz(result.Diagnostics.Success),result.NumValid);
            testCase.verifyTrue(any(strlength(result.Diagnostics.ErrorIdentifiers)>0));
        end
        function fittedTemplatesAreRejected(testCase)
            [X,Y]=data();pca=fit(patworks.decomposition.PCA(NumComponents=2),X);
            pls=fit(patworks.regression.PLS(NumComponents=2),X,Y);
            testCase.verifyError(@()patworks.modelSelection.bootstrapPCA(pca,X), 'patworks:modelSelection:FittedTemplate');
            testCase.verifyError(@()patworks.modelSelection.bootstrapPLS(pls,X,Y), 'patworks:modelSelection:FittedTemplate');
        end
        function passthroughAndDropBranchesRemainValidNativePreprocessing(testCase)
            [X,~]=data();
            prefix=patworks.compose.ColumnTransformer({'retained',"passthrough",1:5; ...
                'discarded',"drop",6},PrefixFeatureNames=false);
            template=patworks.Pipeline({prefix,patworks.decomposition.PCA(NumComponents=2)});
            result=patworks.modelSelection.bootstrapPCA(template,X,NumBootstraps=50, ...
                Method="percentile",Seed=19,NJobs=1);
            reference=fit(patworks.decomposition.PCA(NumComponents=2),X(:,1:5));
            testCase.verifyEqual(result.Loadings.Original,reference.XLoadings,AbsTol=1e-12);
            testCase.verifyEqual(result.NumValid,50);
            testCase.verifyEqual(numel(result.FeatureNames),5);
        end
        function hiddenLatentAndNonlinearBranchesRejectBeforeFitting(testCase)
            [X,~]=data();
            latent=patworks.compose.ColumnTransformer({'latent', ...
                patworks.decomposition.PCA(NumComponents=2),1:size(X,2)});
            pipeline=patworks.Pipeline({latent,patworks.decomposition.PCA(NumComponents=1)});
            nonlinear=patworks.compose.FeatureUnion({'embedding', ...
                patworks.decomposition.UMAP(NumComponents=2,NJobs=1)});
            other=patworks.Pipeline({nonlinear,patworks.decomposition.PCA(NumComponents=1)});
            testCase.verifyError(@()patworks.modelSelection.bootstrapPCA(pipeline,X), ...
                'patworks:modelSelection:Preprocessing');
            testCase.verifyError(@()patworks.modelSelection.bootstrapPCA(other,X), ...
                'patworks:modelSelection:Preprocessing');
        end
        function nestedBranchPipelinesCannotHideLatentPreprocessing(testCase)
            [X,Y]=data();
            pcaBranch=patworks.Pipeline({patworks.preprocessing.StandardScaler(), ...
                patworks.decomposition.PCA(NumComponents=2)});
            plsBranch=patworks.Pipeline({patworks.preprocessing.StandardScaler(), ...
                patworks.regression.PLS(NumComponents=2)});
            pcaPrefix=patworks.compose.FeatureUnion({'nested',pcaBranch});
            plsPrefix=patworks.compose.FeatureUnion({'nested',plsBranch});
            pcaTemplate=patworks.Pipeline({pcaPrefix,patworks.decomposition.PCA(NumComponents=2)});
            plsTemplate=patworks.Pipeline({plsPrefix,patworks.regression.PLS(NumComponents=2)});
            testCase.verifyError(@()patworks.modelSelection.bootstrapPCA(pcaTemplate,X, ...
                NumBootstraps=50,NJobs=1),'patworks:modelSelection:Preprocessing');
            testCase.verifyError(@()patworks.modelSelection.bootstrapPLS(plsTemplate,X,Y, ...
                NumBootstraps=50,NJobs=1),'patworks:modelSelection:Preprocessing');
        end
        function classificationSubclassIsNotAContinuousPLSBootstrap(testCase)
            [X,Y]=data();template=patworks.classification.PLSDA(NumComponents=2);
            testCase.verifyError(@()patworks.modelSelection.bootstrapPLS(template,X,Y, ...
                NumBootstraps=50,NJobs=1),'patworks:modelSelection:Template');
        end
        function hiddenFittedBranchesRejectAndDirectLatentPrefixRejects(testCase)
            [X,~]=data();fitted=fit(patworks.preprocessing.StandardScaler(),X);
            union=patworks.compose.FeatureUnion({'scaled',fitted});
            pipeline=patworks.Pipeline({union,patworks.decomposition.PCA(NumComponents=1)});
            latent=patworks.Pipeline({patworks.regression.PLS(NumComponents=2), ...
                patworks.decomposition.PCA(NumComponents=1)});
            testCase.verifyError(@()patworks.modelSelection.bootstrapPCA(pipeline,X), ...
                'patworks:modelSelection:FittedTemplate');
            testCase.verifyError(@()patworks.modelSelection.bootstrapPCA(latent,X), ...
                'patworks:modelSelection:Preprocessing');
        end
        function plotsUseTab10AndReturnNativeHandles(testCase)
            [X,Y]=data();
            result=patworks.modelSelection.bootstrapPLS(2,X,Y,NumBootstraps=50, ...
                Method="percentile",Seed=3,NJobs=1);
            h=patworks.plotting.plotBootstrapCI(result,"vip",Visible="off");
            testCase.addTeardown(@()close(h.Figure));
            map=patworks.plotting.internal.colorMap('tab10');
            testCase.verifyTrue(isgraphics(h.Figure));
            testCase.verifyEqual(numel(h.Axes),size(Y,2));
            testCase.verifyEqual(h.Lines{1}.Color,map(1,:));
            testCase.verifyEqual(h.Axes(1).ColorOrder,map);
        end
        function invalidResamplingAndQuantitiesReject(testCase)
            [X,Y]=data();
            testCase.verifyError(@()patworks.modelSelection.bootstrapPLS(2,X,Y,Resample="wild"), ...
                'MATLAB:validators:mustBeMember');
            testCase.verifyError(@()patworks.modelSelection.bootstrapPCA(2,X,Quantities="vip"), ...
                'patworks:modelSelection:Quantities');
            testCase.verifyError(@()patworks.modelSelection.bootstrapPCA(2,X,Resample="groups"), ...
                'patworks:modelSelection:Groups');
        end
    end
    methods (Test,TestTags={'Parallel','PCT'})
        function parforReplicatesAndIntervalsMatchSerial(testCase)
            requirePool(testCase);[X,Y]=data();
            serial=patworks.modelSelection.bootstrapPLS(2,X,Y,NumBootstraps=50, ...
                Method="bca",KeepBootstraps=true,Seed=17,NJobs=1);
            before=rng;
            parallel=testCase.verifyWarningFree(@()patworks.modelSelection.bootstrapPLS(2,X,Y, ...
                NumBootstraps=50,Method="bca",KeepBootstraps=true,Seed=17,NJobs=6));
            testCase.verifyEqual(rng,before);
            testCase.verifyEqual(parallel.ResampleIndices,serial.ResampleIndices);
            testCase.verifyEqual(parallel.RegressionCoefficients.Bootstraps,serial.RegressionCoefficients.Bootstraps,AbsTol=1e-12);
            testCase.verifyEqual(parallel.Loadings.Lower,serial.Loadings.Lower,AbsTol=1e-12);
            testCase.verifyEqual(parallel.Execution.Bootstrap.Backend,"parfor");
            testCase.verifyEqual(parallel.Execution.Jackknife.Backend,"parfor");
        end
    end
end
function [X,Y]=data()
    stream=RandStream('mt19937ar','Seed',317);t=randn(stream,18,3);
    X=t*randn(stream,3,6)+.05*randn(stream,18,6);
    Y=t*[2 .5;-1 2;.4 -1]+.03*randn(stream,18,2);
end
function Y=tensorAdjusted(X,metadata)
    if ~isequal(size(metadata.Tensor),[size(X,1) 2 3])
        error('patworks:test:TensorMetadataShape','Sample metadata must retain its trailing tensor dimensions.');
    end
    Y=X+metadata.Tensor(:,2,3);
end
function q=independentQuantile(values,probability)
    values=sort(values(isfinite(values)));n=numel(values);
    q=interp1((0:n-1)/(n-1),values,probability,'linear');
end
function limits=independentBca(theta,values,jack,alpha)
    values=values(isfinite(values));jack=jack(isfinite(jack));n=numel(values);
    fraction=(nnz(values<theta)+.5*nnz(values==theta))/n;
    fraction=max(.5/n,min(1-.5/n,fraction));z=-sqrt(2)*erfcinv(2*fraction);
    delta=mean(jack)-jack;acceleration=sum(delta.^3)/(6*sum(delta.^2)^1.5);
    normal=[-sqrt(2)*erfcinv(alpha),-sqrt(2)*erfcinv(2-alpha)];
    probability=.5*erfc(-(z+(z+normal)./(1-acceleration*(z+normal)))/sqrt(2));
    limits=[independentQuantile(values,probability(1)),independentQuantile(values,probability(2))];
end
function answer=wholeGroups(rows,groups)
    [~,~,codes]=unique(groups);sizes=accumarray(codes,1);counts=accumarray(codes(rows),1,[numel(sizes) 1]);
    answer=all(mod(counts,sizes)==0);
end
function pool=requirePool(testCase)
    testCase.assumeTrue(exist('gcp','file')==2 && license('test','Distrib_Computing_Toolbox'));
    pool=gcp('nocreate');
    if isempty(pool),pool=parpool('Threads',patworks.internal.parallelWorkerLimit());testCase.addTeardown(@()delete(pool));end
    testCase.assumeGreaterThanOrEqual(pool.NumWorkers,2);
end
