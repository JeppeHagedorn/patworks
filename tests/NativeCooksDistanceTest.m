classdef NativeCooksDistanceTest < matlab.unittest.TestCase
    methods (TestClassSetup)
        function project(testCase)
            root=fileparts(fileparts(mfilename('fullpath')));
            testCase.applyFixture(matlab.unittest.fixtures.PathFixture(root));
        end
    end
    methods (Test)
        function ordinaryLeastSquaresMatchesActualDeletedCaseRefits(testCase)
            [X,Y]=fixture();model=fit(patworks.regression.MLR(NJobs=1),X,Y);
            D=patworks.inspector.regressionInfluence(model,X,Y);
            [expected,h]=deletedCaseOracle([ones(size(X,1),1),X],Y);
            testCase.verifyEqual(D.CooksDistance,expected,AbsTol=1e-11);
            testCase.verifyEqual(D.Leverage,h,AbsTol=1e-12);
            testCase.verifyEqual(D.DesignRank,4);
            testCase.verifyEqual(D.ResidualDF,size(X,1)-4);
            testCase.verifyEqual(D.Definition,"ordinary-least-squares-fixed-design");
            testCase.verifyTrue(D.ExactEndToEndRefit);
        end
        function throughOriginScaledRegressionMatchesDeletionOracle(testCase)
            [X,Y]=fixture();model=fit(patworks.regression.MLR(FitIntercept=false,Scale=true,NJobs=1),X,Y);
            D=patworks.inspector.regressionInfluence(model,X,Y);
            expected=deletedCaseOracle(X,Y);
            testCase.verifyEqual(D.CooksDistance,expected,AbsTol=1e-11);
            testCase.verifyEqual(D.DesignRank,3);
            testCase.verifyFalse(D.FitIntercept);
        end
        function redundantColumnsAndDuplicateInterceptUseEffectiveRank(testCase)
            [X,Y]=fixture();X=[X(:,1:2),2*X(:,1),ones(size(X,1),1)];
            model=fit(patworks.regression.MLR(NJobs=1),X,Y);
            D=patworks.inspector.regressionInfluence(model,X,Y);
            expected=deletedCaseOracle([ones(size(X,1),1),X],Y);
            testCase.verifyEqual(D.CooksDistance,expected,AbsTol=1e-11);
            testCase.verifyEqual(D.DesignRank,3);
            testCase.verifyEqual(sum(D.Leverage),3,AbsTol=1e-12);
        end
        function pcrPathMatchesDeletedCalibrationScoreRegressions(testCase)
            [X,Y]=fixture();model=fit(patworks.regression.PCR(NumComponents=3,NJobs=1),X,Y);
            D=patworks.inspector.regressionInfluence(model,X,Y,Components=[3 1]);
            scores=transform(model,X);
            expectedFirst=deletedCaseOracle([ones(size(X,1),1),scores],Y);
            expectedSecond=deletedCaseOracle([ones(size(X,1),1),scores(:,1)],Y);
            testCase.verifyEqual(D.CooksDistance,cat(3,expectedFirst,expectedSecond),AbsTol=1e-10);
            testCase.verifyEqual(D.ComponentCounts,[3 1]);
            testCase.verifyEqual(D.Definition,"conditional-fixed-score-basis");
            testCase.verifyFalse(D.ExactEndToEndRefit);
            testCase.verifyFalse(D.RefitsLatentBasis);
        end
        function plsPathMatchesDeletedCalibrationScoreRegressions(testCase)
            [X,Y]=fixture();model=fit(patworks.regression.PLS(NumComponents=2,Scale=true),X,Y);
            D=patworks.inspector.regressionInfluence(model,X,Y);T=transform(model,X);
            first=deletedCaseOracle([ones(size(X,1),1),T(:,1)],Y);
            second=deletedCaseOracle([ones(size(X,1),1),T],Y);
            testCase.verifyEqual(D.CooksDistance,cat(3,first,second),AbsTol=1e-10);
            testCase.verifyEqual(D.ComponentCounts,[1 2]);
            testCase.verifyEqual(D.Predictions(:,:,2),predict(model,X),AbsTol=1e-10);
            testCase.verifyEqual(D.Threshold,4/size(X,1));
            testCase.verifyEqual(D.ThresholdMethod,"4/n screening heuristic");
        end
        function fittedPipelineUsesCalibrationPrefixAndPreservesRows(testCase)
            [X,Y]=fixture();metadata=struct('Offset',[2 -1 .5]);
            prefix=patworks.Pipeline({patworks.adaptation.MetadataFunctionTransformer(Func=@metadataShift,MetadataFields="Offset"), ...
                patworks.preprocessing.StandardScaler()});
            template=patworks.Pipeline({prefix,patworks.regression.MLR(NJobs=1)});
            model=fit(template,X,Y,Metadata=metadata);
            D=patworks.inspector.regressionInfluence(model,X,Y,Metadata=metadata);
            Z=transform(model.Steps{1},X,Metadata=metadata);
            expected=deletedCaseOracle([ones(size(X,1),1),Z],Y);
            testCase.verifyEqual(D.CooksDistance,expected,AbsTol=1e-10);
            testCase.verifyEqual(D.RowIndices,(1:size(X,1))');
            testCase.verifyFalse(D.ExactEndToEndRefit);
            testCase.verifyFalse(D.RefitsPreprocessing);
            testCase.verifyEqual(D.ModelMetadata.Offset,metadata.Offset);
        end
        function differentCohortOrResponseFitIsRejected(testCase)
            [X,Y]=fixture();model=fit(patworks.regression.PLS(NumComponents=2),X,Y);
            testCase.verifyError(@()patworks.inspector.regressionInfluence(model,X(1:end-1,:),Y(1:end-1,:)), ...
                'patworks:diagnostics:InfluenceCalibrationOnly');
            testCase.verifyError(@()patworks.inspector.regressionInfluence(model,X+1,Y), ...
                'patworks:diagnostics:InfluenceCalibrationOnly');
            testCase.verifyError(@()patworks.inspector.regressionInfluence(model,X,Y+3), ...
                'patworks:diagnostics:InfluenceCalibrationOnly');
        end
        function reorderedCalibrationRowsAreRejectedForLatentModels(testCase)
            [X,Y]=fixture();model=fit(patworks.regression.PCR(NumComponents=2,NJobs=1),X,Y);
            order=size(X,1):-1:1;
            testCase.verifyError(@()patworks.inspector.regressionInfluence(model,X(order,:),Y(order,:)), ...
                'patworks:diagnostics:InfluenceCalibrationOnly');
        end
        function ordinaryRegressionRequiresLeastSquaresConsistency(testCase)
            [X,Y]=fixture();model=fit(patworks.regression.MLR(NJobs=1),X,Y);
            changed=Y+X(:,1)*[2 3];
            testCase.verifyError(@()patworks.inspector.regressionInfluence(model,X,changed), ...
                'patworks:diagnostics:InfluenceCalibrationOnly');
        end
        function unsupportedAndUnfittedModelsRejectExplicitly(testCase)
            [X,Y]=fixture();pca=fit(patworks.decomposition.PCA(NumComponents=2),X);
            robust=fit(patworks.regression.RobustPLS(NumComponents=2,Alpha=1,NumTrials=20),X,Y);
            testCase.verifyError(@()patworks.inspector.regressionInfluence(pca,X,Y), ...
                'patworks:diagnostics:InfluenceUnsupported');
            testCase.verifyError(@()patworks.inspector.regressionInfluence(robust,X,Y), ...
                'patworks:diagnostics:InfluenceUnsupported');
            testCase.verifyError(@()patworks.inspector.regressionInfluence(patworks.regression.MLR(),X,Y), ...
                'patworks:estimator:NotFitted');
        end
        function perfectFitReportsUndefinedInsteadOfInventedZero(testCase)
            X=(-8:8)';Y=2+3*X;model=fit(patworks.regression.MLR(NJobs=1),X,Y);
            D=patworks.inspector.regressionInfluence(model,X,Y);
            testCase.verifyTrue(all(isnan(D.CooksDistance),'all'));
            testCase.verifyTrue(D.PerfectFit);
            testCase.verifyFalse(any(D.Defined,'all'));
        end
        function unitLeverageMakesDeletedFitUnidentifiable(testCase)
            X=[1;zeros(9,1)];Y=[7;sin((1:9)')];
            model=fit(patworks.regression.MLR(NJobs=1),X,Y);
            D=patworks.inspector.regressionInfluence(model,X,Y);
            testCase.verifyTrue(D.HighLeverage(1));
            testCase.verifyTrue(isnan(D.CooksDistance(1)));
            testCase.verifyTrue(all(D.Defined(2:end)));
        end
        function saturatedModelReportsInvalidResidualDegreesOfFreedom(testCase)
            X=eye(4);Y=[1;4;2;7];
            model=fit(patworks.regression.MLR(FitIntercept=false,NJobs=1),X,Y);
            D=patworks.inspector.regressionInfluence(model,X,Y);
            testCase.verifyEqual(D.ResidualDF,0);
            testCase.verifyFalse(D.ResidualDFValid);
            testCase.verifyTrue(all(isnan(D.CooksDistance),'all'));
        end
        function responseSpecificDegeneracyIsRetained(testCase)
            [X,Y]=fixture();Y(:,1)=2+X*[1;2;-1];
            model=fit(patworks.regression.MLR(NJobs=1),X,Y);
            D=patworks.inspector.regressionInfluence(model,X,Y);
            testCase.verifyTrue(D.PerfectFit(1));
            testCase.verifyFalse(D.PerfectFit(2));
            testCase.verifyTrue(all(isnan(D.CooksDistance(:,1))));
            testCase.verifyTrue(all(D.Defined(:,2)));
        end
        function responseUnitChangesPreservePerResponseInfluence(testCase)
            [X,Y]=fixture();first=fit(patworks.regression.MLR(NJobs=1),X,Y);
            second=fit(patworks.regression.MLR(NJobs=1),X,Y.*[1e-12 1e12]);
            D=patworks.inspector.regressionInfluence(first,X,Y);
            scaled=patworks.inspector.regressionInfluence(second,X,Y.*[1e-12 1e12]);
            testCase.verifyEqual(scaled.CooksDistance,D.CooksDistance,AbsTol=1e-11);
        end
        function interceptOnlyDesignUsesOneCoefficient(testCase)
            X=zeros(16,2);Y=sin((1:16)');model=fit(patworks.regression.MLR(NJobs=1),X,Y);
            D=patworks.inspector.regressionInfluence(model,X,Y);
            testCase.verifyEqual(D.DesignRank,1);
            testCase.verifyEqual(D.Leverage,ones(16,1)/16,AbsTol=1e-13);
            testCase.verifyEqual(D.CooksDistance,deletedCaseOracle(ones(16,1),Y),AbsTol=1e-12);
        end
        function analysisPreservesModelInputAndCallerRandomStream(testCase)
            [X,Y]=fixture();model=fit(patworks.regression.PLS(NumComponents=2),X,Y);
            saved=model;before=rng;
            patworks.inspector.regressionInfluence(model,X,Y);
            testCase.verifyEqual(model,saved);
            testCase.verifyEqual(rng,before);
        end
        function detectorDefaultSelectsFinalPathAndRequiresResponses(testCase)
            [X,Y]=fixture();model=fit(patworks.regression.PLS(NumComponents=2),X,Y);
            template=patworks.outliers.CooksDistance(model);detector=fit(template,X,Y);
            D=patworks.inspector.regressionInfluence(model,X,Y);
            testCase.verifyFalse(template.IsFitted);
            testCase.verifyEqual(predictResiduals(detector,X,Y),D.CooksDistance(:,:,end));
            testCase.verifyEqual(scoreSamples(detector,X,Y),D.CooksDistance(:,:,end));
            testCase.verifyEqual(detector.CriticalValue,4/size(X,1));
            testCase.verifyError(@()scoreSamples(detector,X),'patworks:outliers:MissingResponses');
        end
        function detectorRejectsOtherRowsAndLabelsUndefinedAsNan(testCase)
            X=(-8:8)';Y=2+3*X;model=fit(patworks.regression.MLR(NJobs=1),X,Y);
            detector=fit(patworks.outliers.CooksDistance(model),X,Y);
            testCase.verifyTrue(all(isnan(predict(detector,X,Y))));
            testCase.verifyError(@()predictResiduals(detector,X+1,Y), ...
                'patworks:outliers:InfluenceCalibrationOnly');
        end
        function detectorExplicitComponentsRetainResponseAndPathAxes(testCase)
            [X,Y]=fixture();model=fit(patworks.regression.PCR(NumComponents=3,NJobs=1),X,Y);
            detector=fit(patworks.outliers.CooksDistance(model,Components=[1 3],Threshold=.2),X,Y);
            D=patworks.inspector.regressionInfluence(model,X,Y,Components=[1 3]);
            testCase.verifyEqual(predictResiduals(detector,X,Y),D.CooksDistance);
            testCase.verifyEqual(detector.ComponentCounts,[1 3]);
            testCase.verifyEqual(detector.CriticalValue,.2);
            testCase.verifyEqual(detector.Statistics.Threshold,.2);
        end
        function explicitOlsRefitsMatchIndependentDeletionOracle(testCase)
            [X,Y]=fixture();model=fit(patworks.regression.MLR(NJobs=1),X,Y);
            D=patworks.inspector.regressionInfluence(model,X,Y,Method="refit",NJobs=1);
            testCase.verifyEqual(D.CooksDistance,deletedCaseOracle([ones(size(X,1),1),X],Y),AbsTol=1e-10);
            testCase.verifyTrue(all(D.RefitStatus=="ok",'all'));
            testCase.verifyTrue(D.ExactClassicalCook);
            testCase.verifyEqual(D.Method,"refit");
        end
        function plsPipelineRefitsMatchIndependentManualPredictions(testCase)
            [X,Y]=fixture();template=patworks.Pipeline({patworks.preprocessing.StandardScaler(), ...
                patworks.regression.PLS(NumComponents=2,Scale=false)});
            model=fit(template,X,Y);
            D=patworks.inspector.regressionInfluence(model,X,Y,Components=2,Method="refit",NJobs=1);
            expected=manualPipelineDeletions(template,X,Y,D.DesignRank,D.ErrorVariance);
            testCase.verifyEqual(D.CooksDistance,expected,AbsTol=1e-10);
            testCase.verifyTrue(D.RefitsPreprocessing);
            testCase.verifyTrue(D.RefitsLatentBasis);
            testCase.verifyFalse(D.ExactClassicalCook);
        end
        function deletionSlicesTensorSampleMetadataWithoutFlattening(testCase)
            [X,Y]=fixture();sample=struct('Tensor',reshape((1:size(X,1)*6)/100,size(X,1),2,3));
            template=patworks.Pipeline({patworks.adaptation.MetadataFunctionTransformer(Func=@tensorMetadataShift,MetadataFields="Tensor"), ...
                patworks.regression.MLR(NJobs=1)});
            model=fit(template,X,Y,Metadata=sample);
            D=patworks.inspector.regressionInfluence(model,X,Y,SampleMetadata=sample,Method="refit",NJobs=1);
            testCase.verifyTrue(all(D.RefitStatus=="ok",'all'));
            testCase.verifyTrue(all(D.Defined,'all'));
            testCase.verifyError(@()patworks.inspector.regressionInfluence(model,X,Y,Metadata=sample,Method="refit",NJobs=1), ...
                'patworks:diagnostics:InfluenceMetadata');
        end
        function failedDeletedComponentFitIsExplicitlyUndefined(testCase)
            X=[1;zeros(9,1)];Y=[7;sin((1:9)')];
            model=fit(patworks.regression.PCR(NumComponents=1,NJobs=1),X,Y);
            D=patworks.inspector.regressionInfluence(model,X,Y,Method="refit",NJobs=1);
            testCase.verifyEqual(D.RefitStatus(1),"failed");
            testCase.verifyGreaterThan(strlength(D.RefitErrorIdentifier(1)),0);
            testCase.verifyTrue(isnan(D.CooksDistance(1)));
        end
        function staticFeatureMetadataIsNotConfusedWithSampleRows(testCase)
            t=(1:6)';X=[t,cos(t),2*t,3*cos(t),ones(6,1),zeros(6,1)];Y=sin(t.^2)+.2*t;
            metadata=struct('XAxis',(100:105)','FeatureNames',("f"+string(1:6))');
            template=patworks.Pipeline({patworks.adaptation.MetadataFunctionTransformer( ...
                Func=@featureMetadataIdentity,MetadataFields=["XAxis","FeatureNames"]),patworks.regression.MLR(NJobs=1)});
            model=fit(template,X,Y,Metadata=metadata);
            D=patworks.inspector.regressionInfluence(model,X,Y,Metadata=metadata,Method="refit",NJobs=1);
            testCase.verifyTrue(all(D.RefitStatus=="ok",'all'));
            testCase.verifyTrue(all(D.Defined,'all'));
            testCase.verifyEqual(D.ModelMetadata.XAxis,metadata.XAxis);
        end
        function influenceRemainsDefinedAcrossExtremeResponseUnits(testCase)
            [X,Y]=fixture();first=fit(patworks.regression.MLR(NJobs=1),X,Y);
            second=fit(patworks.regression.MLR(NJobs=1),X,Y.*[1e-180 1e180]);
            D=patworks.inspector.regressionInfluence(first,X,Y);
            changed=patworks.inspector.regressionInfluence(second,X,Y.*[1e-180 1e180]);
            testCase.verifyEqual(changed.CooksDistance,D.CooksDistance,AbsTol=1e-10);
            testCase.verifyTrue(all(changed.Defined,'all'));
        end
    end
    methods (Test,TestTags={'Parallel','PCT'})
        function parallelDeletionRefitsMatchSerialAndPreserveRng(testCase)
            requirePool(testCase);[X,Y]=fixture();model=fit(patworks.regression.PCR(NumComponents=2,NJobs=1),X,Y);
            serial=patworks.inspector.regressionInfluence(model,X,Y,Method="refit",NJobs=1);
            before=rng;
            parallel=patworks.inspector.regressionInfluence(model,X,Y,Method="refit",NJobs=6);
            testCase.verifyEqual(parallel.CooksDistance,serial.CooksDistance,AbsTol=1e-10);
            testCase.verifyEqual(parallel.RefitStatus,serial.RefitStatus);
            testCase.verifyEqual(parallel.Execution.Backend,"parfor");
            testCase.verifyEqual(rng,before);
        end
    end
end

function [X,Y]=fixture()
    t=(1:32)';X=[sin(t/4),cos(t/7),t/20];
    Y=1+X*[2 -1;-.5 3;1 .2]+[.15*sin(t.^2),.1*cos(t.^2)];
end

function [distance,leverage]=deletedCaseOracle(design,Y)
    n=size(design,1);rankDesign=rank(design);fit=design*(pinv(design)*Y);
    variance=sum((Y-fit).^2,1)/(n-rankDesign);
    distance=zeros(size(Y));
    for row=1:n
        keep=(1:n)'~=row;deleted=pinv(design(keep,:))*Y(keep,:);
        difference=fit-design*deleted;
        distance(row,:)=sum(difference.^2,1)./(rankDesign*variance);
    end
    leverage=diag(design*pinv(design));
end

function X=metadataShift(X,metadata)
    X=X+metadata.Offset;
end

function X=tensorMetadataShift(X,metadata)
    if ~isequal(size(metadata.Tensor),[size(X,1) 2 3])
        error('patworks:test:InfluenceTensorMetadata','Row metadata lost its trailing dimensions.');
    end
    X=X+metadata.Tensor(:,2,3);
end

function X=featureMetadataIdentity(X,metadata)
    if numel(metadata.XAxis)~=size(X,2) || numel(metadata.FeatureNames)~=size(X,2)
        error('patworks:test:InfluenceFeatureMetadata','Feature metadata must remain aligned to columns during deletion.');
    end
end

function values=manualPipelineDeletions(template,X,Y,rankDesign,variance)
    full=fit(template,X,Y);baseline=predict(full,X);n=size(X,1);values=zeros(size(Y));
    for row=1:n
        keep=(1:n)'~=row;deleted=fit(template,X(keep,:),Y(keep,:));
        delta=baseline-predict(deleted,X);values(row,:)=sum(delta.^2,1)./(rankDesign*variance);
    end
end

function requirePool(testCase)
    testCase.assumeTrue(exist('gcp','file')==2 && license('test','Distrib_Computing_Toolbox'));
    pool=gcp('nocreate');
    if isempty(pool),pool=parpool('Threads',patworks.internal.parallelWorkerLimit());testCase.addTeardown(@()delete(pool));end
    testCase.assumeGreaterThanOrEqual(pool.NumWorkers,2);
end
