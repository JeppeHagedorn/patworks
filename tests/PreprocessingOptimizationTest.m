classdef PreprocessingOptimizationTest < matlab.unittest.TestCase
    %PreprocessingOptimizationTest - Preserve validation between fast steps
    properties (TestParameter)
        entryPoint = struct('fit',@(step,X) step.fit(X), ...
            'transform',@(step,X) step.transform(X), ...
            'fitTransform',@(step,X) step.fitTransform(X))
        invalid = struct( ...
            'nan',struct('X',[NaN 2 3],'ID','MATLAB:validators:mustBeFinite'), ...
            'inf',struct('X',[1 Inf 3],'ID','MATLAB:validators:mustBeFinite'), ...
            'complex',struct('X',[1 2+1i 3],'ID','MATLAB:validators:mustBeReal'), ...
            'empty',struct('X',[],'ID','MATLAB:validators:mustBeNonempty'), ...
            'sparse',struct('X',sparse([1 2 3]),'ID','patworks:arguments:InvalidMatrix'), ...
            'dimensions',struct('X',ones(2,2,2),'ID','patworks:arguments:InvalidMatrix'), ...
            'nanDimensions',struct('X',NaN(2,2,2),'ID','MATLAB:validators:mustBeFinite'))
        scalerSettings = struct( ...
            'both',struct('WithMean',true,'WithStd',true), ...
            'center',struct('WithMean',true,'WithStd',false), ...
            'scale',struct('WithMean',false,'WithStd',true), ...
            'identity',struct('WithMean',false,'WithStd',false))
        emscWeights = struct('unit',"unit",'positive',"positive", ...
            'signed',"signed",'zeroIntervals',"zeroIntervals")
    end
    methods (TestClassSetup)
        function addSource(testCase)
            root=fileparts(fileparts(mfilename('fullpath')));
            testCase.applyFixture(matlab.unittest.fixtures.PathFixture(root));
        end
    end
    methods (Test)
        function allEntryPointsRejectInvalidOriginalInput(testCase,entryPoint,invalid)
            template=patworks.preprocessing.SNV();
            fitted=template.fit([1 2 3;2 4 7]);
            testCase.verifyError(@() entryPoint(fitted,invalid.X),invalid.ID);
        end
        function fittingRejectsNonfiniteIntermediateSpectra(testCase)
            old=warning('off','patworks:preprocessing:FlatSpectrum');
            testCase.addTeardown(@() warning(old));
            pipeline=patworks.Pipeline({patworks.preprocessing.SNV(), ...
                patworks.preprocessing.StandardScaler()});
            testCase.verifyError(@() pipeline.fitTransform([1 1 1;2 4 7]), ...
                'MATLAB:validators:mustBeFinite');
        end
        function transformingRejectsNonfiniteIntermediateSpectra(testCase)
            old=warning('off','patworks:preprocessing:FlatSpectrum');
            testCase.addTeardown(@() warning(old));
            template=patworks.Pipeline({patworks.preprocessing.SNV(), ...
                patworks.preprocessing.StandardScaler()});
            fitted=template.fit([1 2 3;2 4 7;3 5 9]);
            testCase.verifyError(@() fitted.transform([1 1 1;2 4 7]), ...
                'MATLAB:validators:mustBeFinite');
        end
        function predictingRejectsNonfiniteIntermediateSpectra(testCase)
            old=warning('off','patworks:preprocessing:FlatSpectrum');
            testCase.addTeardown(@() warning(old));
            template=patworks.Pipeline({patworks.preprocessing.SNV(), ...
                patworks.regression.PLS(NumComponents=1)});
            fitted=template.fit([1 2 3;2 4 7;3 5 9;5 6 11],(1:4).');
            testCase.verifyError(@() fitted.predict([1 1 1;2 4 7]), ...
                'MATLAB:validators:mustBeFinite');
        end
        function snvRetainsPopulationNormalizationAndFlatConvention(testCase)
            old=warning('off','patworks:preprocessing:FlatSpectrum');
            testCase.addTeardown(@() warning(old));
            step=patworks.preprocessing.SNV();
            [actual,fitted]=step.fitTransform([1 2 3;4 4 4]);
            testCase.verifyEqual(actual(1,:),[-sqrt(1.5) 0 sqrt(1.5)],AbsTol=1e-14);
            testCase.verifyTrue(all(isnan(actual(2,:))));
            testCase.verifyTrue(fitted.IsFitted);
        end
        function scalerSettingsRetainMeansAndConstantFeatureBound(testCase,scalerSettings)
            coordinate=(-2:3).';
            X=[coordinate 2*ones(6,1) 1e12+coordinate*eps(1e12) coordinate.^2];
            template=patworks.preprocessing.StandardScaler( ...
                WithMean=scalerSettings.WithMean,WithStd=scalerSettings.WithStd);
            [actual,fitted]=template.fitTransform(X);
            expectedMean=scalerSettings.WithMean*mean(X,1);
            variance=var(X,1,1); mu=mean(X,1); n=size(X,1);
            constant=variance<=n.*eps.*variance+(n.*mu.*eps).^2;
            expectedScale=sqrt(variance); expectedScale(constant)=1;
            expectedScale=1+scalerSettings.WithStd*(expectedScale-1);
            expected=(X-expectedMean)./expectedScale;
            testCase.verifyEqual(fitted.Mean,expectedMean,AbsTol=1e-13);
            testCase.verifyEqual(fitted.Scale,expectedScale,AbsTol=1e-13);
            testCase.verifyEqual(actual,expected,AbsTol=1e-13);
            testCase.verifyEqual(fitted.Scale(2:3),[1 1],AbsTol=0);
        end
        function emscRetainsWeightedBaselineAndInterferenceRemoval(testCase,emscWeights)
            [calibration,test,reference,interference,weights]=emscData(emscWeights);
            template=patworks.preprocessing.EMSC( ...
                Reference=reference,Interferences=interference,Weights=weights,Order=2);
            fitted=template.fit(calibration);
            actual=fitted.transform(test);
            testCase.verifyEqual(actual,repmat(reference,size(test,1),1),AbsTol=2e-12);
            testCase.verifyEqual(fitted.FittedWeights,weights,AbsTol=0);
        end
        function emscWeightedStateSurvivesMatPersistence(testCase)
            [calibration,test,reference,interference,weights]=emscData("signed");
            template=patworks.preprocessing.EMSC( ...
                Reference=reference,Interferences=interference,Weights=weights,Order=2);
            fitted=template.fit(calibration);
            root=fileparts(fileparts(mfilename('fullpath')));
            folder=fullfile(root,'artifacts');
            [~,~]=mkdir(folder);
            file=[tempname(folder) '.mat'];
            testCase.addTeardown(@() delete(file));
            save(file,'fitted');
            restored=load(file,'fitted');
            testCase.verifyEqual(restored.fitted.transform(test), ...
                fitted.transform(test),AbsTol=0);
        end
    end
end

function [calibration,test,reference,interference,weights]=emscData(kind)
    axis=linspace(-1,1,121);
    reference=exp(-((axis+.3)/.12).^2)+.7*exp(-((axis-.4)/.2).^2);
    interference=exp(-((axis-.05)/.08).^2);
    slopes=[.8;1.2;.95;1.1];
    nuisance=[.1;.05;.2;-.1]+[.05;-.1;.08;.12].*axis+ ...
        [.03;.1;-.02;.04].*axis.^2;
    test=slopes.*reference+nuisance+[.2;.1;-.1;.3].*interference;
    calibration=test([1 2 4],:);
    weights=ones(size(axis));
    switch kind
        case "positive"
            weights=linspace(.3,1.3,numel(axis));
        case "signed"
            weights=linspace(.3,1.3,numel(axis)).*(-1).^(1:numel(axis));
        case "zeroIntervals"
            weights([1:8 55:59 118:121])=0;
    end
end
