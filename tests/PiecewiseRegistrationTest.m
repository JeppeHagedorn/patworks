classdef PiecewiseRegistrationTest < matlab.unittest.TestCase
    %PiecewiseRegistrationTest - Verify anchor matching and fitted alignment
    methods (TestClassSetup)
        function source(t)
            t.applyFixture(matlab.unittest.fixtures.PathFixture(fileparts(fileparts(mfilename('fullpath')))));
        end
    end
    methods (Test)
        function oppositeSubchannelShiftsBeatGlobalShiftOnHeldoutSpectra(t)
            [m,ref,peaks,template] = fixture();
            fitted = fit(template,[.98*ref;1.02*ref],Metadata=m);
            shift = [.62 -.45 0;-.58 .42 .15];
            X = [profile(m.XAxis,peaks+shift(1,:));profile(m.XAxis,peaks+shift(2,:))];
            [aligned,d] = fitted.register(X,Metadata=m);
            t.verifyEqual(d.Displacements,shift,AbsTol=.012);
            t.verifyTrue(all(d.ValidRows));
            t.verifyEqual(d.AnchorStatus,repmat("matched",2,3));
            globalFit = fit(patworks.adaptation.SpectralRegistration(MaxShift=.9),ref,Metadata=m);
            globalResult = transform(globalFit,X,Metadata=m);
            truth = profile(fitted.OutputAxis,peaks);
            t.verifyLessThan(norm(aligned-truth,'fro'),.25*norm(globalResult-truth,'fro'));
            t.verifyEqual(transform(fitted,X(2,:),Metadata=m),aligned(2,:),AbsTol=1e-12);
            t.verifyEqual(fitted.ReferenceSpectrum,ref,AbsTol=2e-15);
        end

        function reversedIrregularAxisProducesSameAlignedSpectrum(t)
            [m,ref,peaks,template] = fixture();
            row = profile(m.XAxis,peaks+[.52 -.49 .1]);
            fitted = fit(template,ref,Metadata=m);
            [forward,d] = fitted.register(row,Metadata=m);
            m.XAxis = fliplr(m.XAxis);
            reversed = fit(template,fliplr(ref),Metadata=m);
            [back,db] = reversed.register(fliplr(row),Metadata=m);
            t.verifyEqual(back,fliplr(forward),AbsTol=1e-12);
            t.verifyEqual(db.Displacements,d.Displacements,AbsTol=1e-12);
            t.verifyEqual(reversed.OutputAxis,fliplr(fitted.OutputAxis));
            t.verifyTrue(all(isfinite(back)));
            t.verifyGreaterThanOrEqual(min(reversed.OutputAxis),min(m.XAxis)+reversed.MaxShift);
            t.verifyLessThanOrEqual(max(reversed.OutputAxis),max(m.XAxis)-reversed.MaxShift);
        end

        function missingAndAmbiguousMatchesAreVisibleAndNeverImputed(t)
            [m,ref,peaks,template] = fixture();
            fitted = fit(template,ref,Metadata=m);
            missing = ref;
            missing(m.XAxis>=7 & m.XAxis<=13) = 0;
            ambiguous = ref;
            inWindow = m.XAxis>=7 & m.XAxis<=13;
            a = m.XAxis(inWindow);
            ambiguous(inWindow) = exp(-((a-9.4)/.16).^2)+exp(-((a-10.55)/.16).^2);
            far = profile(m.XAxis,peaks+[1.45 0 0]);
            [z,d] = fitted.register([ref;missing;ambiguous;far],Metadata=m);
            t.verifyEqual(d.ValidRows,[true;false;false;false]);
            t.verifyEqual(d.AnchorStatus(:,1),["matched";"missing";"ambiguous";"outside-bound"]);
            t.verifyTrue(all(isnan(z(2:end,:)),'all'));
            t.verifyNumElements(d.CandidatePositions{3,1},2);
            t.verifyError(@()transform(fitted,missing,Metadata=m),'patworks:adaptation:UnresolvedAnchor');
            t.verifyError(@()fit(template,missing,Metadata=m),'patworks:adaptation:ReferenceAnchor');
        end

        function plateauAndTroughHaveExplicitInterpretations(t)
            axis = 0:14;
            template = patworks.adaptation.PiecewiseSpectralRegistration( ...
                AnchorWindows=[1 6;8 13],MaxShift=1,Polarity=["max","min"]);
            ref = zeros(size(axis));
            ref(axis==3) = 4;
            ref(axis==11) = -3;
            m = struct('XAxis',axis,'XAxisUnits',"nm");
            fitted = fit(template,ref,Metadata=m);
            row = ref;
            row(axis==4) = 4;
            [~,d] = fitted.register(row,Metadata=m);
            t.verifyEqual(d.AnchorStatus,["ambiguous","matched"]);
            t.verifyEqual(d.ObservedPositions(2),11);
        end

        function pipelinePreservesCroppedSchemaAndChecksOriginalIdentity(t)
            [m,ref,~,template] = fixture();
            m.FeatureNames = "v" + (1:numel(ref));
            m.FeatureUnits = "AU";
            pipeline = fit(patworks.Pipeline({template,patworks.io.FeatureSchema()}), ...
                [ref;ref*2],Metadata=m);
            Z = pipeline.transform(ref,Metadata=m);
            stage = pipeline.Steps{1};
            t.verifyEqual(Z,ref(ismember(m.XAxis,stage.OutputAxis)),AbsTol=1e-12);
            next = stage.transformMetadata(m);
            t.verifyEqual(next.XAxis,stage.OutputAxis);
            t.verifyEqual(next.FeatureNames,m.FeatureNames(ismember(m.XAxis,next.XAxis)));
            t.verifyEqual(next.FeatureUnits,repmat("AU",size(next.XAxis)));
            m.XAxisUnits = "cm^-1";
            t.verifyError(@()stage.transform(ref,Metadata=m),'patworks:integration:FeatureUnits');
        end

        function explicitReferenceAndMinimumProminenceRejectSmallPeaks(t)
            [m,ref,~,template] = fixture();
            template = patworks.adaptation.PiecewiseSpectralRegistration(AnchorWindows=template.AnchorWindows, ...
                MinProminence=.2,MaxShift=.9,Reference=ref);
            fitted = fit(template,ref+.2,Metadata=m);
            t.verifyEqual(fitted.ReferenceSpectrum,ref);
            [~,d] = fitted.register(.01*ref,Metadata=m);
            t.verifyEqual(d.AnchorStatus,repmat("missing",1,3));
        end

        function overlappingWindowsAndUncoveredWindowsFailEarly(t)
            t.verifyError(@()patworks.adaptation.PiecewiseSpectralRegistration(AnchorWindows=[1 4;3 6]), ...
                'patworks:adaptation:AnchorWindows');
            opts = patworks.adaptation.PiecewiseSpectralRegistration(AnchorWindows=[-3 2;3 6]);
            m = struct('XAxis',1:10,'XAxisUnits',"nm");
            t.verifyError(@()fit(opts,ones(1,10),Metadata=m),'patworks:adaptation:AnchorWindows');
        end

        function diagnosticPlotShowsFailedAnchor(t)
            [m,ref,~,template] = fixture();
            fitted = fit(template,ref,Metadata=m);
            row = ref;
            row(m.XAxis>=7 & m.XAxis<=13) = 0;
            [fig,d] = patworks.plotting.plotSpectralRegistration(fitted,row,Metadata=m,Visible="off");
            t.addTeardown(@()close(fig));
            t.verifyFalse(d.ValidRows);
            t.verifyNotEmpty(findall(fig,'Type','text','String','missing'));
        end
    end
end

function [m,ref,peaks,template] = fixture()
    x = (0:.1:35)+.014*sin(0:350);
    peaks = [10 20 28];
    ref = profile(x,peaks);
    m = struct('XAxis',x,'XAxisUnits',"nm");
    template = patworks.adaptation.PiecewiseSpectralRegistration(AnchorWindows=[7 13;17 23;25 31], ...
        MaxShift=.9,MinProminence=.05,AnchorNames=["First","Second","Third"]);
end

function row = profile(x,positions)
    row = exp(-((x-positions(1))/.75).^2)+.8*exp(-((x-positions(2))/.8).^2) ...
        +.5*exp(-((x-positions(3))/.64).^2);
end
