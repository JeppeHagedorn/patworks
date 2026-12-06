function report = benchmarkAdvanced(label,options)
    %benchmarkAdvanced - Measure fitted models, transfer, and seeded noise
    %   REPORT = benchmarkAdvanced(LABEL) measures 30 paired native cases
    %   and writes artifacts/advanced_matlab_LABEL.json. The three sizes
    %   train/apply/features are 20/20/256, 100/100/512, and 100/1000/2048.
    %   Run tools/benchmark_advanced.py separately after MATLAB completes.
    %
    %   Cases include five-component uni/multivariate PLS algorithms 1/2,
    %   three-class PLSDA algorithms 1/2, direct standardization, PDS with
    %   half-window three and two components, and seeded Gaussian/Poisson
    %   AddNoise. Fitting and prediction/transformation are timed separately.
    %
    %   REPORT = benchmarkAdvanced(...,MaxPDSSeconds=S) skips larger PDS
    %   fits when a warmed 128-column pilot projects more than S seconds.
    %   The default is two seconds. Projections are recorded as estimates.
    %   Timeit includes two fitTransform outputs and one apply output.
    %
    %   REPORT = benchmarkAdvanced(...,CaseNames=N,SizeIndices=I) selects
    %   named cases and one-based rows of the three-size table. Defaults
    %   are CaseNames="all" and SizeIndices=1:3. Filters are recorded.
    %
    %   REPORT = benchmarkAdvanced(...,Profile=true) profiles one warmed
    %   fitTransform and apply for each measured selected case after all
    %   timing finishes. Profiles exclude input construction and warmup.
    %   Raw profile data and a compact self-time summary are retained.
    %
    %   See also benchmarkPort, timeit, patworks.regression.PLS
    arguments
        label {mustBeTextScalar} = "baseline"
        options.MaxPDSSeconds (1,1) {mustBeNumeric,mustBeReal, ...
            mustBeFinite,mustBePositive} = 2
        options.CaseNames = "all"
        options.SizeIndices {mustBeNumeric,mustBeReal,mustBeFinite, ...
            mustBeInteger,mustBePositive} = 1:3
        options.Profile (1,1) {mustBeA(options.Profile,'logical')} = false
    end
    label = string(label);
    if isempty(regexp(label,'^[A-Za-z0-9_-]+$','once'))
        error('patworks:InvalidBenchmarkLabel', ...
            'Label must contain letters, numbers, underscores, or dashes.');
    end
    root = fileparts(fileparts(mfilename('fullpath')));
    addpath(root);
    outputDirectory = fullfile(root,'artifacts');
    if ~isfolder(outputDirectory)
        mkdir(outputDirectory);
    end
    allNames = ["pls_uni_alg1","pls_uni_alg2", ...
        "pls_multi_alg1","pls_multi_alg2","plsda_alg1","plsda_alg2", ...
        "direct_standardization","pds_window3","noise_gaussian","noise_poisson"];
    sizes = [20 20 256;100 100 512;100 1000 2048];
    [names,sizeIndices] = resolveFilters( ...
        options.CaseNames,options.SizeIndices,allNames,size(sizes,1));
    report.schemaVersion = 1;
    report.metadata = struct('implementation',"MATLAB native PATworks", ...
        'label',label,'sourceCommit',upstreamCommit(root), ...
        'matlabVersion',string(version),'matlabRelease',string(version('-release')), ...
        'platform',string(computer),'blasVersion',string(version('-blas')), ...
        'maxComputationalThreads',maxNumCompThreads, ...
        'threadEnvironment',struct('OMP_NUM_THREADS',string(getenv('OMP_NUM_THREADS')), ...
            'MKL_NUM_THREADS',string(getenv('MKL_NUM_THREADS')), ...
            'OPENBLAS_NUM_THREADS',string(getenv('OPENBLAS_NUM_THREADS'))), ...
        'timingMethod',"Warmed timeit: two fitTransform outputs, one apply output", ...
        'inputFormulaVersion',2,'seed',2300,'pdsPilotWidth',128, ...
        'maxProjectedPDSFitSeconds',options.MaxPDSSeconds, ...
        'caseNames',names,'sizeIndices',sizeIndices, ...
        'profileRequested',options.Profile, ...
        'notes',"Run Python sequentially. Input construction, constructors, explicit warmup and I/O are excluded. PLS score diagnostics use canonical loading signs; predictions are unchanged. Augmentation pilot diagnostics begin after one seeded training fitTransform; apply timings advance the stream. PDS projections are estimates, never measured full-width timings.");
    records = cell(numel(names)*numel(sizeIndices),1);
    next = 1;
    for sizeIndex = sizeIndices
        nTrain = sizes(sizeIndex,1);
        nPrediction = sizes(sizeIndex,2);
        width = sizes(sizeIndex,3);
        [source,y,classes,target] = analyticInputs(nTrain,width,0);
        [Xtest,~,~,targetTest] = analyticInputs(nPrediction,width,nTrain);
        for name = names
            isModel = startsWith(name,"pls");
            isTransfer = any(name == ["direct_standardization","pds_window3"]);
            Xtrain = source;
            applyX = Xtest;
            metadata = struct();
            if isTransfer
                Xtrain = target;
                applyX = targetTest;
                metadata.XSource = source;
            end
            response = [];
            if startsWith(name,"plsda")
                response = classes;
            elseif startsWith(name,"pls_uni")
                response = y(:,1);
            elseif startsWith(name,"pls_multi")
                response = y;
            end
            record = emptyRecord(name,nTrain,nPrediction,width,isModel);
            record.inputTrainSummary = numericSummary(Xtrain);
            record.inputPredictionSummary = numericSummary(applyX);
            if isTransfer
                record.sourceStandardsSummary = numericSummary(source);
            end
            if isModel
                record.responseSummary = numericSummary(response);
            end
            try
                if name == "pds_window3"
                    pilotWidth = min(width,128);
                    pilot = makeEstimator(name);
                    pilotMetadata = struct('XSource',source(:,1:pilotWidth));
                    [~,~] = pilot.fitTransform(Xtrain(:,1:pilotWidth), ...
                        Metadata=pilotMetadata);
                    started = tic;
                    [~,~] = pilot.fitTransform(Xtrain(:,1:pilotWidth), ...
                        Metadata=pilotMetadata);
                    pilotSeconds = toc(started);
                    projected = pilotSeconds*(width-6)/(pilotWidth-6);
                    record.pdsPilotWidth = pilotWidth;
                    record.pdsPilotSeconds = pilotSeconds;
                    record.projectedPDSFitSeconds = projected;
                    if width >= 512 && projected > options.MaxPDSSeconds
                        record.status = "skipped";
                        record.skipReason = sprintf([ ...
                            '128-column warmed PDS pilot projects %.3gs for full-width fit; ' ...
                            'exceeds %.3gs guard. Projection is not a measured full-width fit.'], ...
                            projected,options.MaxPDSSeconds);
                        records{next} = record;
                        next = next+1;
                        fprintf('%-24s %dx%d: SKIP %s\n',name,nTrain,width,record.skipReason);
                        continue
                    end
                end
                template = makeEstimator(name);
                [~,~] = template.fitTransform(Xtrain,response,Metadata=metadata);
                started = tic;
                [trainResult,fitted] = template.fitTransform(Xtrain,response,Metadata=metadata);
                record.fitPilotSeconds = toc(started);
                record.trainSummary = numericSummary(canonicalTrain(trainResult,fitted,isModel));
                started = tic;
                predictionResult = apply(fitted,applyX,isModel);
                record.applyPilotSeconds = toc(started);
                record.predictionSummary = numericSummary(predictionResult);
                [~,~] = template.fitTransform(Xtrain,response,Metadata=metadata);
                apply(fitted,applyX,isModel);
                record.fitTransformSeconds = timeit(@() fitTransform( ...
                    template,Xtrain,response,Metadata=metadata),2);
                record.applySeconds = timeit(@() apply(fitted,applyX,isModel),1);
            catch exception
                record.status = "error";
                record.skipReason = string(exception.identifier)+": "+string(exception.message);
            end
            records{next} = record;
            next = next+1;
            fprintf(['%-24s train=%dx%d, apply=%dx%d: %s, ' ...
                'fitTransform=%.6gs, apply=%.6gs\n'], ...
                name,nTrain,width,nPrediction,width,record.status, ...
                record.fitTransformSeconds,record.applySeconds);
        end
    end
    report.cases = vertcat(records{1:next-1});
    if options.Profile
        [profileInfo,profiledCases] = profileMeasuredCases(report.cases);
        profilePath = fullfile(outputDirectory,"advanced_profile_"+label+".mat");
        save(profilePath,'profileInfo','profiledCases','-v7');
        report.metadata.profilePath = profilePath;
        report.metadata.profileMethod = ...
            "One warmed fitTransform plus one apply per measured selected case; outside all timings";
        report.profiledCases = profiledCases;
        report.profileSummary = summarizeProfile(profileInfo);
    end
    destination = fullfile(outputDirectory,"advanced_matlab_"+label+".json");
    fileId = fopen(destination,'w','n','UTF-8');
    if fileId < 0
        error('patworks:BenchmarkWriteFailed','Cannot open the advanced benchmark report.');
    end
    closeFile = onCleanup(@() fclose(fileId));
    fprintf(fileId,'%s\n',jsonencode(report,PrettyPrint=true));
    clear closeFile
    fprintf('Wrote %s\n',destination);
