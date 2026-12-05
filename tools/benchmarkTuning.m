function report = benchmarkTuning(options)
    %benchmarkTuning - Measure native selection and manual-loop overhead
    %   REPORT = benchmarkTuning measures identical four-candidate searches
    %   and explicit fit/predict loops on 20x250, 100x1000 and 1000x3000
    %   calibration matrices. Three grouped folds are shared by candidates.
    %
    %   REPORT = benchmarkTuning(Sizes=S,Profile=true) changes the N-by-2
    %   sample/variable sizes and profiles the final warmed search. TIMEIT
    %   excludes data/split creation, plotting, output and process startup.
    %   Search includes fresh construction, scoring, ranking and refitting.
    %   Fit includes construction and preprocessing; prediction reuses fit.
    %   VSN learning and PLS_Toolbox backends are not timed here.
    %
    %   Numerical agreement is checked before timing. Reports and profile
    %   data are saved in artifacts/tuning_performance*. No speedup is
    %   inferred from these new-path baseline measurements.
    %
    %   See also benchmarkPort, patworks.modelSelection.gridSearch, timeit
    arguments
        options.Sizes {mustBeNumeric,mustBeReal,mustBeFinite,mustBeInteger,mustBePositive} = [20 250;100 1000;1000 3000]
        options.Profile (1,1) {mustBeA(options.Profile,'logical')} = true
    end
    if ~ismatrix(options.Sizes) || size(options.Sizes,2)~=2 || ...
            any(options.Sizes(:,1)<12 | mod(options.Sizes(:,1),2)~=0) || any(options.Sizes(:,2)<20)
        error('patworks:benchmark:InvalidSizes','Use even sample counts >=12 and variable counts >=20.');
    end
    root = fileparts(fileparts(mfilename('fullpath')));
    originalPath = path; cleanup = onCleanup(@() path(originalPath));
    addpath(root,fullfile(root,'examples'));
    folder = fullfile(root,'artifacts'); if ~isfolder(folder), mkdir(folder); end
    candidates = demoSupport.tuningCandidates();
    candidates = candidates([3 4 5 6]);
    records = cell(size(options.Sizes,1),1);
    for index=1:size(options.Sizes,1)
        n = options.Sizes(index,1); p = options.Sizes(index,2);
        stream = RandStream('mt19937ar','Seed',2300);
        axis = linspace(900,1700,p);
        peaks = exp(-((axis-[1100;1370;1530])./[38;55;22]).^2);
        concentrations = .3+rand(stream,n,3);
        X = concentrations*peaks+.008*randn(stream,n,p);
        y = concentrations(:,1)+.2*concentrations(:,2)+.005*randn(stream,n,1);
        groups = repelem((1:n/2).',2);
        splits = patworks.modelSelection.makeSplits(n,Method='group',Groups=groups,NumFolds=3);
        runSearch = @() patworks.modelSelection.gridSearch( ...
            @demoSupport.tuningPipeline,candidates,X,y,Splits=splits,Scoring='rmse');
        runManual = @() manualSearch(candidates,X,y,splits);
        searched = runSearch(); baseline = runManual();
        scoreDiff = max(abs(searched.Results.MeanScore-baseline.Scores));
        assert(scoreDiff<1e-12 && searched.BestIndex==baseline.BestIndex, ...
            'patworks:benchmark:Disagreement','Manual and packaged search disagree.');
        chosen = candidates(searched.BestIndex);
        fitted = fitOne(chosen,X,y);
        searchSeconds = timeit(runSearch);
        manualSeconds = timeit(runManual);
        fitSeconds = timeit(@() fitOne(chosen,X,y));
        predictSeconds = timeit(@() fitted.predict(X));
        records{index} = struct('Samples',n,'Variables',p,'Candidates',numel(candidates), ...
            'Splits',numel(splits),'SearchSeconds',searchSeconds, ...
            'ManualSeconds',manualSeconds,'SearchToManualRatio',searchSeconds/manualSeconds, ...
            'FitSeconds',fitSeconds,'PredictSeconds',predictSeconds, ...
            'MaxScoreError',scoreDiff,'BestIndex',searched.BestIndex);
        fprintf('Tuning %dx%d: search %.4fs, manual %.4fs; fit %.4fs, predict %.4fs\n', ...
            n,p,searchSeconds,manualSeconds,fitSeconds,predictSeconds);
    end
    report = struct('Release',version('-release'),'Version',version, ...
        'BLAS',version('-blas'),'Threads',maxNumCompThreads,'Cases',[records{:}], ...
        'Timing','Warmed timeit, sequential; fresh candidate creation/refit included; setup/graphics/I-O excluded.');
    if options.Profile
        profile on
        runSearch();
        profile off
        info = profile('info');
        save(fullfile(folder,'tuning_performance_profile.mat'),'info');
        functions = info.FunctionTable;
        [~,order] = sort([functions.TotalTime],'descend');
        report.ProfileTop = functions(order(1:min(12,numel(order))));
    end
    fileID = fopen(fullfile(folder,'tuning_performance.json'),'w','n','UTF-8');
    fileCleanup = onCleanup(@() fclose(fileID));
    fprintf(fileID,'%s\n',jsonencode(report,PrettyPrint=true));
end

function fitted = fitOne(settings,X,y)
    template = demoSupport.tuningPipeline(settings);
    fitted = template.fit(X,y);
end

function result = manualSearch(candidates,X,y,splits)
    scores = zeros(numel(candidates),1);
    for candidate=1:numel(candidates)
        values = zeros(numel(splits),1);
        for fold=1:numel(splits)
            train = splits(fold).TrainIndices; test = splits(fold).TestIndices;
            fitted = fitOne(candidates(candidate),X(train,:),y(train));
            prediction = fitted.predict(X(test,:));
            values(fold) = patworks.metrics.rmse(y(test),prediction);
        end
        scores(candidate) = mean(values);
    end
    [~,best] = min(scores);
    result = struct('Scores',scores,'BestIndex',best, ...
        'BestEstimator',fitOne(candidates(best),X,y));
end
