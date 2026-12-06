function report=benchmarkVSN(label)
    %benchmarkVSN - Measure native VSN fitting and normalization with calibrated weights
    %   REPORT = benchmarkVSN(LABEL) profiles and times native VSN on
    %   one, 128 and 1000 generated spectra with 3000 variables. An
    %   independent weighted-centering equation verifies output from the fitted model.
    %   Bounded RANSAC counts define a workload, not a quality study.
    %
    %   See also benchmarkPort, patworks.preprocessing.VSN
    arguments
        label {mustBeTextScalar}='native'
    end
    label=string(label);
    assert(~isempty(regexp(label,'^[A-Za-z0-9_-]+$','once')), ...
        'patworks:InvalidBenchmarkLabel','Invalid report label.');
    root=fileparts(fileparts(mfilename('fullpath')));
    folder=fullfile(root,'artifacts');if ~isfolder(folder),mkdir(folder);end
    grid=linspace(-1,1,3000);sample=(1:1000)';
    X=2+(1+.2*sin(sample)).*exp(-((grid+.2)/.2).^2) ...
        +(.8+.3*cos(sample)).*exp(-((grid-.4)/.3).^2)+.03*cos(sample*.2).*grid;
    template=patworks.preprocessing.VSN(NumParameters=2, ...
        ResidualTolerance=.05,NumCouples=4,NumIterations=10,Seed=2300,NJobs=1);
    calibration=X(1:20,:);fitted=template.fit(calibration);
    profile clear;profile on;profileCleanup=onCleanup(@()profile('off'));
    profiled=template.fit(calibration);profiled.transform(X(1:128,:));profile off;
    clear profileCleanup
    profileInfo=profile('info'); %#ok<NASGU>
    save(fullfile(folder,"vsn_profile_"+label+".mat"),'profileInfo');
    fitSeconds=timeit(@()template.fit(calibration),1);
    records=cell(3,1);counts=[1 128 1000];weights=fitted.Weights;
    for index=1:numel(counts)
        rows=X(1:counts(index),:);
        corrected=rows-rows*(weights'/sum(weights));
        reference=corrected./std(corrected.*weights,0,2);
        actual=fitted.transform(rows);maximumError=max(abs(reference-actual),[],'all');
        assert(maximumError<1e-8,'patworks:VSNMismatch', ...
            'Native fitted VSN must agree with its independent weighted correction equation.');
        seconds=timeit(@()fitted.transform(rows),1);
        records{index}=struct('PredictionRows',counts(index),'Variables',3000, ...
            'TransformSeconds',seconds,'IndependentEquationMaxAbsError',maximumError);
        fprintf('Native VSN %dx3000: out-of-sample transform %.6g s; equation error %.3g\n', ...
            counts(index),seconds,maximumError);
    end
    report=struct('MATLABRelease',version('-release'),'Label',label, ...
        'Source',string(which('patworks.preprocessing.VSN')), ...
        'CalibrationRows',20,'Variables',3000,'FitSeconds',fitSeconds, ...
        'NumParameters',2,'Tolerance',.05,'NumCouples',4,'NumIterations',10, ...
        'Timing',"Profiled before timeit; calibration/input generation excluded", ...
        'Cases',vertcat(records{:}));
    writelines(string(jsonencode(report,PrettyPrint=true)),fullfile(folder,"benchmark_vsn_"+label+".json"));
end
