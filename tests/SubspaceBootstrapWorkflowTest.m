classdef SubspaceBootstrapWorkflowTest < matlab.unittest.TestCase
    %SubspaceBootstrapWorkflowTest - Check the subspace rotation, bootstrap, and SBC walkthrough
    properties
        Result
        Before
        After
        Sentinel
    end
    methods (TestClassSetup)
        function runWalkthrough(testCase)
            root=fileparts(fileparts(mfilename('fullpath')));
            testCase.applyFixture(matlab.unittest.fixtures.PathFixture(root));
            testCase.applyFixture(matlab.unittest.fixtures.PathFixture(fullfile(root,'examples')));
            testCase.Sentinel=figure('Visible','off','Name','Existing caller figure');
            testCase.addTeardown(@()close(testCase.Sentinel));
            testCase.Before=captureState();
            testCase.Result=demoSubspaceAndBootstrap(Visible="off",NumBootstraps=50,PauseBetweenSteps=false);
            testCase.After=captureState();
            testCase.addTeardown(@()close(testCase.Result.Figures));
        end
    end
    methods (Test,TestTags={'Graphics','Integration'})
        function callerStateAndExistingFiguresArePreserved(testCase)
            testCase.verifyEqual(testCase.After,testCase.Before);
            testCase.verifyTrue(isgraphics(testCase.Sentinel,'figure'));
            testCase.verifyEqual(testCase.Sentinel.Name,'Existing caller figure');
        end
        function observationsHaveExplicitIndependentRoles(testCase)
            metrics=testCase.Result.Metrics;
            testCase.verifyEqual(testCase.Result.Status,"passed");
            testCase.verifyEqual(metrics.Data.RoleLabels, ...
                ["noise calibration","supervised calibration","base-domain test", ...
                "transfer correction calibration","shifted-domain test"]);
            testCase.verifyEqual(metrics.Data.RoleRows,[96 48 24 24 24]);
            testCase.verifyFalse(metrics.Data.FinalTestUsedForFit);
            testCase.verifyFalse(metrics.VendorDependencyUsed);
            testCase.verifyTrue(isequal(metrics.NJobsRequested,1) || isequal(string(metrics.NJobsRequested),"auto"));
            testCase.verifyEqual(metrics.Regression.CVRows,48);
            testCase.verifyEqual(metrics.Regression.CVFolds,4);
        end
        function orthogonalRotationPreservesReconstructionAndFullT2(testCase)
            geometry=testCase.Result.Metrics.Geometry;
            testCase.verifyLessThan(geometry.RotationOrthogonalityError,1e-10);
            testCase.verifyLessThan(geometry.RotationReconstructionRelativeError,1e-10);
            testCase.verifyLessThan(geometry.RotationT2MaximumDifference,1e-9);
            testCase.verifyGreaterThan(geometry.SparseNonzeroLoadings,0);
            testCase.verifyLessThanOrEqual(geometry.SparseMaximumL1,3+1e-8);
            testCase.verifyTrue(all(isfinite(geometry.HeldoutReconstructionRMSE)));
        end
        function bootstrapReportsPointwiseAndDescriptiveQuantities(testCase)
            bootstrap=testCase.Result.Metrics.Bootstrap;
            testCase.verifyEqual(bootstrap.PCAMethod,"bca");
            testCase.verifyEqual(bootstrap.PLSMethod,"bca");
            testCase.verifyEqual(bootstrap.NumBootstraps,50);
            testCase.verifyEqual(bootstrap.PCAValid+bootstrap.PCAFailed,50);
            testCase.verifyEqual(bootstrap.PLSValid+bootstrap.PLSFailed,50);
            testCase.verifyEqual(bootstrap.PooledScoresMethod,"pooled-percentile");
            testCase.verifyGreaterThan(bootstrap.MinimumScoreAppearances,0);
            testCase.verifyGreaterThan(bootstrap.FiniteLoadingIntervals,0);
            testCase.verifyGreaterThan(bootstrap.FiniteRegressionIntervals,0);
            testCase.verifyGreaterThan(bootstrap.SimultaneousCriticalValue,0);
            testCase.verifyTrue(isfinite(bootstrap.OOBRMSE));
            testCase.verifyGreaterThanOrEqual(bootstrap.QueryJaBCoverage,0.5);
            testCase.verifyTrue(ismember(string(bootstrap.PCAExecution),["serial","parallel"]));
            testCase.verifyTrue(ismember(string(bootstrap.PLSExecution),["serial","parallel"]));
        end
        function dedicatedBootstrapWorkflowsDemoCoversSupTBlockWildAndJaB(testCase)
            before=captureState();
            wf=demoBootstrapWorkflows(Visible="off",NumBootstraps=50,NJobs=1,PauseBetweenSteps=false);
            testCase.addTeardown(@()close(wf.Figures));
            after=captureState();
            testCase.verifyEqual(after,before);
            testCase.verifyEqual(wf.Status,"passed");
            testCase.verifySize(wf.Figures,[1 5]);
            testCase.verifyTrue(all(isgraphics(wf.Figures,'figure')));
            m=wf.Metrics;
            testCase.verifyEqual(m.CaseValid,50);
            testCase.verifyEqual(m.BlockValid,50);
            testCase.verifyEqual(m.WildValid,50);
            testCase.verifyEqual(m.WildGroups,14);
            testCase.verifyGreaterThan(m.SimultaneousCriticalValue,1.9);
            testCase.verifyLessThanOrEqual(m.SimultaneousNoiseExclusions,m.PointwiseNoiseExclusions);
            testCase.verifyGreaterThan(m.JaBCoverage,0.7);
            testCase.verifyTrue(m.FullModelFitted);
        end
        function physicalCalibrationAndPredictionCorrectionAreVerifiable(testCase)
            regression=testCase.Result.Metrics.Regression;
            expected=(regression.ShiftedRawPrediction-regression.CorrectionIntercept) ...
                ./regression.CorrectionSlope;
            testCase.verifyEqual(regression.SBCUnitResponse,1,AbsTol=1e-11);
            testCase.verifyEqual(regression.ShiftedCorrectedPrediction,expected,AbsTol=1e-12);
            testCase.verifyEqual(regression.BaseCoefficientChange,0,AbsTol=1e-14);
            testCase.verifyGreaterThan(regression.CorrectionSlope,0);
            testCase.verifyTrue(all(isfinite(regression.HeldoutRMSE)));
            testCase.verifyTrue(regression.DetectionLimits.Defined);
            testCase.verifyLessThanOrEqual(regression.DetectionLimits.LODMin,regression.DetectionLimits.LODMax);
            testCase.verifyEqual(regression.DetectionLimits.SpectralVarianceSource,"value");
            testCase.verifyEqual(regression.DetectionLimits.ResponseVarianceSource,"cv");
        end
        function figuresUseTheLocalPATworksPalette(testCase)
            figures=testCase.Result.Figures;
            testCase.verifySize(figures,[1 9]);
            testCase.verifyTrue(all(isgraphics(figures,'figure')));
            for index=1:numel(figures)
                testCase.verifyEqual(get(figures(index),'DefaultAxesColorOrder'), ...
                    patworks.plotting.internal.colorMap('tab10'),AbsTol=1e-14);
                testCase.verifyEqual(get(figures(index),'Colormap'), ...
                    patworks.plotting.internal.colorMap('viridis'),AbsTol=1e-14);
                testCase.verifyEqual(get(figures(index),'Color'),[1 1 1],AbsTol=1e-14);
            end
        end
    end
end
function state=captureState()
    stream=RandStream.getGlobalStream();
    state=struct('Path',path,'Folder',pwd,'Rng',rng, ...
        'Stream',stream,'StreamState',stream.State, ...
        'DefaultAxesColorOrder',get(groot,'DefaultAxesColorOrder'), ...
        'DefaultFigureColormap',get(groot,'DefaultFigureColormap'));
end
