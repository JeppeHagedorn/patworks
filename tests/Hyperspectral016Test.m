classdef Hyperspectral016Test < matlab.unittest.TestCase
    methods (Test)
        function streamingInvariantToChunkBoundaries(t)
            cube=reshape(sin((1:120)*.7)+cos((1:120)*.13),[8 5 3]);
            m=patworks.detection.StreamingRX(NumProjections=2,WarmupLines=2);
            [full,a]=m.score(cube); [top,b]=m.score(cube(1:3,:,:)); [bottom,b]=b.score(cube(4:end,:,:));
            t.verifyEqual([top;bottom],full,AbsTol=1e-12);
            t.verifyEqual(a.LinesSeen,b.LinesSeen); t.verifyTrue(all(isnan(full(1:2,:)),'all'));
            t.verifyTrue(all(isfinite(full(3:end,:)),'all'));
        end
        function singlePixelAnomalyOutranksBackground(t)
            cube=ones(8,12,3); cube(8,4,2)=12;
            m=patworks.detection.StreamingRX(NumProjections=3,WarmupLines=3);
            map=m.score(cube); t.verifyGreaterThan(map(8,4),max(map(8,[1:3 5:12])));
        end
        function gatedBackgroundPreservesPersistentMaterial(t)
            x=ones(10,8,3); x(4:end,3:4,2)=3;
            m=patworks.detection.StreamingRX(NumProjections=3,WarmupLines=2,UpdateLimit=5);
            [scores,state]=m.score(x);
            t.verifyEqual(scores(end,3),scores(4,3),RelTol=1e-10);
            t.verifyEqual(state.Mean,[1 1 1],AbsTol=1e-10);
        end
        function purePixelsRecoveredAndMixturesReconstructed(t)
            x=[1 0 0;0 1 0;0 0 1;.2 .3 .5;.1 .7 .2;0 .4 .6]; cube=reshape(x,[2 3 3]);
            u=patworks.detection.unmixSuccessiveProjection(cube,3);
            t.verifyEqual(sort(u.PixelIndices(:)),(1:3)');
            c=reshape(u.Abundances,[],3);
            t.verifyEqual(c*u.Endmembers,x,AbsTol=1e-7);
            t.verifyEqual(sum(c,2),ones(6,1),AbsTol=1e-9);
            t.verifyGreaterThanOrEqual(min(c,[],'all'),-1e-10);
        end
        function maskAndDegenerateEndmembers(t)
            x=[1 0;0 1;.4 .6;10 10]; mask=logical([1 1;1 0]);
            u=patworks.detection.unmixSuccessiveProjection(reshape(x,[2 2 2]),2,Mask=mask);
            t.verifyTrue(all(isnan(u.Abundances(2,2,:)),'all'));
            t.verifyError(@()patworks.detection.unmixSuccessiveProjection(ones(2,3,4),2), ...
                'patworks:detection:Rank');
        end
        function commonSpectralBaselinePreservesTwoMaterialFractions(t)
            spectra=[101 100;100 101;100.25 100.75;100.8 100.2];
            result=patworks.detection.unmixSuccessiveProjection(reshape(spectra,[2 2 2]),2);
            fractions=reshape(result.Abundances,4,2);
            t.verifyEqual(fractions*result.Endmembers,spectra,AbsTol=1e-9);
            t.verifyTrue(result.Converged);
        end
        function calibratedTileMatchesExistingScorer(t)
            n=(1:60)'; x=2+.1*sin(n*(1:6))+.05*cos(n*(1:6)/3);
            library=[1 2 4 2 1 1]; cube=reshape(x,[6 10 6]); mask=true(6,10); mask(2:3,:)=false;
            model=patworks.detection.iterativeTargetDetection(cube,library);
            expected=patworks.detection.applyTargetDetection(model,cube,Mask=mask);
            a=patworks.detection.scoreTargetTiles(model,cube,Mask=mask,TileHeight=2);
            t.verifyEqual(a.PixelClass,reshape(expected.PixelClass,6,10));
            t.verifyEqual(a.QResiduals,reshape(expected.QResiduals,6,10),AbsTol=1e-8);
        end
        function generatedImageHasIndependentScoringAndFiniteMaps(t)
            original=path; t.addTeardown(@()path(original));
            addpath(fullfile(fileparts(fileparts(mfilename('fullpath'))),'examples'));
            d=demoFastHyperspectral(Visible="off",PauseBetweenSteps=false); t.addTeardown(@()close(d.Figures));
            t.verifyEqual(d.Metrics.TileDisagreements,0);
            t.verifyGreaterThan(d.Metrics.LinesPerSecond,0);
            t.verifyGreaterThan(d.Metrics.UnknownRecall,.7);
            t.verifyLessThan(d.Metrics.BackgroundFalsePositiveRate,.05);
        end
    end
end
