classdef DomainInvariantPLSTest < matlab.unittest.TestCase
    %DomainInvariantPLSTest - Verify domain adaptation and prospective use
    methods (TestClassSetup)
        function project(t)
            t.applyFixture(matlab.unittest.fixtures.PathFixture(fileparts(fileparts(mfilename('fullpath')))));
        end
    end
    methods (Test)
        function oneComponentMatchesDirectCovarianceSolve(t)
            [x,y,z] = calibration();
            gamma = 12;
            f = patworks.regression.DomainInvariantPLS(NumComponents=1,Regularization=gamma).fit(x,y,z);
            xs = x-mean(x);
            xt = z-mean(z);
            yc = y-mean(y);
            [v,d] = eig(cov(xs)-cov(xt));
            penalty = v*abs(d)*v.';
            w = (eye(size(x,2))+gamma*penalty/(yc.'*yc))\(xs.'*yc);
            w = w/norm(w);
            ts = xs*w;
            slope = w*((ts.'*yc)/(ts.'*ts));
            t.verifyEqual(f.Coef,slope.',AbsTol=1e-11);
            t.verifyEqual(f.SourceScoreVariance,var(ts),AbsTol=1e-11);
            t.verifyEqual(f.TargetScoreVariance,var(xt*w),AbsTol=1e-11);
        end

        function zeroPenaltyRecoversSourcePLS(t)
            [x,y,z] = calibration();
            reference = patworks.regression.PLS(NumComponents=3,Scale=false).fit(x,y);
            fitted = patworks.regression.DomainInvariantPLS(NumComponents=3,Regularization=0).fit(x,y,z);
            t.verifyEqual(fitted.Coef,reference.Coef,AbsTol=1e-10);
            t.verifyEqual(fitted.predict(x,Domain="source"),reference.predict(x),AbsTol=1e-10);
            t.verifyEqual(fitted.predict(z),reference.predict(z-mean(z)+mean(x)),AbsTol=1e-10);
        end

    end

    methods (Test, TestTags = {'Stochastic'})
        function wideCalibrationMatchesIntrinsicCoordinates(t)
            [x,y,z] = calibration();
            stream = RandStream('mt19937ar','Seed',testSupport.seed(551));
            [q,~] = qr(randn(stream,120,5),0);
            spec = patworks.regression.DomainInvariantPLS(NumComponents=3,Regularization=16);
            narrow = spec.fit(x,y,z);
            wide = spec.fit(x*q.',y,z*q.');
            t.verifyEqual(wide.predict(z*q.'),narrow.predict(z),AbsTol=1e-10);
            t.verifyEqual(wide.Coef*q,narrow.Coef,AbsTol=1e-10);
        end
    end

    methods (Test)

        function heldOutRowsCannotChangeTargetCenterOrPrediction(t)
            [x,y,z] = calibration();
            fit = patworks.regression.DomainInvariantPLS().fit(x,y,z);
            shifted = z(8,:)+3;
            rows = [shifted;z(5,:)-11;shifted];
            preds = fit.predict(rows);
            t.verifyEqual(preds([1;3]),repmat(fit.predict(shifted),2,1),AbsTol=1e-12);
            t.verifyEqual(fit.TargetMean,mean(z,1));
            t.verifyEqual(fit.predict(fit.TargetMean),mean(y),AbsTol=1e-12);
        end

        function fitsIdenticalPrefixForBothDomains(t)
            [x,y,z] = calibration();
            prefix = patworks.preprocessing.StandardScaler();
            shared = prefix.fit(x);
            spec = patworks.regression.DomainInvariantPLS(Preprocessing=prefix,Regularization=9);
            automatic = spec.fit(x,y,z);
            manual = patworks.regression.DomainInvariantPLS(Regularization=9).fit(shared.transform(x),y,shared.transform(z));
            t.verifyEqual(automatic.FittedPreprocessing.Mean,mean(x),AbsTol=1e-12);
            t.verifyEqual(automatic.predict(z),manual.predict(shared.transform(z)),AbsTol=1e-11);
            t.verifyFalse(spec.IsFitted);
        end

        function rejectsMismatchedPhysicalAxes(t)
            [x,y,z] = calibration();
            model = patworks.regression.DomainInvariantPLS();
            m = struct('XAxis',100:10:140,'XAxisUnits',"nm");
            shifted = m;
            shifted.XAxis = m.XAxis+0.4;
            t.verifyError(@()model.fit(x,y,z,Metadata=m,TargetMetadata=shifted),'patworks:io:FeatureAxis');
            f = model.fit(x,y,z,Metadata=m);
            t.verifyError(@()f.predict(z,Metadata=shifted),'patworks:io:FeatureAxis');
            t.verifyError(@()f.predict(z),'patworks:io:MissingFeatureMetadata');
        end

        function respondsToShiftAndHandlesFlatTarget(t)
            [x,y,z] = calibration();
            plain = patworks.regression.DomainInvariantPLS(NumComponents=1,Regularization=0).fit(x,y,z);
            adapted = patworks.regression.DomainInvariantPLS(NumComponents=1,Regularization=100).fit(x,y,z);
            t.verifyLessThan(abs(adapted.TargetScoreVariance-adapted.SourceScoreVariance), ...
                abs(plain.TargetScoreVariance-plain.SourceScoreVariance));
            flat = repmat([1 2 3 4 5],size(z,1),1);
            estimated = patworks.regression.DomainInvariantPLS(NumComponents=2).fit(x,y,flat);
            t.verifyEqual(estimated.TargetScoreVariance,[0;0]);
            t.verifyEqual(estimated.predict(flat),repmat(mean(y),size(z,1),1),AbsTol=1e-12);
        end

        function constantResponseAndRefit(t)
            [x,y,z] = calibration();
            f = patworks.regression.DomainInvariantPLS().fit(x,y,z);
            g = f.fit(x,3*ones(size(y)),z);
            t.verifyEqual(g.NumComponentsFitted,0);
            t.verifyEqual(g.predict(z),3*ones(size(z,1),1));
            t.verifyEqual(f.NumComponentsFitted,2);
        end

        function rejectsIncompatibleInputs(t)
            [x,y,z] = calibration();
            spec = patworks.regression.DomainInvariantPLS();
            t.verifyError(@()spec.predict(x),'patworks:estimator:NotFitted');
            t.verifyError(@()spec.fit(x,y),'patworks:regression:TransferTarget');
            t.verifyError(@()spec.fit(x,y,z(1,:)),'patworks:regression:TransferData');
            t.verifyError(@()spec.fit(x,y,z(:,1:3)),'patworks:regression:TransferData');
            t.verifyError(@()spec.fit(x,[y y],z),'patworks:regression:ResponseSize');
            prefix = patworks.preprocessing.StandardScaler().fit(x);
            t.verifyError(@()patworks.regression.DomainInvariantPLS(Preprocessing=prefix),'patworks:regression:SpectralView');
        end
    end
end

function [x,y,z] = calibration()
    stream = RandStream('mt19937ar','Seed',44);
    x = randn(stream,30,5);
    y = x*[1.2;1;.3;-.5;.2]+.01*randn(stream,30,1);
    z = randn(stream,23,5);
    z(:,1) = 4*z(:,1)+2;
end