end

function [names,sizeIndices] = resolveFilters(requestedNames,requestedSizes,allNames,numSizes)
    %resolveFilters - Reject invalid names and duplicate or unavailable sizes
    if ~(ischar(requestedNames) || isstring(requestedNames) || iscellstr(requestedNames)) || ...
            isempty(requestedNames) || ~isvector(requestedNames)
        error('patworks:InvalidBenchmarkFilter', ...
            'CaseNames must be "all" or a nonempty vector of case names.');
    end
    requestedNames = reshape(string(requestedNames),1,[]);
    if isscalar(requestedNames) && requestedNames == "all"
        names = allNames;
    else
        if any(ismissing(requestedNames)) || any(~ismember(requestedNames,allNames)) || ...
                numel(unique(requestedNames)) ~= numel(requestedNames)
            error('patworks:InvalidBenchmarkFilter', ...
                'CaseNames must contain unique names from the benchmark case table.');
        end
        names = allNames(ismember(allNames,requestedNames));
    end
    if isempty(requestedSizes) || ~isvector(requestedSizes) || ...
            any(requestedSizes > numSizes) || ...
            numel(unique(requestedSizes)) ~= numel(requestedSizes)
        error('patworks:InvalidBenchmarkFilter', ...
            'SizeIndices must contain unique one-based rows of the size table.');
    end
    sizeIndices = reshape(double(requestedSizes),1,[]);
