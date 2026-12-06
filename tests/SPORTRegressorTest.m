classdef SPORTRegressorTest < matlab.unittest.TestCase
    %SPORTRegressorTest - Verify independent block predictions and fold fits
    methods (TestClassSetup)
        function project(t)
            t.applyFixture(matlab.unittest.fixtures.PathFixture(fileparts(fileparts(mfilename('fullpath')))));
        end
    end
    methods (Test)
        function oneRawViewMatchesCenteredPLS(t)
            [x,y,z] = spectra();
            f = patworks.regression.SPORT({[]},NumComponents=3).fit(x,y);
            reference = patworks.regression.PLS(NumComponents=3,Scale=false).fit(x,y);
            [prediction,part] = f.predict(z);
            t.verifyEqual(prediction,reference.predict(z),AbsTol=1e-10);
            t.verifyEqual(prediction,mean(y)+part,AbsTol=1e-12);
            t.verifyEqual(f.NumComponentsFitted,3);
        end

        function twoCorrelatedViewsMatchIndependentScalarRegressions(t)
            [x,~,z] = spectra();
            x(:,2) = x(:,2)+2*x(:,1);
            z(:,2) = z(:,2)-3*z(:,1);
            y = 11+x(:,1)+2*x(:,2);
            one = patworks.preprocessing.IndexSelector(Features=1);
            two = patworks.preprocessing.IndexSelector(Features=2);
            model = patworks.regression.SPORT({one,two}).fit(x,y);
            v = x(:,1)-mean(x(:,1));
            u = x(:,2)-mean(x(:,2));
            coeff1 = v\(y-mean(y));
            proj = v\u;
            coeff2 = (u-v*proj)\(y-mean(y)-v*coeff1);
            freshV = z(:,1)-mean(x(:,1));
            freshU = z(:,2)-mean(x(:,2));
            [yp,parts] = model.predict(z);
            t.verifyEqual(parts,[freshV*coeff1,(freshU-freshV*proj)*coeff2],AbsTol=1e-11);
            t.verifyEqual(yp,11+z(:,1)+2*z(:,2),AbsTol=1e-11);
            t.verifyEqual(model.predict(z(3,:)),yp(3),AbsTol=1e-12);
            t.verifyLessThan(abs(model.Models{1}.XScores.'*model.Models{2}.XScores),1e-11);
        end

        function redundantMiddleViewLeavesLaterContributionIntact(t)
            [x,~,z] = spectra();
            one = patworks.preprocessing.IndexSelector(Features=1);
            three = patworks.preprocessing.IndexSelector(Features=3);
            y = 2*x(:,1)+x(:,3);
            f = patworks.regression.SPORT({one,one,three}).fit(x,y);
            [yp,parts] = f.predict(z);
            t.verifyEqual(f.NumComponentsFitted,[1 0 1]);
            t.verifyEqual(parts(:,2),zeros(size(z,1),1));
            t.verifyEqual(yp,2*z(:,1)+z(:,3),AbsTol=1e-11);
        end

        function zeroViewsAreNeverFittedOrTransformed(t)
            [x,y,z] = spectra();
            outside = patworks.preprocessing.IndexSelector(Features=900);
            f = patworks.regression.SPORT({outside,[]},NumComponents=[0 2]).fit(x,y);
            ref = patworks.regression.PLS(NumComponents=2,Scale=false).fit(x,y);
            [yp,parts] = f.predict(z);
            t.verifyEmpty(f.FittedViews{1});
            t.verifyEqual(parts(:,1),zeros(size(z,1),1));
            t.verifyEqual(yp,ref.predict(z),AbsTol=1e-11);
            intercept = patworks.regression.SPORT({outside},NumComponents=0).fit(x,y);
            t.verifyEqual(intercept.predict(z),repmat(mean(y),size(z,1),1));
        end

        function constantResponseAndRefitClearPastModels(t)
            [x,y,z] = spectra();
            f = patworks.regression.SPORT({[],patworks.preprocessing.StandardScaler()}).fit(x,y);
            g = f.fit(x,repmat(.3,size(y)));
            t.verifyEqual(g.NumComponentsFitted,[0 0]);
            t.verifyEqual(g.predict(z),repmat(.3,size(z,1),1));
            t.verifyTrue(all(cellfun(@isempty,g.Models)));
            t.verifyGreaterThan(sum(f.NumComponentsFitted),0);
        end

        function groupedValidationFitsViewsOnlyOnTrainingRows(t)
            [x,y,~] = spectra();
            factory = @() patworks.regression.SPORT({patworks.preprocessing.StandardScaler(),[]},NumComponents=[1 2]);
            groups = repelem((1:12).',2);
            splits = patworks.modelSelection.makeSplits(numel(y),Groups=groups,Method="venetian",NumFolds=3);
            meta = struct('XAxis',1:size(x,2));
            cv = patworks.modelSelection.crossValidate(factory,x,y,Splits=splits,Metadata=meta, ...
                Scoring="rmse",ReturnModels=true,NJobs=1);
            for k=1:numel(splits)
                train = splits(k).TrainIndices;
                held = splits(k).TestIndices;
                f = cv.FittedModels{k};
                manual = factory().fit(x(train,:),y(train),Metadata=meta);
                t.verifyEmpty(intersect(groups(train),groups(held)));
                t.verifyEqual(f.FittedViews{1}.Mean,mean(x(train,:),1),AbsTol=1e-12);
                t.verifyEqual(cv.SplitPredictions{k},manual.predict(x(held,:),Metadata=meta),AbsTol=1e-11);
            end
            f = patworks.Pipeline({factory()}).fit(x,y,Metadata=meta);
            yp = f.predict(x,Metadata=meta);
            t.verifyEqual(f.score(x,y,Metadata=meta),patworks.metrics.r2(y,yp),AbsTol=1e-12);
            changed = struct('XAxis',size(x,2):-1:1);
            t.verifyError(@()f.predict(x,Metadata=changed),'patworks:io:FeatureAxis');
        end

        function validatesViewTemplatesAndProblemDimensions(t)
            [x,y,~] = spectra();
            build = @(v)patworks.regression.SPORT({v});
            fitted = patworks.preprocessing.StandardScaler().fit(x);
            t.verifyError(@()build(fitted),'patworks:regression:SpectralView');
            t.verifyError(@()build(patworks.Pipeline({patworks.augmentation.AddNoise()})),'patworks:regression:SpectralView');
            t.verifyError(@()build(patworks.preprocessing.SavGol(Dimension=1)),'patworks:regression:SpectralView');
            t.verifyError(@()patworks.regression.SPORT({[],[]},NumComponents=2),'patworks:regression:SPORTComponents');
            m = patworks.regression.SPORT({[]},NumComponents=6);
            t.verifyError(@()m.fit(x,y),'patworks:regression:TooManyComponents');
            t.verifyError(@()m.fit(x,[y,y]),'patworks:regression:ResponseSize');
            t.verifyError(@()m.predict(x),'patworks:estimator:NotFitted');
        end
    end
end

function [x,y,z] = spectra()
    stream = RandStream('mt19937ar','Seed',90);
    x = randn(stream,24,5);
    y = 3+x*[.2;2;-1;.7;.4]+.01*randn(stream,24,1);
    z = randn(stream,9,5);
end
