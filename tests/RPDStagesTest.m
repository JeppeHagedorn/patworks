classdef RPDStagesTest < matlab.unittest.TestCase
    methods (TestClassSetup)
        function checkout(testCase)
            root = fileparts(fileparts(mfilename('fullpath')));
            testCase.applyFixture(matlab.unittest.fixtures.PathFixture(root));
            testCase.applyFixture(matlab.unittest.fixtures.PathFixture(fullfile(root,'examples')));
        end
    end

    methods (Test)
        function sampleSDUsesNMinusOneWhileRMSEUsesN(testCase)
            y = [1;2;3];
            p = y+1;
            % Sum of squared deviations = 2. Sum of squared errors = 3.
            % SD = sqrt(2/2). RMSE = sqrt(3/3).
            [r,d] = patworks.metrics.evaluate(y,p,Metric="RPDP");
            testCase.verifyEqual(d.ReferenceSD,1,AbsTol=1e-14);
            testCase.verifyEqual(d.PredictionError,1,AbsTol=1e-14);
            testCase.verifyEqual(r,1,AbsTol=1e-14);
            testCase.verifyEqual(d.Label,"RPDP");
            testCase.verifyEqual(patworks.metrics.evaluate(y,p,Metric="RPDC"),r);
            testCase.verifyEqual(patworks.metrics.evaluate(y,p,Metric="RPDCV"),r);
        end

        function calibrationAndExternalUseTheirOwnReferenceSpread(testCase)
            y = [1;2;3;NaN;99];
            p = [2;3;4;1;NaN];
            a = patworks.report.internal.metricsRow("calibration","RMSEC",y,p);
            b = patworks.report.internal.metricsRow("cross-validation","RMSECV",y,y+2);
            c = patworks.report.internal.metricsRow("test","RMSEP",10*y,10*y+1);
            testCase.verifyEqual([a.RPDLabel b.RPDLabel c.RPDLabel],["RPDC","RPDCV","RPDP"]);
            testCase.verifyEqual(a.N,3);
            testCase.verifyEqual(a.RPD,1,AbsTol=1e-13);
            testCase.verifyEqual(b.RPD,std([1;2;3;99])/2,RelTol=1e-13);
            testCase.verifyEqual(c.RPD,10*std([1;2;3;99]),RelTol=1e-13);
        end

        function repeatedPartialCVUsesThePooledPairs(testCase)
            k=(1:30)';
            X=[sin(k),cos(k/2),k/30];
            y=10+X*[1;2;-1]+0.1*sin(k/2);
            template=patworks.regression.PLS(NumComponents=2);
            fitted=fit(template,X,y);
            % Two partial tests. Rows 3 and 4 occur twice, most rows never occur.
            splits(1)=struct('TrainIndices',(5:30)','TestIndices',(1:4)');
            splits(2)=struct('TrainIndices',[1;2;(10:30)'],'TestIndices',(3:9)');
            cv=patworks.modelSelection.crossValidate(template,X,y,Splits=splits,Scoring="RPDCV",NJobs=1);
            yTest=0.1*y(11:15);
            s=patworks.diagnostics.summarizeWorkflow(fitted,X,y,CrossValidation=cv, ...
                XTest=X(11:15,:),YTest=yTest);
            a=s.Performance.Calibration;
            b=s.Performance.CrossValidation;
            c=s.Performance.ExternalTest;
            testCase.verifyEqual([a.RPDLabel b.RPDLabel c.RPDLabel],["RPDC" "RPDCV" "RPDP"]);
            testCase.verifyEqual(b.NumSamples,11);
            testCase.verifyEqual(b.ReferenceSD,std(y([1:4 3:9])),RelTol=1e-12);
            testCase.verifyEqual(b.RPD,cv.PooledScore,RelTol=1e-12);
            testCase.verifyEqual(b.RPD,std(cv.PooledTruth)/sqrt(mean((cv.PooledTruth-cv.PooledPredictions).^2)),RelTol=1e-12);
            testCase.verifyEqual(a.RPD,std(y)/a.RMSE,RelTol=1e-12);
            testCase.verifyEqual(c.RPD,std(yTest)/c.RMSE,RelTol=1e-12);
        end

        function partialReportCountsPredictionsAndDistinctSamples(testCase)
            data = patworks.datasets.load("beer");
            cal = data.role("calibration");
            idx = [1;2;1;3];
            cv = struct('PooledTruth',cal.Y(idx,:),'PooledPredictions', ...
                cal.Y(idx,:)+[1;2;2;3],'PooledSampleIndices',idx,'OutOfFoldPredictions',[]);
            fitted = fit(patworks.regression.PLS(NumComponents=2),cal);
            report = patworks.report.calibration(fitted,cal,data.role("test"), ...
                Sections="summary",CrossValidation=cv);
            result = report.toStruct();
            card = result.Sections{1}.Metrics{1}.Values;
            testCase.verifyEqual(card.RMSECV,sqrt(18/4),RelTol=1e-12);
            testCase.verifyEqual(card.RPDCV,std(cv.PooledTruth)/sqrt(18/4),RelTol=1e-12);
            testCase.verifyTrue(all(isfield(card,{'RPDC','RPDP'})));
            testCase.verifySubstring(string(result.Provenance.CrossValidation),"4 pooled prediction pairs for 3 distinct");
            cv.PooledTruth(1) = cv.PooledTruth(1)+1;
            testCase.verifyError(@() patworks.report.calibration(fitted,cal,[], ...
                Sections="summary",CrossValidation=cv),'patworks:report:CrossValidation');
        end

        function noCVOrTestRatioIsInvented(testCase)
            i=(1:25)';
            X=[sin(i),cos(i),i/25];
            y=X*[1;2;3]+0.01*cos(i/3);
            fitted=fit(patworks.regression.PLS(NumComponents=2),X,y);
            s=patworks.diagnostics.summarizeWorkflow(fitted,X,y);
            testCase.verifyEqual(s.Performance.Calibration.RPDLabel,"RPDC");
            testCase.verifyEmpty(fieldnames(s.Performance.CrossValidation));
            testCase.verifyEmpty(fieldnames(s.Performance.ExternalTest));
        end

        function missingPairsAreRemovedPerResponseBeforeComputingBothTerms(testCase)
            y=[1 NaN;2 20;3 30;99 40];
            p=[2 5;3 21;4 31;NaN 41];
            r=patworks.metrics.regressionStatistics(y,p);
            testCase.verifyEqual(r.Summary.N,[3;3]);
            testCase.verifyEqual(r.Summary.RPD,[1;10],AbsTol=1e-12);
            testCase.verifyEqual(r.Summary.ReferenceSD,[1;10],AbsTol=1e-12);
        end

        function demoLabelsAndNumbersUseTheSameOrderedCohorts(testCase)
            y=(1:5)';
            s=demoSupport.calibrationPerformance(y,y+1,y+2,10*y,10*y+1,CreateFigure=false);
            testCase.verifyEqual(s.Summary.RPDLabel,["RPDC";"RPDCV";"RPDP"]);
            testCase.verifyEqual(s.Summary.RPD,std(y)*[1;0.5;10],AbsTol=1e-12);
        end

        function roundingLevelErrorReportsInfiniteRPD(testCase)
            % RMSE below 1e-12*max|ref| is shown as 0; RPD must then be Inf,
            % not SD over rounding noise (NaN for constant references).
            y = [1;2;3];
            a = patworks.report.internal.metricsRow("calibration","RMSEC",y,y+[2^-50;-2^-50;0]);
            testCase.verifyEqual(a.RMSE,0);
            testCase.verifyEqual(a.RPD,Inf);
            b = patworks.report.internal.metricsRow("calibration","RMSEC",[2;2;2],[2;2;2]);
            testCase.verifyTrue(isnan(b.RPD));
            c = patworks.report.internal.metricsRow("calibration","RMSEC",y,y+1);
            testCase.verifyEqual(c.RPD,1,AbsTol=1e-13);
        end

        function searchLabelsNameTheRPDDenominator(testCase)
            results = table([2;3],["passed";"passed"],{struct();struct()}, ...
                'VariableNames',{'MeanScore','Status','Parameters'});
            search = struct('Results',results,'BestIndex',2,'Scoring',"rpd");
            for metric = ["rpd" "rpdcv" "RPDCV" "rpdc" "rpdp"]
                search.Scoring = metric;
                s = patworks.plot.internal.dScoring(search,"%");
                testCase.verifyEqual(s.Name,"RPDCV (SD/RMSE)",metric);
                testCase.verifyEqual(s.Label,"RPDCV (SD/RMSE)",metric);
                testCase.verifyEqual(s.Direction,"maximize",metric);
            end
            search.Scoring = "rpdsep";
            s = patworks.plot.internal.dScoring(search,"%");
            testCase.verifyEqual(s.Label,"RPDCV (SD/SEP)");
        end

        function exactOutOfFoldFitCannotBeRankedByRPD(testCase)
            % Each held-out row has an identical twin in training, so 1-NN
            % predicts it exactly: RPD is Inf and cannot be ranked.
            X = [(1:4)';(1:4)'];
            y = 10*X;
            folds = [1;1;2;2;3;3;3;3];
            template = patworks.regression.KNN(NumNeighbors=1);
            testCase.verifyEqual(patworks.metrics.evaluate(y,y,Metric="rpd"),Inf);
            for aggregation = ["pooled" "mean-fold"]
                try
                    patworks.modelSelection.crossValidate(template,X,y,FoldIDs=folds, ...
                        Scoring="rpd",Aggregation=aggregation,NJobs=1);
                    testCase.verifyFail("An infinite RPD was accepted (" + aggregation + ").");
                catch problem
                    testCase.verifyEqual(string(problem.identifier),"patworks:modelSelection:InvalidScore");
                    testCase.verifySubstring(string(problem.message),"zero error");
                end
            end
            cv = patworks.modelSelection.crossValidate(template,X,y,FoldIDs=folds,Scoring="rmse",NJobs=1);
            testCase.verifyEqual(cv.Score,0);
        end
    end
end
