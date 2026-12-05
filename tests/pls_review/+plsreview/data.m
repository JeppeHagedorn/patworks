function fixture = data(name)
    %DATA - Create small deterministic matrices with analytical truth
    %   FIXTURE = DATA(NAME) creates transfer, clutter or mixture data.
    %   Every matrix is generated here without external files or RNG use.
    switch string(name)
        case "transfer"
            t = (-5:6).'/6;
            heldout = [-.73;-.12;.47;1.13];
            mapping = [1.2 .1 0 0;0 .8 .2 0;0 0 1.3 .1;.1 0 0 .9];
            target = [ones(size(t)),t,t.^2,t.^3];
            targetTest = [ones(size(heldout)),heldout,heldout.^2,heldout.^3];
            fixture = struct('Target',target,'Source',target*mapping, ...
                'TargetTest',targetTest,'SourceTest',targetTest*mapping, ...
                'Mapping',mapping,'CalibrationCoordinates',t, ...
                'TestCoordinates',heldout);
        case "clutter"
            q = (-3:3).';
            external = [q,zeros(numel(q),2)];
            signal = [zeros(4,1),[1;3;-2;5],[4;-1;2;7]];
            nuisance = [2;-4;8;1];
            fixture = struct('External',external,'Signal',signal, ...
                'Nuisance',nuisance,'Observed',signal+[nuisance,zeros(4,2)]);
        case "mixture"
            spectra = [1 0 .5 0 0;0 1 0 .25 .5];
            concentrations = [1 0;0 1;.2 .8;.7 .3;.4 .6;.9 .1];
            testConcentrations = [.15 .85;.55 .45;.8 .2];
            fixture = struct('Spectra',spectra, ...
                'Concentrations',concentrations, ...
                'X',concentrations*spectra, ...
                'TestConcentrations',testConcentrations, ...
                'XTest',testConcentrations*spectra);
        otherwise
            error('patworks:review:UnknownFixture','Unknown review fixture.');
    end
end
