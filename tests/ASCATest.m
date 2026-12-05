classdef ASCATest < matlab.unittest.TestCase
    methods (Test)
        function knownCrossedEffectsRecoverEverySpectrum(t)
            a=repelem([-1;1],4); b=repmat([-1;-1;1;1],2,1);
            replicate=repmat([-1;1],4,1);
            X=[3+a,7+2*b,6+3*a.*b,.5*replicate];
            design=table(a,b,'VariableNames',{'Instrument','Temperature'});
            r=patworks.doe.asca(X,design);
            t.verifyEqual(r.Summary.SumSquares,[8;32;72;2],AbsTol=1e-12);
            t.verifyEqual(r.Summary.DF,[1;1;1;4]);
            t.verifyEqual(r.Summary.NumComponents,ones(4,1));
            t.verifyEqual(r.Effects(3).Scores*r.Effects(3).Loadings',r.Effects(3).Matrix,AbsTol=1e-12);
            t.verifyEqual(sum(cat(3,r.Effects.Matrix),3).*r.Scale+r.GrandMean,X,AbsTol=1e-12);
            t.verifyEqual(sum(r.Summary.FractionOfTotal),1,AbsTol=1e-12);
        end
        function equalReplicationIsCheckedAtCellLevel(t)
            d=table([1;1;2;2],[1;1;2;2]);
            t.verifyError(@()patworks.doe.asca((1:4)',d),'patworks:doe:ASCABalance');
            d=table(["a";"a";"b"],'VariableNames',{'Batch'});
            t.verifyError(@()patworks.doe.asca((1:3)',d),'patworks:doe:ASCABalance');
        end
        function constantChannelAndSingleFactorReconstructAfterScaling(t)
            d=table(["low";"high";"low";"high"],'VariableNames',{'Setting'});
            X=[1 8;4 8;3 8;6 8];
            r=patworks.doe.asca(X,d,Scale=true,NumComponents=1);
            t.verifyEqual(r.Scale(2),1);
            t.verifyEqual(r.Effects(1).Matrix+r.Effects(2).Matrix,(X-r.GrandMean)./r.Scale,AbsTol=1e-14);
            t.verifyEqual(r.ReplicatesPerCell,2);
        end
        function zeroEffectAndUnreplicatedDesignRemainDefined(t)
            d=table([0;1],'VariableNames',{'Level'});
            r=patworks.doe.asca([2 2;2 2],d);
            t.verifyTrue(all(isnan(r.Summary.FractionOfTotal)));
            t.verifyEqual(r.Summary.NumComponents,[0;0]);
            t.verifyEqual(r.Effects(2).DF,0);
            t.verifySize(r.Effects(1).Scores,[2 0]);
            design=table(repelem([0;1],15),'VariableNames',{'Level'});
            repeated=patworks.doe.asca(repmat(.1,30,3),design,Scale=true);
            t.verifyEqual(repeated.TotalSumSquares,0);
            t.verifyEqual(repeated.Scale,ones(1,3));
        end
    end
end