end

function [profileInfo,profiledCases] = profileMeasuredCases(records)
    %profileMeasuredCases - Keep data creation and warmup outside profiling
    profile off
    profile clear
    profile on -timer performance -nohistory
    profile off
    stopProfile = onCleanup(@() profile('off'));
    profiledCases = struct('name',{},'nTrain',{},'nPrediction',{},'nFeatures',{});
    for index = 1:numel(records)
        record = records(index);
        if record.status ~= "measured"
            continue
        end
        [source,y,classes,target] = analyticInputs(record.nTrain,record.nFeatures,0);
        [Xtest,~,~,targetTest] = analyticInputs( ...
            record.nPrediction,record.nFeatures,record.nTrain);
        name = string(record.name);
        isModel = startsWith(name,"pls");
        Xtrain = source;
        metadata = struct();
        if any(name == ["direct_standardization","pds_window3"])
            Xtrain = target;
            Xtest = targetTest;
            metadata.XSource = source;
        end
        response = [];
        if startsWith(name,"plsda")
            response = classes;
        elseif startsWith(name,"pls_uni")
            response = y(:,1);
        elseif startsWith(name,"pls_multi")
            response = y;
        end
        template = makeEstimator(name);
        [~,fitted] = template.fitTransform(Xtrain,response,Metadata=metadata);
        apply(fitted,Xtest,isModel);
        profile resume
        [~,fitted] = template.fitTransform(Xtrain,response,Metadata=metadata);
        apply(fitted,Xtest,isModel);
        profile off
        profiledCases(end+1) = struct('name',name,'nTrain',record.nTrain, ...
            'nPrediction',record.nPrediction,'nFeatures',record.nFeatures); %#ok<AGROW>
    end
    profileInfo = profile('info');
    clear stopProfile
