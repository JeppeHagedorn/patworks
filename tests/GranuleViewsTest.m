classdef GranuleViewsTest < matlab.unittest.TestCase
    methods (Test)
        function reorderedMoistureViewsJoinByVial(t)
            folder=t.applyFixture(matlab.unittest.fixtures.TemporaryFolderFixture).Folder;
            makeFiles(folder,false);
            d=patworks.datasets.loadBjerringGranules(folder);
            t.verifyEqual(d.Vials.ID,["API02_RW1_v1";"API05_RW1_v2"]);
            t.verifyEqual(d.Vials.Role,["Cal";"Test"]);
            t.verifyEqual(d.Controlled-d.Ambient,ones(2,3)*5);
            t.verifyEqual(d.Vials.Reference,[2;5]);
        end
        function rejectsIncompatibleReference(t)
            folder=t.applyFixture(matlab.unittest.fixtures.TemporaryFolderFixture).Folder;
            makeFiles(folder,true);
            t.verifyError(@()patworks.datasets.loadBjerringGranules(folder),'patworks:datasets:Pairing');
        end
        function legacyDatasetFallbackIsQuietAndPreservesVials(t)
            folder=t.applyFixture(matlab.unittest.fixtures.TemporaryFolderFixture).Folder;
            makeFiles(folder,false);
            % Two synthetic, legacy MAT-file objects named 'dataset'.
            fixture=fullfile(fileparts(mfilename('fullpath')),'fixtures','granule_legacy_objects.mat');
            for state=["ambient_moisture","moisture_controlled"]
                copyfile(fixture,fullfile(folder,"Granules_NIR_data_"+state+".mat"));
            end
            ids=["MATLAB:nonExistentField","MATLAB:unknownObjectNowStruct"];
            for id=ids
                before=warning('on',id);
                t.addTeardown(@warning,before);
            end
            d=t.verifyWarningFree(@()patworks.datasets.loadBjerringGranules(folder));
            t.verifyEqual(d.Vials.ID,["API02_RW1_v1";"API05_RW1_v2"]);
            t.verifyEqual(d.Vials.Role,["Cal";"Test"]);
            t.verifyEqual(d.Vials.Reference,[2;5]);
            t.verifyEqual(d.Wavenumber,[30 20 10]);
            t.verifyEqual(d.Ambient,[2 8 14;5 11 17]);
            t.verifyEqual(d.Controlled,d.Ambient+5);
            for id=ids
                t.verifyEqual(warning('query',id).state,'on');
            end
        end
    end
end
function makeFiles(folder,change)
    labels=["API02_RW1_v1";"API05_RW1_v2"]; id=repelem(labels,3);
    scan=id+"."+repmat((0:2)',2,1); roles=repelem(["Cal";"Test"],3);
    base=reshape(1:18,6,3); ref=repelem([2;5],3);
    for state=["ambient_moisture","moisture_controlled"]
        controlled=state=="moisture_controlled"; order=1:6;
        if controlled, order=[4:6 1:3]; end
        d=struct(); d.data=base(order,:)+5*controlled;
        d.label=cell(2,2,2); d.label{1,1,1}=char("RH00_"+scan(order));
        d.label{1,1,2}=char(roles(order)); d.label{1,2,2}='Role';
        d.include={1:6,[];1:3,[]}; d.axisscale={[],[];[30 20 10],[]};
        key="Granules_NIR_data_"+state; payload=struct(key,d);
        save(fullfile(folder,key+".mat"),'-struct','payload');
        key="Granules_API_reference_"+state; vals=ref(order);
        if change && controlled, vals(1:3)=9; end
        payload=struct(key,vals); save(fullfile(folder,key+".mat"),'-struct','payload');
    end
end
