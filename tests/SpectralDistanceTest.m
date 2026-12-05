classdef SpectralDistanceTest < matlab.unittest.TestCase
    %SpectralDistanceTest - Check pairwise geometry and covariance calibration
    methods (Test)
        function pairsUseRowsAndPreserveAmplitude(t)
            X = [0 0; 3 4; -3 4];
            Y = [0 0; 3 0];
            t.verifyEqual(patworks.metrics.spectralDistance(X,Y),[0 3;5 4;5 sqrt(52)],AbsTol=1e-13);
            t.verifyEqual(patworks.metrics.spectralDistance(X,Y,Method="manhattan"),[0 3;7 4;7 10]);
            t.verifyEqual(patworks.metrics.spectralDistance([3 4]*1e200,[0 0]),5e200,RelTol=2e-15);
            t.verifyEqual(patworks.metrics.spectralDistance(realmax,-realmax),Inf);
        end

        function cosineAndAnglesRespectDirectionAndUndefinedRows(t)
            X = [6 0;0 1;-1 0;0 0];
            Y = [2 0; 0 0];
            [D,details] = patworks.metrics.spectralDistance(X,Y,Method="cosine");
            t.verifyEqual(D,[0 NaN;1 NaN;2 NaN;NaN NaN],AbsTol=1e-15);
            t.verifyEqual(details.UndefinedSamples,[false;false;false;true]);
            t.verifyEqual(details.UndefinedReferences,[false;true]);
            t.verifyEqual(patworks.metrics.spectralDistance(X,Y,Method="spectral-angle"), ...
                [0 NaN;pi/2 NaN;pi NaN;NaN NaN],AbsTol=1e-15);
            t.verifyEqual(patworks.metrics.spectralDistance([1 1e-14],[1 0],Method="spectral-angle"),1e-14,RelTol=1e-14);
        end

        function correlationCentersEachSpectrumAndMarksConstants(t)
            X = [2 5 8; 5 5 5; 8 5 2];
            Y = [0 3 6;1 -2 1];
            [D,info] = patworks.metrics.spectralDistance(X,Y,Method="correlation");
            t.verifyEqual(D,[0 1;NaN NaN;2 1],AbsTol=1e-14);
            t.verifyEqual(info.UndefinedSamples,[false;true;false]);
            t.verifyEqual(patworks.metrics.spectralDistance(1e280*X+4e280,Y,Method="correlation"), ...
                D,AbsTol=1e-13);
        end

        function mahalanobisAgreesWithExplicitSampleCovariance(t)
            calibration = [2 1;0 4;3 2;6 1;4 9];
            X = [1 1; 2 -4;3 0];
            Y = [4 1; 0 2];
            C = cov(calibration);
            for ridge = [0 0.3]
                covariance = C+ridge*max(eig(C))*eye(2);
                want = zeros(3,2);
                for j=1:2
                    dx = X-Y(j,:);
                    want(:,j) = sqrt(sum((dx/covariance).*dx,2));
                end
                [actual,info] = patworks.metrics.spectralDistance(X,Y,Method="mahalanobis", ...
                    Calibration=calibration,Regularization=ridge);
                t.verifyEqual(actual,want,AbsTol=1e-13);
                t.verifyEqual(info.CalibrationRank,2);
                t.verifyEqual(info.CalibrationRows,5);
                alone = patworks.metrics.spectralDistance(X(2,:),Y,Method="mahalanobis", ...
                    Calibration=calibration,Regularization=ridge);
                t.verifyEqual(alone,actual(2,:),AbsTol=1e-14);
            end
        end

        function rankDeficientRidgeRetainsUnobservedBands(t)
            C = [-1 0 0;0 0 0;1 0 0];
            t.verifyError(@()patworks.metrics.spectralDistance(eye(3),zeros(1,3), ...
                Method="mahalanobis",Calibration=C),'patworks:metrics:DistanceCovariance');
            [dist,info] = patworks.metrics.spectralDistance(eye(3),zeros(1,3),Method="mahalanobis", ...
                Calibration=C,Regularization=.25);
            t.verifyEqual(dist,[1/sqrt(1.25);2;2],AbsTol=1e-14);
            t.verifyEqual(info.CalibrationRank,1);
            t.verifyError(@()patworks.metrics.spectralDistance(eye(3),zeros(1,3),Method="mahalanobis", ...
                Calibration=ones(4,3),Regularization=.25),'patworks:metrics:DistanceCovariance');
        end

        function finiteScaleRemainsMeaningfulAcrossMagnitudeRanges(t)
            for a = [1e-250,realmax]
                t.verifyEqual(patworks.metrics.spectralDistance(a,-a,Method="mahalanobis", ...
                    Calibration=[-a;0;a]),2,AbsTol=1e-14);
            end
            calibration = [1e300 -1e-100;1e300 0;1e300 1e-100];
            d = patworks.metrics.spectralDistance([1e300 1e-100],[1e300 0],Method="mahalanobis", ...
                Calibration=calibration,Regularization=.25);
            t.verifyEqual(d,1/sqrt(1.25),AbsTol=1e-14);
        end

        function rejectWrongWidthAndUndefinedCalibration(t)
            t.verifyError(@()patworks.metrics.spectralDistance([1 2],1),'patworks:metrics:DistanceWidth');
            t.verifyError(@()patworks.metrics.spectralDistance(1,2,Method="mahalanobis"), ...
                'patworks:metrics:DistanceCalibration');
            t.verifyError(@()patworks.metrics.spectralDistance(1,2,Method="cosine",Calibration=[0;1]), ...
                'patworks:metrics:DistanceOptions');
        end
    end
end