end

function summary = summarizeProfile(profileInfo)
    %summarizeProfile - Keep compact rankings of self and total function time
    functions = profileInfo.FunctionTable;
    selfSeconds = zeros(1,numel(functions));
    totalSeconds = [functions.TotalTime];
    for index = 1:numel(functions)
        children = 0;
        if ~isempty(functions(index).Children)
            children = sum([functions(index).Children.TotalTime]);
        end
        selfSeconds(index) = max(0,totalSeconds(index)-children);
    end
    [~,bySelf] = sort(selfSeconds,'descend');
    [~,byTotal] = sort(totalSeconds,'descend');
    count = min(10,numel(functions));
    summary = struct('topSelf',profileEntries(functions,selfSeconds,bySelf(1:count)), ...
        'topTotal',profileEntries(functions,selfSeconds,byTotal(1:count)));
    fprintf('Advanced profile: self seconds / total seconds / calls / function\n');
    for index = bySelf(1:count)
        fprintf('  %.6g / %.6g / %d / %s\n',selfSeconds(index), ...
            totalSeconds(index),functions(index).NumCalls,functions(index).FunctionName);
    end
end

function entries = profileEntries(functions,selfSeconds,indices)
    %profileEntries - Retain only useful scalar fields from each profile row
    entries = repmat(struct('name',"",'file',"",'selfSeconds',0, ...
        'totalSeconds',0,'calls',0),numel(indices),1);
    for position = 1:numel(indices)
        index = indices(position);
        entries(position) = struct('name',string(functions(index).FunctionName), ...
            'file',string(functions(index).FileName),'selfSeconds',selfSeconds(index), ...
            'totalSeconds',functions(index).TotalTime,'calls',functions(index).NumCalls);
    end
end

function object = makeEstimator(name)
    %makeEstimator - Match actual upstream constructors and numerical options
    algorithm = 1+double(endsWith(name,"alg2"));
    if startsWith(name,"pls_")
        object = patworks.regression.PLS(NumComponents=5,Algorithm=algorithm,Scale=true);
    elseif startsWith(name,"plsda_")
        object = patworks.classification.PLSDA(NumComponents=5,Algorithm=algorithm,Scale=true);
    elseif name == "direct_standardization"
        object = patworks.adaptation.DirectStandardization();
    elseif name == "pds_window3"
        object = patworks.adaptation.PiecewiseDirectStandardization( ...
            WindowLength=3,NumComponents=2);
    else
        distribution = "gaussian";
        if name == "noise_poisson"
            distribution = "poisson";
        end
        object = patworks.augmentation.AddNoise( ...
            Distribution=distribution,Scale=0.01,RandomState=2300);
    end
end

function Y = apply(object,X,isModel)
    %APPLY - Retain one prediction or transformation output during timing
    if isModel
        Y = object.predict(X);
    else
        Y = object.transform(X);
    end
end

function Y = canonicalTrain(Y,object,isModel)
    %canonicalTrain - Remove component signs from diagnostics outside timing
    if isModel
        loadings = object.XLoadings;
        [~,positions] = max(abs(loadings),[],1);
        signs = sign(loadings(sub2ind(size(loadings),positions,1:size(loadings,2))));
        signs(signs == 0) = 1;
        Y = Y.*signs;
    end
end

