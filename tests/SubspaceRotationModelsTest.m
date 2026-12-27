classdef SubspaceRotationModelsTest < matlab.unittest.TestCase
    %SubspaceRotationModelsTest - Verify rotation, sparse PCA and physical calibration
    properties (TestParameter)
        SparseAlgorithm={"deflation","als"}
    end
    methods (TestClassSetup)
        function project(testCase)
            root=fileparts(fileparts(mfilename('fullpath')));
            testCase.applyFixture(matlab.unittest.fixtures.PathFixture(root));
        end
    end
    methods (Test)
        function orthomaxPreservesOrthogonalityAndCriterion(testCase)
            A=loadingFixture();
            [rotated,R,history,info]=patworks.decomposition.orthomax(A,Tolerance=1e-11);
            testCase.verifyEqual(R.'*R,eye(3),AbsTol=2e-12);
            testCase.verifyEqual(rotated,A*R,AbsTol=1e-13);
            testCase.verifyGreaterThanOrEqual(diff(history),-1e-11);
            testCase.verifyEqual(history(end),criterion(rotated,1),AbsTol=1e-11);
            testCase.verifyTrue(info.Converged);
        end
        function twoFactorQuartimaxMatchesDenseAngleOracle(testCase)
            A=loadingFixture();A=A(:,1:2);
            [rotated,~,history]=patworks.decomposition.orthomax(A,Method="quartimax",Tolerance=1e-12);
            expected=angleOracle(A,0);
            testCase.verifyGreaterThanOrEqual(history(end),expected-1e-8);
            testCase.verifyEqual(history(end),criterion(rotated,0),AbsTol=1e-12);
        end
        function namedOrthomaxPresetsMatchTheirNumericGamma(testCase)
            A=loadingFixture();
            [named,R]=patworks.decomposition.orthomax(A,Method="equamax");
            [numeric,Q]=patworks.decomposition.orthomax(A,Gamma=1.5);
            testCase.verifyEqual(named,numeric,AbsTol=1e-12);
            testCase.verifyEqual(R,Q,AbsTol=1e-12);
        end
        function singleRowQuartimaxImprovesTheCriterion(testCase)
            [rotated,R,history,info]=patworks.decomposition.orthomax([1 1],Method="quartimax");
            testCase.verifyEqual(rotated,[1 1]*R,AbsTol=1e-12);
            testCase.verifyEqual(rotated,[sqrt(2) 0],AbsTol=1e-12);
            testCase.verifyEqual(history(end),4,AbsTol=2e-12);
            testCase.verifyGreaterThan(history(end),history(1));
            testCase.verifyTrue(info.Converged);
        end
        function normalizedRotationHandlesZeroRowsAndScale(testCase)
            A=[loadingFixture();zeros(1,3)];
            [first,R]=patworks.decomposition.orthomax(A,Normalize=true);
            second=patworks.decomposition.orthomax(1e80*A,Normalize=true);
            testCase.verifyEqual(first,A*R,AbsTol=1e-12);
            testCase.verifyEqual(second/1e80,first,AbsTol=1e-12);
            testCase.verifyEqual(first(end,:),zeros(1,3));
        end
        function equalSumsOfSquaresKeepTheComponentOrder(testCase)
            % Both matrices already have simple structure: no rotation, only
            % the order of the columns. One rounding unit is not a larger
            % column; 0.1 % is.
            [tied,R]=patworks.decomposition.orthomax([1 0;0 1+eps]);
            testCase.verifyEqual(R,eye(2),AbsTol=1e-14);
            testCase.verifyEqual(tied,eye(2),AbsTol=1e-14);
            [larger,R]=patworks.decomposition.orthomax([1 0;0 1.001]);
            testCase.verifyEqual(R,[0 1;1 0],AbsTol=1e-14);
            testCase.verifyEqual(larger,[0 1;1.001 0],AbsTol=1e-14);
        end
        function rotatedPcaAndPcrAreOrderedByVariance(testCase)
            % Three pairs of equal channels, each pair with its own signal:
            % varimax finds the pairs. The signals have sums of squares
            % 8*[27 22 13]. The component rotated from PC2 is the third
            % signal, so the order of the unrotated components is not the
            % order by variance.
            signals=hadamard(8);
            signals=signals(:,2:4)*[-3 -3 -3;-3 -3 -2;-3 0 2].';
            pairs=kron(eye(3),[1;1])/sqrt(2);
            X=signals*pairs.'+[1 2 3 4 5 6];
            share=[27;22;13]/62;
            pca=patworks.decomposition.PCA(NumComponents=3).fit(X);
            fitted={patworks.decomposition.RotatedPCA(NumComponents=3).fit(X), ...
                patworks.decomposition.orthomax(pca), ...
                patworks.decomposition.orthomax(patworks.decomposition.orthomax(pca))};
            for k=1:numel(fitted)
                model=fitted{k};name=sprintf('PCA model %d',k);
                testCase.verifyEqual(model.XLoadings,pairs,name,AbsTol=1e-8);
                testCase.verifyEqual(model.Components,pairs.',name,AbsTol=1e-8);
                testCase.verifyEqual(model.XScores,signals,name,AbsTol=1e-7);
                testCase.verifyEqual(model.transform(X),signals,name,AbsTol=1e-7);
                testCase.verifyEqual(model.ExplainedVarianceRatio,share,name,AbsTol=1e-8);
                testCase.verifyEqual(model.ExplainedVariance,share*62*8/7,name,AbsTol=1e-6);
                testCase.verifyEqual(model.ScoreCovariance,signals.'*signals/7,name,AbsTol=1e-6);
                testCase.verifyEqual(model.inverseTransform(signals),X,name,AbsTol=1e-7);
            end
            % The components of the first two come from the PCA; those of the
            % third were rotated and in order before.
            testCase.verifyEqual(pca.XLoadings*fitted{1}.RotationMatrix,pairs,AbsTol=1e-8);
            testCase.verifyEqual(fitted{2}.RotationMatrix,fitted{1}.RotationMatrix,AbsTol=1e-12);
            testCase.verifyEqual(fitted{3}.RotationMatrix,eye(3),AbsTol=1e-8);

            y=signals*[1;2;-1]+4;
            base=patworks.regression.PCR(NumComponents=3).fit(X,y);
            model=patworks.decomposition.orthomax(base);
            testCase.verifyEqual(model.XLoadings,pairs,AbsTol=1e-8);
            testCase.verifyEqual(model.XScores,signals,AbsTol=1e-7);
            testCase.verifyEqual(model.transform(X),signals,AbsTol=1e-7);
            testCase.verifyEqual(model.ExplainedVarianceRatio,share,AbsTol=1e-8);
            testCase.verifyEqual(model.ExplainedVariance,share*62*8/7,AbsTol=1e-6);
            testCase.verifyEqual(model.inverseTransform(signals),X,AbsTol=1e-7);
            testCase.verifyEqual(model.predict(X),y,AbsTol=1e-8);
        end
        function rotatedPlsIsOrderedBySumOfSquaredLoadings(testCase)
            X=pcaFixture();y=X(:,1)-.3*X(:,3);
            base=patworks.regression.PLS(NumComponents=3).fit(X,y);
            model=patworks.decomposition.orthomax(base);
            size2=sum(model.XLoadings.^2,1);
            testCase.verifyLessThan(diff(size2),0);
        end
        function rotatedPcaRetainsReconstructionAndFullCovarianceT2(testCase)
            X=pcaFixture();base=patworks.decomposition.PCA(NumComponents=2).fit(X);
            R=[cos(.6) -sin(.6);sin(.6) cos(.6)];
            rotated=patworks.decomposition.RotatedPCA.fromPCA(base,R);
            probe=X(1:6,:)+.2;
            before=base.inverseTransform(base.transform(probe));
            after=rotated.inverseTransform(rotated.transform(probe));
            expected=sum(base.transformLatent(probe).^2./base.ExplainedVariance.',2);
            actual=rotated.diagnostics(probe);
            testCase.verifyEqual(after,before,AbsTol=2e-12);
            testCase.verifyEqual(actual.HotellingT2,expected,AbsTol=2e-11);
            testCase.verifyGreaterThan(abs(rotated.ScoreCovariance(1,2)),.1);
        end
        function orthomaxAcceptsFittedPcaWithoutRefitting(testCase)
            X=pcaFixture();base=patworks.decomposition.PCA(NumComponents=2).fit(X);
            [model,R]=patworks.decomposition.orthomax(base);
            testCase.verifyClass(model,'patworks.decomposition.RotatedPCA');
            testCase.verifyEqual(model.Mean,base.Mean);
            testCase.verifyEqual(model.XLoadings,base.XLoadings*R,AbsTol=1e-12);
            testCase.verifyEqual(model.NumSamples,base.NumSamples);
        end
        function rotatedPcaInspectorAndContributionsUseFullCovariance(testCase)
            X=pcaFixture();base=patworks.decomposition.PCA(NumComponents=2).fit(X);
            R=[cos(.6) -sin(.6);sin(.6) cos(.6)];
            model=patworks.decomposition.RotatedPCA.fromPCA(base,R);
            inspector=patworks.inspector.PCAInspector(model,X);
            detector=patworks.outliers.HotellingT2(model).fit(X);
            original=patworks.inspector.modelContributions(base,X);
            actual=patworks.inspector.modelContributions(model,X);
            testCase.verifyEqual(inspector.getScores(),model.transformLatent(X),AbsTol=1e-12);
            testCase.verifyEqual(detector.predictResiduals(X),original.HotellingT2,AbsTol=1e-10);
            testCase.verifyEqual(actual.T2Contributions,original.T2Contributions,AbsTol=1e-10);
            testCase.verifyEqual(actual.QResiduals,original.QResiduals,AbsTol=1e-12);
        end
        function rotatedPlsPreservesWholePredictionsAndNativeT2(testCase)
            X=pcaFixture();y=X(:,1)-.3*X(:,3);
            base=patworks.regression.PLS(NumComponents=2).fit(X,y);
            model=patworks.decomposition.orthomax(base);
            probe=X(1:8,:)+.1;
            before=patworks.outliers.HotellingT2(base).fit(X);
            after=patworks.outliers.HotellingT2(model).fit(X);
            testCase.verifyEqual(model.predict(probe),base.predict(probe));
            testCase.verifyEqual(model.Coef,base.Coef);
            testCase.verifyTrue(isequal(model.BaseModel,base));
            testCase.verifyEqual(after.predictResiduals(probe),before.predictResiduals(probe),AbsTol=1e-10);
            testCase.verifyFalse(ismethod(model,'predictAllComponents'));
        end
        function rotatedDiagnosticsInAPipelineIgnoreLabelsAndMetadata(testCase)
            % A pipeline passes responses, labels and metadata on. Q and T2
            % of the rotated model are those of the unrotated scores,
            % computed here from the scores and their covariance.
            X=pcaFixture();y=X(:,1)-.3*X(:,3);
            labels=repmat("low",numel(y),1);labels(y>median(y))="high";
            snv=patworks.preprocessing.SNV().fit(X);
            Z=snv.transform(X);
            bases={patworks.regression.PLS(NumComponents=2).fit(Z,y), ...
                patworks.regression.PCR(NumComponents=2).fit(Z,y), ...
                patworks.classification.PLSDA(NumComponents=2).fit(Z,labels)};
            given={y,y,labels};
            R=[cos(.6) -sin(.6);sin(.6) cos(.6)];
            metadata=struct('XAxis',1100:10:1150);
            for k=1:numel(bases)
                name=string(class(bases{k}));
                rotated=patworks.decomposition.RotatedPredictor(bases{k},R);
                model=patworks.Pipeline.fromFittedSteps({snv,rotated});
                expected=diagnostics(model,X);
                T=bases{k}.XScores;
                testCase.verifyEqual(expected.HotellingT2,sum((T/cov(T)).*T,2),name,AbsTol=1e-9);
                residual=Z-rotated.inverseTransform(T*R);
                testCase.verifyEqual(expected.QResiduals,sum(residual.^2,2),name,AbsTol=1e-12);
                testCase.verifyTrue(isequaln(diagnostics(model,X,given{k}),expected),name);
                testCase.verifyTrue(isequaln(diagnostics(model,X,Metadata=metadata),expected),name);
                testCase.verifyTrue(isequaln( ...
                    diagnostics(model,X,given{k},Metadata=metadata),expected),name);
                testCase.verifyTrue(isequaln( ...
                    diagnostics(rotated,Z,given{k},Metadata=metadata),expected),name);
            end
        end
        function rotatedPcrPreservesCalibrationRegressionAndReconstruction(testCase)
            X=pcaFixture();y=X(:,1)-.3*X(:,3);
            base=patworks.regression.PCR(NumComponents=2).fit(X,y);
            model=patworks.decomposition.orthomax(base);
            probe=X(1:8,:)+.1;
            testCase.verifyEqual(model.predict(probe),base.predict(probe));
            testCase.verifyEqual(model.Coef,base.Coef);
            testCase.verifyEqual(model.inverseTransform(model.transform(probe)), ...
                (base.transform(probe)*base.XLoadings.').*base.XScale+base.XMean,AbsTol=1e-10);
        end
        function rotatedPlsInspectorLabelsAllocatedVarianceAndCoordinates(testCase)
            X=pcaFixture();y=[X(:,1)-.3*X(:,3),X(:,2)+.2*X(:,4)];
            base=patworks.regression.PLS(NumComponents=2).fit(X,y);
            R=[cos(.6) -sin(.6);sin(.6) cos(.6)];
            model=patworks.decomposition.RotatedPredictor(base,R);
            inspector=patworks.inspector.PLSInspector(model,X,y);
            testCase.addTeardown(@()inspector.closeFigures());
            [~,originalY]=base.transform(X,y);
            testCase.verifyEqual(inspector.getYScores(),originalY*R,AbsTol=1e-11);
            testCase.verifyEqual(inspector.getPredictions(),base.predict(X));
            figures=inspector.inspect(Visible="off");
            xAxis=findobj(figures.variance_x,'Type','axes');
            yAxis=findobj(figures.variance_y,'Type','axes');
            testCase.verifyTrue(contains(string(xAxis.Title.String),"allocation"));
            testCase.verifyTrue(contains(string(yAxis.Title.String),"allocation"));
            testCase.verifyEqual(string(yAxis.YLabel.String),"Allocated Y Variance Ratio");
            scoreAxis=findobj(figures.x_vs_y_scores,'Type','axes');
            % The labels may carry the allocated variance of the coordinate.
            testCase.verifyTrue(startsWith(string(scoreAxis.XLabel.String),"X-RC1"));
            testCase.verifyTrue(startsWith(string(scoreAxis.YLabel.String),"Y-RC1"));
            artists=findobj(figures.loadings_weights,'-property','DisplayName');
            names=string({artists.DisplayName});
            testCase.verifyTrue(all(ismember(["RC1" "RC2"],names)));
        end
        function rotatedPlsRejectsSequentialInnerRelationsExplicitly(testCase)
            X=pcaFixture();y=X(:,1)-.3*X(:,3);
            pipeline=patworks.Pipeline({patworks.preprocessing.StandardScaler(), ...
                patworks.regression.PLS(NumComponents=2)}).fit(X,y);
            rotated=patworks.decomposition.orthomax(pipeline);
            testCase.verifyError(@()patworks.inspector.plsInnerRelations(rotated,X,y), ...
                'patworks:diagnostics:RotatedInnerRelations');
            terminal=rotated.Steps{end};Z=rotated.Steps{1}.transform(X);
            testCase.verifyError(@()patworks.inspector.plsInnerRelations(terminal,Z,y), ...
                'patworks:diagnostics:RotatedInnerRelations');
        end
        function rotatedPlsdaPreservesLabelsAndRejectsRegressionInspector(testCase)
            X=pcaFixture();labels=repmat("amber",size(X,1),1);labels(X(:,1)>median(X(:,1)))="violet";
            base=patworks.classification.PLSDA(NumComponents=2).fit(X,labels);
            model=patworks.decomposition.orthomax(base);
            testCase.verifyEqual(model.predict(X),base.predict(X));
            testCase.verifyEqual(model.Classes,base.Classes);
            testCase.verifyTrue(isequal(model.BaseModel,base));
            testCase.verifyError(@()patworks.inspector.PLSInspector(model,X,double(labels=="violet")), ...
                'patworks:inspector:InvalidModel');
        end
        function rotatingFittedPipelineRetainsPrefixAndPrediction(testCase)
            X=pcaFixture();y=X(:,1)-.3*X(:,3);
            pipeline=patworks.Pipeline({patworks.preprocessing.StandardScaler(), ...
                patworks.regression.PLS(NumComponents=2)}).fit(X,y);
            model=patworks.decomposition.orthomax(pipeline);
            testCase.verifyTrue(isequal(model.Steps{1},pipeline.Steps{1}));
            testCase.verifyEqual(model.predict(X),pipeline.predict(X));
            testCase.verifyEqual(model.Steps{end}.BaseModel.Coef,pipeline.Steps{end}.Coef);
            testCase.verifyEqual(model.transform(X), ...
                pipeline.transform(X)*model.Steps{end}.RotationMatrix,AbsTol=1e-11);
            metadata=model.transformMetadata(struct('XAxis',1:size(X,2),'Marker',"retained"));
            testCase.verifyFalse(isfield(metadata,'XAxis'));
            testCase.verifyEqual(metadata.FeatureNames,["rotatedlv0" "rotatedlv1"]);
            testCase.verifyEqual(metadata.Marker,"retained");
            testCase.verifyEqual(model.getFeatureNamesOut(),metadata.FeatureNames);
        end
        function sparseRelaxedBoundRecoversPcaSubspace(testCase,SparseAlgorithm)
            X=pcaFixture();
            model=patworks.decomposition.SparsePCA(NumComponents=2, ...
                L1Bound=sqrt(size(X,2)),Algorithm=SparseAlgorithm).fit(X);
            base=patworks.decomposition.PCA(NumComponents=2).fit(X);
            testCase.verifyEqual(model.inverseTransform(model.transform(X)), ...
                base.inverseTransform(base.transform(X)),AbsTol=1e-10);
            testCase.verifyEqual(sum(model.ExplainedVarianceRatio),sum(base.ExplainedVarianceRatio),AbsTol=1e-12);
        end
        function sparseLoadingsRespectUnitAndL1Constraints(testCase,SparseAlgorithm)
            X=pcaFixture();
            model=patworks.decomposition.SparsePCA(NumComponents=2,L1Bound=1.4, ...
                Algorithm=SparseAlgorithm,MaxIterations=300).fit(X);
            testCase.verifyEqual(sum(model.XLoadings.^2,1),ones(1,2),AbsTol=1e-10);
            testCase.verifyLessThanOrEqual(sum(abs(model.XLoadings),1),1.4+1e-9);
            testCase.verifyTrue(all(isfinite(model.transform(X)),'all'));
        end
        function sparseProjectionAndT2MatchIndependentLinearAlgebra(testCase)
            X=pcaFixture();model=patworks.decomposition.SparsePCA(NumComponents=2,L1Bound=1.4).fit(X);
            probe=X(1:5,:)+.1;
            scores=(probe-model.Mean)./model.XScale*pinv(model.XLoadings).';
            centered=scores-model.ScoreMean;
            expected=sum((centered/model.ScoreCovariance).*centered,2);
            actual=model.diagnostics(probe);
            testCase.verifyEqual(model.transform(probe),scores,AbsTol=1e-11);
            testCase.verifyEqual(actual.HotellingT2,expected,AbsTol=1e-10);
        end
        function sparseVarianceTableUsesNestedProjectionFits(testCase)
            X=pcaFixture();model=patworks.decomposition.SparsePCA(NumComponents=2,L1Bound=1.4).fit(X);
            Z=(X-model.Mean)./model.XScale;
            cumulative=prefixVariance(Z,model.XLoadings);
            testCase.verifyEqual(cumsum(model.ExplainedVarianceRatio),cumulative(:),AbsTol=1e-10);
            testCase.verifyGreaterThanOrEqual(model.ExplainedVarianceRatio,-1e-12);
        end
        function sparseNonnegativeOrthogonalAlgorithmScoresAreExplicit(testCase)
            X=pcaFixture();
            model=patworks.decomposition.SparsePCA(NumComponents=2,L1Bound=1.8, ...
                Algorithm="als",Nonnegative=true,OrthogonalScores=true,MaxIterations=100).fit(X);
            testCase.verifyGreaterThanOrEqual(model.XLoadings,0);
            normalized=model.AlgorithmScores./vecnorm(model.AlgorithmScores);
            testCase.verifyEqual(normalized.'*normalized,eye(2),AbsTol=1e-9);
            testCase.verifyEqual(model.transform(X),model.XScores,AbsTol=1e-12);
        end
        function sparsePcaWorksInInspectorAndPipeline(testCase)
            X=pcaFixture();
            model=patworks.decomposition.SparsePCA(NumComponents=2,L1Bound=1.4).fit(X);
            inspector=patworks.inspector.PCAInspector(model,X);
            contributions=patworks.inspector.modelContributions(model,X);
            testCase.verifyEqual(inspector.getLoadings(),model.XLoadings);
            testCase.verifyEqual(contributions.HotellingT2,model.diagnostics(X).HotellingT2,AbsTol=1e-10);
        end
        function sbcIdentityCovarianceHasClosedFormUnitResponse(testCase)
            X=[eye(4);-eye(4)]*sqrt(7/2);g=[1;2;0;1];
            model=patworks.regression.SBC(AnalyteSpectrum=g).fit(X);
            testCase.verifyEqual(model.Coef,g/(g.'*g),AbsTol=1e-12);
            testCase.verifyEqual(model.UnitResponse,1,AbsTol=1e-13);
            testCase.verifyEqual(model.Sensitivity,1/norm(model.Coef),AbsTol=1e-12);
        end
        function sbcAgreesWithDenseCovarianceOracle(testCase)
            [X,g]=noiseFixture();ridge=.15;S=cov(X);S=S+ridge*trace(S)/size(X,2)*eye(size(X,2));
            raw=S\g;expected=raw/(g.'*raw);
            model=patworks.regression.SBC(AnalyteSpectrum=g,Regularization=ridge).fit(X);
            testCase.verifyEqual(model.Coef,expected,AbsTol=1e-10);
        end
    end

    methods (Test, TestTags = {'Stochastic'})
        function rotatedPCAOrderIgnoresRowOrder(testCase)
            % PCA loadings do not depend on the order of the rows, so
            % "rotated component 1" must not either.
            stream=RandStream('mt19937ar','Seed',testSupport.seed(211));
            template=patworks.decomposition.RotatedPCA(NumComponents=3);
            for trial=1:50
                X=(randn(stream,40,3).*[5 3 2])*randn(stream,3,60)+.05*randn(stream,40,60);
                rows=randperm(stream,40);
                first=template.fit(X);
                second=template.fit(X(rows,:));
                testCase.verifyLessThan(diff(first.ExplainedVarianceRatio),1e-9,sprintf('Data set %d',trial));
                testCase.verifyEqual(second.XLoadings,first.XLoadings,sprintf('Data set %d',trial),AbsTol=1e-8);
                testCase.verifyEqual(second.XScores,first.XScores(rows,:),sprintf('Data set %d',trial),AbsTol=1e-6);
            end
        end
        function sbcWideRidgeIncludesCovarianceNullSpace(testCase)
            stream=RandStream('mt19937ar','Seed',testSupport.seed(39));X=randn(stream,7,30);g=randn(stream,30,1);
            ridge=.2;S=cov(X);S=S+ridge*trace(S)/30*eye(30);raw=S\g;expected=raw/(g.'*raw);
            model=patworks.regression.SBC(AnalyteSpectrum=g,Regularization=ridge).fit(X);
            testCase.verifyEqual(model.Coef,expected,AbsTol=2e-10);
            testCase.verifyEqual(model.UnitResponse,1,AbsTol=1e-12);
        end
    end

    methods (Test)
        function sbcNoiseSubspaceAndOffsetRemainFixed(testCase)
            X=[diag([3 2 1]);-diag([3 2 1])];g=[1;2;3];
            model=patworks.regression.SBC(AnalyteSpectrum=g, ...
                NumNoiseComponents=2,ConcentrationOffset=5).fit(X);
            expected=[1/(18/5);2/(8/5);0];expected=expected/(g.'*expected);
            testCase.verifyEqual(model.Coef,expected,AbsTol=1e-12);
            testCase.verifyEqual(model.predict([zeros(1,3);g.']),[5;6],AbsTol=1e-12);
        end
        function sbcRejectsUnidentifiableSignalAndSupervisedMisuse(testCase)
            X=[-1 0 0;1 0 0;0 -1 0;0 1 0];
            first=patworks.regression.SBC(AnalyteSpectrum=[0;0;1]);
            second=patworks.regression.SBC(AnalyteSpectrum=[1;0;0]);
            testCase.verifyError(@()first.fit(X),'patworks:regression:UnidentifiableSignal');
            testCase.verifyError(@()second.fit(X,ones(4,1)),'patworks:regression:NoiseCalibrationOnly');
        end
        function fittedModelsPreserveCallerState(testCase)
            stream=RandStream.getGlobalStream();state=stream.State;X=pcaFixture();
            model=patworks.decomposition.SparsePCA(NumComponents=2,L1Bound=1.4).fit(X);
            model.transform(X(1:3,:));
            testCase.verifySameHandle(RandStream.getGlobalStream(),stream);
            testCase.verifyEqual(stream.State,state);
        end
        function inputErrorsAreExplicit(testCase)
            testCase.verifyError(@()patworks.decomposition.orthomax(ones(3),Gamma=-1),'patworks:decomposition:OrthomaxGamma');
            testCase.verifyError(@()patworks.decomposition.SparsePCA(L1Bound=.5).fit(pcaFixture()),'patworks:decomposition:SparseL1Bound');
            model=patworks.decomposition.SparsePCA();
            testCase.verifyError(@()model.transform(ones(2,4)),'patworks:estimator:NotFitted');
        end
    end
end
function A=loadingFixture()
    A=[.8 .1 .2;.7 .2 -.1;.1 .8 .2;.2 .7 -.1;-.1 .2 .8;.2 -.1 .7];
end
function X=pcaFixture()
    stream=RandStream('mt19937ar','Seed',103);
    score=randn(stream,45,3).*[4 1.5 .3];
    X=score*loadingFixture().'+.01*randn(stream,45,6)+[1 2 3 4 5 6];
end
function [X,g]=noiseFixture()
    stream=RandStream('mt19937ar','Seed',67);
    X=randn(stream,50,8)*chol(toeplitz(.7.^(0:7)))+[1 2 3 4 5 6 7 8];
    g=exp(-((1:8).'-4).^2/3);
end
function value=criterion(A,gamma)
    value=sum(A.^4,'all')-gamma/size(A,1)*sum(sum(A.^2,1).^2);
end
function value=angleOracle(A,gamma)
    angle=linspace(-pi/2,pi/2,40001);c=cos(angle);s=sin(angle);
    first=A(:,1)*c+A(:,2)*s;second=-A(:,1)*s+A(:,2)*c;
    value=max(sum(first.^4+second.^4,1)-gamma/size(A,1)*(sum(first.^2,1).^2+sum(second.^2,1).^2));
end
function value=prefixVariance(Z,V)
    value=zeros(1,size(V,2));total=sum(Z.^2,'all');
    for k=1:size(V,2)
        fitted=Z*pinv(V(:,1:k)).'*V(:,1:k).';value(k)=1-sum((Z-fitted).^2,'all')/total;
    end
end
