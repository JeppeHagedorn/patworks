classdef Calibration016Test < matlab.unittest.TestCase
    methods (Test)
        function recursiveUpdateMatchesWeightedPLS(t)
            [x,y] = example();
            first = patworks.regression.PLS(NumComponents=1,Scale=false);
            first = first.fit(x,y);
            w = abs(first.Coef)/max(abs(first.Coef));
            next = first.fit(x.*w,y);
            w2 = w.*abs(next.Coef);
            s = patworks.featureSelection.RecursivePLSSelector(NumComponents=1,MaxIterations=2,Threshold=.1);
            s = s.fit(x,y);
            t.verifyEqual(s.WeightPath,[ones(1,3);w;w2/max(w2)],AbsTol=1e-9);
            t.verifyEqual(s.transform(x),x(:,s.getSupport()));
            t.verifyEqual(s.getSupport(),s.WeightPath(end,:)>=.1);
        end
        function responseAndRankValidated(t)
            [x,y] = example();
            s = patworks.featureSelection.RecursivePLSSelector();
            t.verifyError(@()s.fit(x,[y y]),'patworks:featureSelection:Response');
            t.verifyError(@()s.fit(x,ones(size(y))),'patworks:featureSelection:Response');
            e = patworks.regression.PredictorEnvelope(Dimension=3,NumBasis=3);
            t.verifyError(@()e.fit(x(:,[1 1 1]),y),'patworks:regression:Rank');
        end
        function envelopeFindsSmallSignalUnderLargeNuisance(t)
            a = (-4:4)'; [s,d]=ndgrid(a,a); x = [100*s(:)+d(:),100*s(:)-d(:)];
            y = 7+3*d(:);
            m = patworks.regression.PredictorEnvelope(Dimension=1);
            m = m.fit(x,y);
            t.verifyEqual(m.predict(x),y,AbsTol=1e-6);
            t.verifyEqual(m.Coefficients,[1.5;-1.5],AbsTol=1e-6);
            t.verifyEqual(m.Basis'*m.Basis,1,AbsTol=1e-10);
        end
        function fullEnvelopeEqualsLeastSquares(t)
            [x,y] = example();
            m = patworks.regression.PredictorEnvelope(Dimension=3,NumBasis=3);
            m = m.fit(x,y);
            t.verifyEqual(m.predict(x),[ones(length(y),1) x]*([ones(length(y),1) x]\y),AbsTol=1e-8);
            t.verifySize(m.transform(x),[length(y) 3]);
            % One output name per transform column (it returned the input names before).
            t.verifyEqual(getFeatureNamesOut(m),"envelope"+string(0:2));
        end
        function envelopeDropsDirectionsBelowCovarianceResolution(t)
            [x,y]=example(); x=[x,1e-12*sin((1:length(y))'*.31)];
            m=patworks.regression.PredictorEnvelope(Dimension=2,NumBasis=4);
            m=m.fit(x,y);
            t.verifyEqual(m.TrainingRank,3);
            t.verifyTrue(all(isfinite(m.predict(x))));
            t.verifyLessThanOrEqual(diff(m.ObjectivePath),zeros(numel(m.ObjectivePath)-1,1));
        end
        function barlowUsesOnlyAvailableLabelsAndIsDeterministic(t)
            [x,y] = example(); y(2:2:end)=NaN;
            m = patworks.regression.PairedBarlowRegressor(Dimension=2,Epochs=20);
            original = rng; a=m.fitPaired(x,x+.05*sin(x),y); b=m.fitPaired(x,x+.05*sin(x),y);
            t.verifyEqual(a.predict(x),b.predict(x),AbsTol=1e-12);
            t.verifyEqual(rng,original);
            t.verifyEqual(a.LabeledCount,nnz(isfinite(y)));
            t.verifyEqual(getFeatureNamesOut(a),"prediction");
            t.verifySize(transform(a,x),[size(x,1) 1]);
            t.verifyLessThanOrEqual(a.Loss(end),a.Loss(1)+1e-10);
            t.verifyEqual(a.predict(x),a.Intercept+(x-a.Center)*a.Coefficients,AbsTol=1e-9);
            t.verifyError(@()m.fitPaired(x,x(2:end,:),y),'patworks:regression:Pairs');
        end
        function consistencyHasSupervisedLimitAndUsesUnlabelledPairs(t)
            [x,y] = example(); y(2:2:end)=NaN;
            m = patworks.regression.ConsistencyRegressor(Regularization=.001,ConsistencyWeight=0);
            m = m.fitPaired(x,x,y);
            k=isfinite(y); z=x(k,:)-mean(x(k,:),1);
            expected=(z'*z/nnz(k)+.001*eye(3))\(z'*(y(k)-mean(y(k)))/nnz(k));
            t.verifyEqual(m.Coefficients,expected,AbsTol=1e-8);
            n=patworks.regression.ConsistencyRegressor(Regularization=.001,ConsistencyWeight=4);
            n=n.fitPaired(x,x.*[1 1 2],y);
            t.verifyLessThan(abs(n.Coefficients(3)),abs(expected(3)));
            t.verifyError(@()m.fitPaired(x,x,nan(size(y))),'patworks:regression:Labels');
        end
        function teacherOffsetAppliesToTheSecondViewOnly(t)
            % One teacher round against an independent stacked
            % least-squares solve, and values from a numpy port.
            [x,y] = example(); y(2:2:end) = NaN;
            shift = [0.3 -0.2 0.5];
            v = x + shift;
            m = patworks.regression.ConsistencyRegressor(Method="teacher", ...
                Regularization=1e-3,ConsistencyWeight=2,TeacherUpdates=1);
            m = m.fitPaired(x,v,y);
            k = isfinite(y); n = nnz(k); u = ~k; mu = nnz(u);
            c = mean(x(k,:),1); xc = x-c; vc = v-c; yc = y(k)-mean(y(k));
            b0 = [xc(k,:)/sqrt(n); sqrt(1e-3)*eye(3)] \ [yc/sqrt(n); zeros(3,1)];
            pseudo = xc(u,:)*b0;               % teacher: first view, no offset
            stacked = [xc(k,:)/sqrt(n), zeros(n,1); sqrt(1e-3)*eye(4); ...
                sqrt(2/mu)*[vc(u,:), ones(mu,1)]];
            target = [yc/sqrt(n); zeros(4,1); sqrt(2/mu)*pseudo];
            expected = stacked \ target;
            t.verifyEqual(m.Coefficients,expected(1:3),AbsTol=1e-10);
            t.verifyEqual(m.ViewOffset,expected(4),AbsTol=1e-10);
            t.verifyEqual(m.Coefficients,[1.9870076667935122;-0.3575383807226577; ...
                0.9797138275741425],AbsTol=1e-10);
            t.verifyEqual(m.ViewOffset,-1.1568660985950667,AbsTol=1e-10);
            % The intercept is the assayed mean: first-view predictions
            % carry no offset.
            t.verifyEqual(m.Intercept,mean(y(k)),AbsTol=1e-12);

            % Converged: the offset is the view bias -shift*b, and the
            % coefficients stay near the generating [2;-0.4;1] (up to 0.20
            % the offset compounded over rounds and distorted them).
            m = patworks.regression.ConsistencyRegressor(Method="teacher", ...
                ConsistencyWeight=4,TeacherUpdates=50);
            m = m.fitPaired(x,v,y);
            t.verifyEqual(m.ViewOffset,-shift*m.Coefficients,AbsTol=1e-4);
            t.verifyEqual(m.Coefficients,[2;-0.4;1],AbsTol=0.06);
            t.verifyEqual(m.predict(v)+m.ViewOffset,m.predict(x),AbsTol=1e-4);
            paired = patworks.regression.ConsistencyRegressor();
            paired = paired.fitPaired(x,v,y);
            t.verifyEqual(paired.ViewOffset,0);
        end
        function knownInputsAndGroupingForBatchSelection(t)
            [x,y] = example(); pool=[x(1,:);x(1,:);x(end,:);x(5,:)];
            [ids,info]=patworks.modelSelection.selectAssayBatch(x,y,pool,["A";"A";"B";"C"],BatchSize=2);
            t.verifySize(unique(ids),[2 1]);
            t.verifyEqual(height(info),3);
            t.verifyTrue(all(ismember(ids,info.ID)));
        end
        function teacherAndSyntheticPairsUseLocalRandomStream(t)
            [x,y]=example(); y(2:2:end)=NaN;
            m=patworks.regression.ConsistencyRegressor(Method="teacher",SyntheticCount=8, ...
                GANEpochs=5,TeacherUpdates=4);
            before=rng; m=m.fitPaired(x,x+.02*sin(x),y);
            t.verifyEqual(rng,before); t.verifyTrue(all(isfinite(m.predict(x))));
            t.verifyEqual(m.SyntheticCountUsed,8);
            t.verifyTrue(all(m.PseudoLabelCounts<=nnz(isnan(y))+8));
        end
    end
end
function [x,y] = example()
    a=(1:32)'; x=[sin(a),cos(2*a),mod(a,5)]; y=x*[2;-.4;1]+.1*cos(a);
end