function record = emptyRecord(name,nTrain,nPrediction,width,isModel)
    %emptyRecord - Keep a uniform schema for successful and guarded cases
    operation = "transform";
    if isModel
        operation = "predict";
    end
    record = struct('name',name,'nTrain',nTrain,'nPrediction',nPrediction, ...
        'nFeatures',width,'operation',operation,'status',"measured",'skipReason',"", ...
        'fitTransformSeconds',NaN,'applySeconds',NaN, ...
        'fitPilotSeconds',NaN,'applyPilotSeconds',NaN, ...
        'pdsPilotWidth',NaN,'pdsPilotSeconds',NaN,'projectedPDSFitSeconds',NaN, ...
        'fitTiming',struct(),'applyTiming',struct(), ...
        'inputTrainSummary',struct(),'inputPredictionSummary',struct(), ...
        'sourceStandardsSummary',struct(),'responseSummary',struct(), ...
        'trainSummary',struct(),'predictionSummary',struct());
end

function [X,y,classes,target] = analyticInputs(nSamples,nFeatures,offset)
    %analyticInputs - Match benchmark_advanced.py formula version two
    grid = 2*((0:nFeatures-1)/(nFeatures-1))-1;
    sample = (0:nSamples-1).'+offset+1;
    feature = 1:nFeatures;
    peakA = exp(-((grid+0.32)/0.18).^2);
    peakB = exp(-((grid-0.37)/0.26).^2);
    peakC = exp(-((grid+0.03)/0.09).^2);
    X = 2+0.2*sin(0.11*sample) ...
        +(0.8+0.4*sin(0.17*sample)).*peakA ...
        +(0.9+0.3*cos(0.13*sample)).*peakB ...
        +(0.3+0.05*sin(0.09*sample)).*peakC ...
        +(0.12*cos(0.07*sample)).*grid ...
        +(0.06+0.02*sin(0.05*sample)).*grid.^2 ...
        +(0.015*sin(0.19*sample)).*sin(11*pi*grid) ...
        +(0.008*cos(0.23*sample)).*cos(17*pi*grid);
    classes = mod(sample-1,3)+1;
    X = X+0.002*sin(3.1*sample.*feature) ...
        +0.001*cos(1.7*sample.*feature) ...
        +0.05*(classes-2).*cos(5*pi*grid) ...
        +0.04*(classes == 2).*sin(7*pi*grid);
    firstResponse = (1.2+0.8*sin(0.17*sample)-0.4*cos(0.13*sample) ...
        +0.2*sin(0.05*sample)+0.01*cos(0.37*sample));
    secondResponse = (-0.3+0.3*cos(0.13*sample)+0.5*sin(0.09*sample) ...
        +0.02*sin(0.29*sample));
    y = [firstResponse secondResponse];
    target = X.*(1+0.035*grid)+0.02*grid ...
        +0.008*sin(0.21*sample).*cos(9*pi*grid);
end

function result = numericSummary(Y)
    %numericSummary - Record finite output diagnostics without replacing tests
    if any(~isfinite(Y),'all')
        error('patworks:NonfiniteBenchmark','The benchmark produced nonfinite output.');
    end
    rows = (1:size(Y,1)).';
    columns = 1:size(Y,2);
    result = struct('shape',size(Y),'sum',sum(Y,'all'), ...
        'sumSquares',sum(Y.^2,'all'),'min',min(Y,[],'all'),'max',max(Y,[],'all'), ...
        'weightedChecksum',sum(Y.*rows.*columns,'all'), ...
        'first',Y(1,1),'middle',Y(ceil(size(Y,1)/2),ceil(size(Y,2)/2)), ...
        'last',Y(end,end));
end

function commit = upstreamCommit(root)
    %upstreamCommit - Read the actual pinned checkout commit without a shell
    gitDirectory = fullfile(root,'upstream','patworks','.git');
    head = strtrim(string(fileread(fullfile(gitDirectory,'HEAD'))));
    if startsWith(head,"ref: ")
        reference = extractAfter(head,"ref: ");
        path = fullfile(gitDirectory,strrep(reference,'/',filesep));
        if isfile(path)
            commit = strtrim(string(fileread(path)));
        else
            packed = splitlines(string(fileread(fullfile(gitDirectory,'packed-refs'))));
            entry = packed(endsWith(packed," "+reference));
            commit = extractBefore(entry(1)," ");
        end
    else
        commit = head;
    end
    if commit ~= "d6e26c5bd5e652722e74d242021f8b327de34599"
        error('patworks:BenchmarkSourceMismatch','Benchmark the pinned upstream checkout.');
    end
end
