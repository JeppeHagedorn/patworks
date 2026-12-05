classdef RegistrationHandoffExpansionTest < matlab.unittest.TestCase
    %RegistrationHandoffExpansionTest - Establish fitted physical shifts
    methods (TestClassSetup)
        function addProject(testCase)
            testCase.applyFixture(matlab.unittest.fixtures.PathFixture( ...
                fileparts(fileparts(mfilename('fullpath')))));
        end
    end
    methods (Test)
        function recoversKnownSubchannelShiftsInPhysicalUnits(testCase)
            [axis,reference,observed,expected] = spectra();
            metadata = struct('XAxis',axis,'XAxisUnits',"nm");
            model = fit(patworks.adaptation.SpectralRegistration( ...
                MaxShift=.8,Reference=reference,ShiftTolerance=1e-6), ...
                reference,Metadata=metadata);
            [actual,details] = model.register(observed,Metadata=metadata);
            truth = peak(model.OutputAxis);
            testCase.verifyEqual(details.Shifts,expected,AbsTol=.012);
            testCase.verifyLessThan(max(abs(actual-truth),[],'all'),.004);
            testCase.verifyTrue(all(isfinite(actual),'all'));
            testCase.verifyFalse(any(details.AtBoundary));
        end
        function learnedReferenceCannotBeChangedByHeldoutRows(testCase)
            [axis,reference,observed] = spectra();
            metadata = struct('XAxis',axis,'XAxisUnits',"nm");
            model = fit(patworks.adaptation.SpectralRegistration(MaxShift=.8), ...
                [reference;reference],Metadata=metadata);
            before = model.ReferenceSpectrum;
            model.transform(10*observed+3,Metadata=metadata);
            testCase.verifyEqual(model.ReferenceSpectrum,before);
            testCase.verifyEqual(before,reference,AbsTol=1e-14);
        end
        function decreasingAxesPreserveOutputDirection(testCase)
            [axis,reference,observed,expected] = spectra();
            metadata = struct('XAxis',fliplr(axis),'XAxisUnits',"nm");
            model = fit(patworks.adaptation.SpectralRegistration( ...
                MaxShift=.8,Reference=fliplr(reference)), ...
                fliplr(reference),Metadata=metadata);
            [actual,details] = model.register(fliplr(observed),Metadata=metadata);
            testCase.verifyTrue(all(diff(model.OutputAxis)<0));
            testCase.verifyEqual(details.Shifts,expected,AbsTol=.012);
            testCase.verifyLessThan(max(abs(actual-peak(model.OutputAxis)),[],'all'),.004);
        end
        function metadataRecordsCroppedSupportWithoutExtrapolation(testCase)
            [axis,reference] = spectra();
            metadata = struct('XAxis',axis,'XAxisUnits',"nm", ...
                'FeatureNames',"band"+string(1:numel(axis)), ...
                'FeatureUnits',"unit"+string(1:numel(axis)));
            model = fit(patworks.adaptation.SpectralRegistration(MaxShift=.8), ...
                reference,Metadata=metadata);
            actual = model.transformMetadata(metadata);
            testCase.verifyEqual(actual.XAxis,model.OutputAxis);
            testCase.verifyGreaterThanOrEqual(min(actual.XAxis),min(axis)+.8);
            testCase.verifyLessThanOrEqual(max(actual.XAxis),max(axis)-.8);
            testCase.verifyEqual(numel(actual.FeatureNames),model.NumFeaturesOut);
            testCase.verifyEqual(actual.FeatureUnits, ...
                metadata.FeatureUnits(ismember(axis,model.OutputAxis)));
        end
        function rejectsChangedAxesAndUnitMismatch(testCase)
            [axis,reference] = spectra();
            metadata = struct('XAxis',axis,'XAxisUnits',"nm");
            model = fit(patworks.adaptation.SpectralRegistration(MaxShift=.8), ...
                reference,Metadata=metadata);
            wrongAxis = metadata; wrongAxis.XAxis=axis+.2;
            wrongUnits = metadata; wrongUnits.XAxisUnits="cm^-1";
            testCase.verifyError(@() model.transform(reference,Metadata=wrongAxis), ...
                'patworks:adaptation:RegistrationAxis');
            testCase.verifyError(@() model.transform(reference,Metadata=wrongUnits), ...
                'patworks:adaptation:RegistrationUnits');
        end
        function constantReferenceIsExplicitlyUnsupported(testCase)
            metadata = struct('XAxis',1:20,'XAxisUnits',"nm");
            testCase.verifyError(@() fit(patworks.adaptation.SpectralRegistration( ...
                MaxShift=2),ones(2,20),Metadata=metadata), ...
                'patworks:adaptation:NoSpectralStructure');
        end
        function calibratedRegistrationSurvivesValuePersistence(testCase)
            [axis,reference,observed] = spectra();
            metadata=struct('XAxis',axis,'XAxisUnits',"nm");
            model=fit(patworks.adaptation.SpectralRegistration(MaxShift=.8), ...
                reference,Metadata=metadata);
            folder=fullfile(fileparts(fileparts(mfilename('fullpath'))),'artifacts');
            file=[tempname(folder) '.mat']; testCase.addTeardown(@()delete(file));
            save(file,'model'); restored=load(file,'model');
            testCase.verifyEqual(restored.model.transform(observed,Metadata=metadata), ...
                model.transform(observed,Metadata=metadata),AbsTol=1e-12);
        end
    end
end
function [axis,reference,observed,shifts]=spectra()
    axis=900:.05:920; reference=peak(axis); shifts=[.35;-.47];
    observed=[peak(axis-shifts(1));peak(axis-shifts(2))];
end
function values=peak(axis)
    values=exp(-((axis-906)/.6).^2)+.7*exp(-((axis-913)/.9).^2);
end
