classdef NetAnalyteSignalTest < matlab.unittest.TestCase
    methods (Test)
        function referenceScaleAndBlankRMS(test)
            ref = [1 3 0;3 5 0];
            bg = [0 1 0;0 2 0];
            check = [2 3 1;4 -5 0];
            m = patworks.detection.fitNetAnalyteSignal(ref,bg,EvaluationBlanks=check);
            test.verifyEqual(m.BackgroundRank,1);
            test.verifyEqual(m.NetReferenceSpectrum,[2 0 0],AbsTol=1e-14);
            test.verifyEqual(m.EvaluationBlankScores,[1;2],AbsTol=1e-14);
            test.verifyEqual(m.BlankRMS,sqrt(2.5),AbsTol=1e-14);
            test.verifyEqual(m.ReferenceNetFraction,2/sqrt(20),AbsTol=1e-14);
            x = [2 40 3;-2 0 -1;0 2 1];
            r = patworks.detection.applyNetAnalyteSignal(m,x,ReturnNetSpectra=true);
            test.verifyEqual(r.Signal,[1;-1;0],AbsTol=1e-14);
            test.verifyEqual(r.SignalToError,r.Signal/sqrt(2.5),AbsTol=1e-14);
            test.verifyEqual(r.NetSpectra,[2 0 3;-2 0 -1;0 0 1],AbsTol=1e-13);
        end
    end

    methods (Test, TestTags = {'Stochastic'})
        function agreesWithIndependentDenseProjection(test)
            stream = RandStream('mt19937ar','Seed',testSupport.seed(44));
            bg = randn(stream,3,15); bg = [bg; bg(1,:)+bg(3,:)];
            ref = randn(stream,6,15); blanks = randn(stream,10,15);
            future = randn(stream,5,15);
            projector = eye(15)-pinv(bg)*bg;
            net = projector*mean(ref,1).';
            b = net/(net.'*net);
            m = patworks.detection.fitNetAnalyteSignal(ref,bg,EvaluationBlanks=blanks);
            r = patworks.detection.applyNetAnalyteSignal(m,future);
            test.verifyEqual(r.SignalToError,(future*b)/sqrt(mean((blanks*b).^2)),AbsTol=1e-12);
            alone = patworks.detection.applyNetAnalyteSignal(m,future(3,:));
            test.verifyEqual(alone.Signal,r.Signal(3),AbsTol=1e-13);
            test.verifyEmpty(r.NetSpectra);
        end
    end

    methods (Test)
        function undefinedCasesHaveExplicitResults(test)
            bg = [2 0 0;1 0 0];
            test.verifyError(@()patworks.detection.fitNetAnalyteSignal(bg,bg),'patworks:detection:UnresolvedNAS');
            for blanks = {[], bg}
                m = patworks.detection.fitNetAnalyteSignal([2 1 0],bg,EvaluationBlanks=blanks{1});
                r = patworks.detection.applyNetAnalyteSignal(m,[99 1 0]);
                test.verifyEqual(r.Signal,1,AbsTol=1e-13);
                test.verifyTrue(isnan(r.SignalToError));
                test.verifyNotEqual(r.SignalToErrorStatus,"available");
            end
            test.verifyError(@()patworks.detection.fitNetAnalyteSignal([1 1 2],bg, ...
                NumBackgroundComponents=2),'patworks:detection:NASRank');
        end
        function truncationAndSpectralIdentities(test)
            meta = struct('XAxis',[100 200 300],'XAxisUnits',"nm");
            m = patworks.detection.fitNetAnalyteSignal([1 1 2],diag([4 2 1]), ...
                NumBackgroundComponents=1,Metadata=meta);
            test.verifyEqual(m.NetReferenceSpectrum,[0 1 2],AbsTol=1e-13);
            r = patworks.detection.applyNetAnalyteSignal(m,[3 1 2],Metadata=meta);
            test.verifyEqual(r.Signal,1,AbsTol=1e-13);
            meta.XAxis = [100 200 301];
            test.verifyError(@()patworks.detection.applyNetAnalyteSignal(m,[3 1 2],Metadata=meta), ...
                'patworks:io:FeatureAxis');
        end
    end
end
