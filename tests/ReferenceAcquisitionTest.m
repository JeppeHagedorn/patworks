classdef ReferenceAcquisitionTest < matlab.unittest.TestCase
    methods (TestClassSetup)
        function project(test)
            test.applyFixture(matlab.unittest.fixtures.PathFixture(fileparts(fileparts(mfilename('fullpath')))));
        end
    end
    methods (Test)
        function reproducesPairedDistanceProducts(test)
            % For candidate one, the two products are 1*9 and 9*1.
            [rows,r]=patworks.modelSelection.nextReferenceSample( ...
                [0;10],[0;10],[1;5;8;0],[9;1;4;5]);
            test.verifyEqual(rows,3);
            test.verifyEqual(r.Ranking.PoolUnit,[3;1;2;4]);
            test.verifyEqual(r.Ranking.Score,[12;9;5;0]);
            test.verifyEqual(r.Ranking.LimitingCalibrationID,[2;1;1;1]);
            test.verifyEqual(r.Ranking.PredictorDistance.*r.Ranking.ResponseDistance,r.Ranking.Score);
        end

        function oneSpaceComparatorsChooseDifferentSamples(test)
            args={[0;10],[0;10],[1;5;8;0],[9;1;4;5]};
            test.verifyEqual(patworks.modelSelection.nextReferenceSample(args{:},Method="gsx"),2);
            test.verifyEqual(patworks.modelSelection.nextReferenceSample(args{:},Method="gsy"),4);
        end

        function selectionUsesAllScansOfASpecimen(test)
            [rows,r]=patworks.modelSelection.nextReferenceSample( ...
                [0;10;10],[0;10;10],[7;5;9],[3;1;5], ...
                CalibrationGroups=["low","high","high"],PoolGroups=categorical(["B","A","B"]));
            test.verifyEqual(rows,[1;3]);
            test.verifyEqual(r.SelectedID,"B");
            test.verifyEqual(r.Ranking.ScanCount,[2;1]);
            test.verifyEqual(r.Ranking.Predicted,[4;1]);
            test.verifyEqual(r.Ranking.Score,[12;5]);
            test.verifyEqual(r.Ranking.LimitingCalibrationID,["high";"low"]);
        end

        function equalScoresUseFirstPoolAppearance(test)
            [rows,r]=patworks.modelSelection.nextReferenceSample(2,10, ...
                [3;3;3],[10;10;10],CalibrationGroups=1,PoolGroups=[4;2;4]);
            test.verifyEqual(rows,[1;3]);
            test.verifyEqual(r.Ranking.SpecimenID,[4;2]);
            test.verifyEqual(r.TopTieCount,2);
        end

        function enforcesIdentityAndMeasuredReference(test)
            test.verifyError(@()patworks.modelSelection.nextReferenceSample( ...
                [0;1],[2;3],8,7,CalibrationGroups=[1;1],PoolGroups=2), ...
                'patworks:modelSelection:ReferenceConflict');
            test.verifyError(@()patworks.modelSelection.nextReferenceSample( ...
                [0;1],[2;3],8,7,CalibrationGroups=[1;2],PoolGroups=2), ...
                'patworks:modelSelection:ReferenceOverlap');
            test.verifyError(@()patworks.modelSelection.nextReferenceSample( ...
                0,2,8,7,PoolGroups=2),'patworks:modelSelection:ReferenceGroups');
            test.verifyError(@()patworks.modelSelection.nextReferenceSample( ...
                0,2,8,7,CalibrationGroups="1",PoolGroups=2),'patworks:modelSelection:ReferenceGroups');
        end

        function rejectsIncompatibleArrays(test)
            test.verifyError(@()patworks.modelSelection.nextReferenceSample([0 1],2,8,7), ...
                'patworks:modelSelection:ReferenceWidth');
            test.verifyError(@()patworks.modelSelection.nextReferenceSample(0,2,[3;8],7), ...
                'patworks:modelSelection:ReferenceResponse');
            test.verifyError(@()patworks.modelSelection.nextReferenceSample(0,2,3,NaN), ...
                'patworks:modelSelection:ReferenceResponse');
        end

        function calibratedPLSPredictionsSupportSuccessiveQueries(test)
            X=[0;1;2]; y=3*X+7; pool=[.25;4;6];
            model=patworks.regression.PLS(NumComponents=1,Scale=false);
            firstFit=model.fit(X,y);
            first=patworks.modelSelection.nextReferenceSample(X,y,pool,firstFit.predict(pool));
            test.verifyEqual(first,3);
            X=[X;pool(first)]; y=[y;25]; pool(first)=[];
            secondFit=model.fit(X,y);
            next=patworks.modelSelection.nextReferenceSample(X,y,pool,secondFit.predict(pool));
            test.verifyEqual(pool(next),4);
        end
    end
end
