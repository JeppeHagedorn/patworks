classdef RawSpectrumExportTest < matlab.unittest.TestCase
    properties (Access=private)
        Folder
    end

    methods (TestMethodSetup)
        function prepare(testCase)
            root = fileparts(fileparts(mfilename('fullpath')));
            testCase.applyFixture(matlab.unittest.fixtures.PathFixture(root));
            scratch = testCase.applyFixture(matlab.unittest.fixtures.TemporaryFolderFixture);
            testCase.Folder = fullfile(string(scratch.Folder),"NewExport");
        end
    end

    methods (Test,TestTags={'Unit','Native','IO'})
        function orthogonalAndInPlaneAnomaliesRemainDistinct(testCase)
            [x,m] = examplePCA();
            query = [0 0 0;10 0 0;0 0 5;10 0 5];
            info = patworks.io.exportBundle(m,testCase.Folder,query,CalibrationX=x);
            testCase.verifyEqual(info.Domain.CalibrationRows,8);
            rows = readlines(fullfile(testCase.Folder,"reference.tsv"),EmptyLineRule="skip");
            values = str2double(split(rows(5:end),char(9)));
            testCase.verifyEqual(values(:,4:5),transform(m,query),AbsTol=1e-12);
            testCase.verifyEqual(values(:,6),[0;35;0;35],AbsTol=1e-12);
            testCase.verifyEqual(values(:,7),[0;0;25;25],AbsTol=1e-12);
            testCase.verifyEqual(values(:,8),1/8+[0;5;0;5],AbsTol=1e-12);
            testCase.verifyEqual(values(:,end-3:end),[0 0 0 0;1 0 1 1;0 1 0 1;1 1 1 1]);
        end

        function changingProbesNeverChangesLimitsOrSource(testCase)
            [x,m] = examplePCA();
            a = patworks.io.exportBundle(m,testCase.Folder,[1 0 0],CalibrationX=x,Confidence=.9);
            other = testCase.Folder+"2";
            b = patworks.io.exportBundle(m,other,[0 0 1000],CalibrationX=x,Confidence=.9);
            testCase.verifyEqual(a.Domain,b.Domain);
            testCase.verifyEqual(a.Domain.Confidence,.9);
            testCase.verifyEqual(fileread(fullfile(testCase.Folder,"Calibration.py")), ...
                fileread(fullfile(other,"Calibration.py")));
        end

        function trainingRowsAndOrderMustAgreeWithTheFit(testCase)
            [x,m] = examplePCA();
            testCase.verifyError(@() patworks.io.exportBundle(m,testCase.Folder,x(1,:), ...
                CalibrationX=x(2:end,:)),'patworks:io:ExportCalibration');
            testCase.verifyError(@() patworks.io.exportBundle(m,testCase.Folder,x(1,:), ...
                CalibrationX=flipud(x)),'patworks:diagnostics:InfluenceCalibrationOnly');
            testCase.verifyFalse(isfolder(testCase.Folder));
        end

        function rawWidthSurvivesScatterDerivativeAndSelection(testCase)
            i = (1:30)';
            x = 2+sin(i*(1:31)/150)+cos((1:31)/5);
            meta = struct('XAxis',900:930,'XAxisUnits',"nm");
            p = patworks.Pipeline({patworks.io.FeatureSchema(Alignment="reorder"), ...
                patworks.preprocessing.MSC(), ...
                patworks.preprocessing.SavGol(Window=7,PolyOrder=2,Derivative=1,PaddingMode="interp"), ...
                patworks.preprocessing.RangeSelector(Ranges=[900 909;920 930]), ...
                patworks.regression.PLS(NumComponents=2,Scale=true)});
            m = fit(p,x,i,Metadata=meta);
            probes = x(1:3,:)+.01;
            info = patworks.io.exportBundle(m,testCase.Folder,probes,Metadata=meta, ...
                CalibrationX=x,CalibrationMetadata=meta);
            testCase.verifyEqual(info.NumFeaturesIn,31);
            testCase.verifyEqual(info.NumOutputs,1);
            testCase.verifyEqual(info.Domain.Components,2);
            testCase.verifyEqual(info.Domain.CalibrationRows,30);
            testCase.verifyEqual([info.Checks.Rejection],["","FeatureUnits",""]);
            testCase.verifySubstring(fileread(fullfile(testCase.Folder,"Calibration.py")), ...
                'def assess(row, metadata)');
            testCase.verifySubstring(fileread(fullfile(testCase.Folder,"Calibration.java")), ...
                'Assessment assess(double[] row, Metadata metadata)');
            testCase.verifySubstring(fileread(fullfile(testCase.Folder,"README.md")),'near_limit');
        end

        function diagnosticsAreExplicitAndNeedALatentModel(testCase)
            [x,m] = examplePCA();
            file = testCase.Folder+".py";
            info = patworks.io.exportModel(m,file);
            testCase.verifyEmpty(info.Domain);
            testCase.verifyFalse(contains(fileread(file),"def assess("));
            mlr = fit(patworks.regression.MLR(),x,x(:,1));
            testCase.verifyError(@() patworks.io.exportModel(mlr,testCase.Folder+".java", ...
                CalibrationX=x),'patworks:io:ExportDomain');
            testCase.verifyFalse(isfile(testCase.Folder+".java"));
        end

        function filteringAcrossSamplesCannotRunOnOneSpectrum(testCase)
            [x,~] = examplePCA();
            f = fit(patworks.preprocessing.SavGol(Dimension=1),x);
            file = testCase.Folder+".py";
            testCase.verifyError(@() patworks.io.exportModel(f,file),'patworks:io:UnsupportedExport');
            testCase.verifyFalse(isfile(file));
        end

        function chainedOperationsRequireOnlyTheOriginalWidth(testCase)
            i = (1:21)';
            x = 1.1 + sin(i*(1:17)/5) + cos(i/4);
            p = patworks.Pipeline({patworks.preprocessing.MedianFilter(NJobs=1), ...
                patworks.preprocessing.LinearBaseline(),patworks.preprocessing.RangeNormalizer(UseMin=true), ...
                patworks.preprocessing.IndexSelector(Features=[1 3 4 7 11 15]), ...
                patworks.regression.PLS(NumComponents=2)});
            m = fit(p,x,i);
            info = patworks.io.exportBundle(m,testCase.Folder,x(1:3,:));
            testCase.verifyEqual(info.NumFeaturesIn,17);
            rows = readlines(fullfile(testCase.Folder,"reference.tsv"),EmptyLineRule="skip");
            values = str2double(split(rows(5:end),char(9)));
            testCase.verifyEqual(values(:,1:17),x(1:3,:),AbsTol=1e-14);
            testCase.verifyEqual(values(:,18),predict(m,x(1:3,:)),AbsTol=1e-12);
        end

        function linearAndNonlinearSvmDiscloseDifferentParameters(testCase)
            i = (1:20)';
            x = [sin(i/7),cos(i/4),i/20];
            a = fit(patworks.regression.LSSVM(Kernel="linear"),x,i);
            b = fit(patworks.regression.LSSVM(Kernel="rbf"),x,i);
            first = patworks.io.exportModel(a,testCase.Folder+".py");
            % Training rows leave MATLAB only with an explicit opt-in.
            testCase.verifyError(@() patworks.io.exportModel(b,testCase.Folder+".java"), ...
                'patworks:io:TrainingDataExport');
            testCase.verifyFalse(isfile(testCase.Folder+".java"));
            second = patworks.io.exportModel(b,testCase.Folder+".java",AllowTrainingData=true);
            testCase.verifyFalse(first.SVM.ContainsFittedSpectra);
            testCase.verifyTrue(second.SVM.ContainsFittedSpectra);
            testCase.verifyEqual(second.SVM.DataIncluded,"all standardized training spectra");
        end

        function classDecisionAndLabelOrderAreExplicit(testCase)
            i = (1:24)';
            x = [sin(i),cos(i/2),i/3];
            y = repelem(["alpha";"beta";"gamma"],8);
            model = fit(patworks.classification.SVMDA(Kernel="rbf",NJobs=1),x,y);
            testCase.verifyError(@() patworks.io.exportBundle(model,testCase.Folder,x(1:3,:)), ...
                'patworks:io:TrainingDataExport');
            testCase.verifyFalse(isfolder(testCase.Folder));
            info = patworks.io.exportBundle(model,testCase.Folder,x(1:3,:),AllowTrainingData=true);
            testCase.verifyEqual(info.Operation,"decision");
            testCase.verifyEqual(info.SVM.Classes,reshape(string(model.Classes),1,[]));
            testCase.verifyEqual(info.NumOutputs,3);
            rows = readlines(fullfile(testCase.Folder,"reference.tsv"),EmptyLineRule="skip");
            values = str2double(split(rows(5:end),char(9)));
            testCase.verifyEqual(values(:,4:6),decisionFunction(model,x(1:3,:)),AbsTol=1e-12);
            testCase.verifySubstring(fileread(fullfile(testCase.Folder,"Calibration.java")),'String classify(');
        end

        function adaptiveLambdaCannotBecomeAFixedMatrix(testCase)
            i = (1:8)';
            x = 1+sin(i*(1:16)/30);
            m = fit(patworks.preprocessing.WhittakerFilter(Lambda="gcv",LambdaScope="spectrum",NJobs=1),x);
            file = testCase.Folder+".py";
            testCase.verifyError(@() patworks.io.exportModel(m,file),'patworks:io:UnsupportedExport');
            testCase.verifyFalse(isfile(file));
        end

        function singularBackgroundWeightsCannotSlipIntoDeployment(testCase)
            x = sin((1:12)'*(1:15)/5);
            b = fit(patworks.preprocessing.BackgroundFit(Background=x(1,:), ...
                Asymmetry=0,Order=1),x);
            file = testCase.Folder+".py";
            testCase.verifyError(@() patworks.io.exportModel(b,file),'patworks:io:UnsupportedExport');
            testCase.verifyFalse(isfile(file));
        end

        function stableBeadsMatchesAnIndependentDenseSolve(testCase)
            % One update at the narrow cutoff where the original system
            % loses precision. Directly assemble the dense high-pass matrix.
            i = (1:71)';
            y = 1+.08*cos(i/5)+exp(-((i-24)/4).^2);
            n = numel(y);
            delta = [1 -4 6 -4 1];
            smooth = [1 4 6 4 1]*tan(pi*.006)^4;
            A = toeplitz([delta(3:5)+smooth(3:5) zeros(1,n-3)]);
            C = toeplitz([smooth(3:5) zeros(1,n-3)]);
            H = eye(n)-C/A;
            D = [diff(eye(n));diff(eye(n),2)];
            weights = [4*ones(n-1,1);3.2*ones(n-2,1)];
            M = diag(.4*7/2./abs(y))+D.'*diag(weights./sqrt((D*y).^2+1e-6))*D;
            estimate = (H.'*H+M)\(H.'*H*y+ones(n,1));
            step = patworks.preprocessing.BEADS(Solver="pcg",FilterOrder=2, ...
                MaxIterations=1,Padding=0,Output="denoised");
            m = fit(step,y.');
            testCase.verifyEqual(transform(m,y.'),estimate.',AbsTol=1e-9);
            legacy = patworks.preprocessing.BEADS();
            testCase.verifyEqual(legacy.Solver,"original");
        end

        function unverifiedBeadsNeverWritesAFile(testCase)
            x = sin((1:12)'*(1:71)/5);
            b = fit(patworks.preprocessing.BEADS(),x);
            file = testCase.Folder+".py";
            testCase.verifyError(@() patworks.io.exportModel(b,file),'patworks:io:UnsupportedExport');
            testCase.verifyFalse(isfile(file));
        end

        function unresolvedComponentPathIsRejected(testCase)
            x = [(1:10)' zeros(10,2)];
            model = fit(patworks.decomposition.PCA(NumComponents=2),x);
            testCase.verifyError(@() patworks.io.exportModel(model,testCase.Folder+".py", ...
                CalibrationX=x),'patworks:io:ExportDomain');
        end
    end
end

function [x,m] = examplePCA()
    x = [3 0 0;-3 0 0;0 2 0;0 -2 0;0 0 .25;0 0 -.25;1 0 0;-1 0 0];
    m = fit(patworks.decomposition.PCA(NumComponents=2,Whiten=true),x);
end
