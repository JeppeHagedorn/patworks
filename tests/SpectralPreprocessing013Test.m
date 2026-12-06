classdef SpectralPreprocessing013Test < matlab.unittest.TestCase
    %SpectralPreprocessing013Test - Verify spike decisions and physical features
    methods (TestClassSetup)
        function source(t)
            t.applyFixture(matlab.unittest.fixtures.PathFixture(fileparts(fileparts(mfilename('fullpath')))));
        end
    end
    methods (Test)
        function spikeMaskAndOriginalWindowsAreReproducible(t)
            X = [1 1 1 8 1 1 1;2 2 -6 2 2 7 2];
            f = fit(patworks.preprocessing.HampelFilter(Window=5),X);
            [Z,d] = f.despike(X);
            t.verifyEqual(Z,[ones(1,7);2*ones(1,7)]);
            t.verifyEqual(d.Replaced,X~=Z);
            t.verifyEqual(d.LocalMedian(1,4),1);
            t.verifyEqual(d.RobustSigma(1,4),0);
            t.verifyEqual(f.transform(X(2,:)),Z(2,:));
        end

        function deviationFloorAndWindowEdges(t)
            X = [2 0 0 .25 0 0 2];
            f = fit(patworks.preprocessing.HampelFilter(Window=5,MinDeviation=.25),X);
            [Z,d] = f.despike(X);
            t.verifyEqual(Z,[0 0 0 .25 0 0 0]);
            t.verifyEqual(find(d.Replaced),[1 7]);
            t.verifyEqual(f.transform(zeros(1,7)),zeros(1,7));
            t.verifyError(@()patworks.preprocessing.HampelFilter(Window=4),'patworks:preprocessing:HampelWindow');
            t.verifyError(@()fit(patworks.preprocessing.HampelFilter(Window=9),X),'patworks:preprocessing:HampelWindow');
        end

        function medianAbsoluteDeviationUsesEachWindowMedian(t)
            X = [0 2 7 3 4];
            f = fit(patworks.preprocessing.HampelFilter(Window=5,Threshold=2),X);
            [Z,d] = f.despike(X);
            t.verifyEqual(d.LocalMedian(3),3);
            t.verifyEqual(d.RobustSigma(3),1.482602218505602,AbsTol=1e-14);
            t.verifyEqual(Z(3),3);
        end

        function trianglesWithLinearBaselineRecoverAreasAndPositions(t)
            [m,X,f] = bandsFixture();
            f = fit(f,X,Metadata=m);
            [features,d] = f.extract([X;2*X],Metadata=m);
            t.verifyEqual(features,[6 3 3;12 6 3],AbsTol=1e-12);
            t.verifyTrue(all(d.PeakDefined));
            t.verifyFalse(any(d.AtEdge));
            t.verifyEqual(f.transform(X,Metadata=m),features(1,:),AbsTol=1e-12);
            t.verifyEqual(f.getFeatureNamesOut(),["A_area","A_height","A_position"]);
            next = f.transformMetadata(m);
            t.verifyEqual(next.FeatureUnits,["AU*nm","AU","nm"]);
            t.verifyFalse(isfield(next,'XAxis'));
            t.verifyFalse(isfield(next,'XAxisUnits'));
        end

        function decreasingGridAndBandOrderAreIndependent(t)
            axis = [0 1 2 4 5 8 9];
            m = struct('XAxis',fliplr(axis),'XAxisUnits',"nm",'FeatureUnits',"AU");
            f = patworks.preprocessing.SpectralBandFeatures(Bands=[5 9;0 4], ...
                BandNames=["high","low"],Measures=["height","area"],BaselineCorrection=false);
            pipe = fit(patworks.Pipeline({f,patworks.io.FeatureSchema()}),fliplr(axis),Metadata=m);
            expected = [9 28 4 8];
            t.verifyEqual(pipe.transform(fliplr(axis),Metadata=m),expected,AbsTol=1e-12);
            t.verifyEqual(pipe.Steps{1}.OutputNames,["high_height","high_area","low_height","low_area"]);
        end

        function missingPositionsAndTiedPeaksAreVisible(t)
            m = struct('XAxis',0:5,'XAxisUnits',"nm");
            X = [0 2 2 0 0 0;0 2 0 2 0 0;ones(1,6);5 4 3 2 1 0];
            f = fit(patworks.preprocessing.SpectralBandFeatures(Bands=[0 5], ...
                BaselineCorrection=false,Measures="position"),X,Metadata=m);
            [p,d] = f.extract(X,Metadata=m);
            t.verifyEqual(p,[1.5;NaN;NaN;0]);
            t.verifyEqual(d.AtEdge,[false;false;false;true]);
            t.verifyError(@()f.transform(X,Metadata=m),'patworks:preprocessing:BandPeak');
            area = fit(patworks.preprocessing.SpectralBandFeatures(Bands=[0 5],Measures="area"),X,Metadata=m);
            y = area.transform(X,Metadata=m);
            t.verifyEqual(y(3),0);

            axis = linspace(1000,1100,77);
            m.XAxis = axis;
            baseline = 400+.23*axis;
            f = fit(patworks.preprocessing.SpectralBandFeatures(Bands=[1012.2 1072.3]),baseline,Metadata=m);
            [features,d] = f.extract(baseline,Metadata=m);
            t.verifyFalse(d.PeakDefined);
            t.verifyTrue(isnan(features(3)));
        end

        function bandEndpointsAreInterpolatedAndSupportIsChecked(t)
            x = [0 1.2 2 3.5 5 8];
            m = struct('XAxis',x,'XAxisUnits',"nm");
            f = fit(patworks.preprocessing.SpectralBandFeatures(Bands=[.3 4.5], ...
                BaselineCorrection=false,Measures="area"),x,Metadata=m);
            t.verifyEqual(f.transform(x,Metadata=m),(4.5^2-.3^2)/2,AbsTol=1e-12);
            bad = patworks.preprocessing.SpectralBandFeatures(Bands=[-1 4]);
            t.verifyError(@()fit(bad,x,Metadata=m),'patworks:preprocessing:BandSupport');
            m.XAxisUnits = "um";
            t.verifyError(@()f.transform(x,Metadata=m),'patworks:integration:FeatureUnits');
        end
    end
end

function [m,X,f] = bandsFixture()
    x = [0 1 1.6 2.2 3 4.4 5 7];
    X = 2+.3*x+3*max(0,1-abs(x-3)/2);
    m = struct('XAxis',x,'XAxisUnits',"nm",'FeatureUnits',"AU");
    f = patworks.preprocessing.SpectralBandFeatures(Bands=[1 5],BandNames="A");
end
