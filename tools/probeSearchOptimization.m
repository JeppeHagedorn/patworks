function report = probeSearchOptimization(options)
    %probeSearchOptimization - Compare explicit path reuse with independent fits
    %   REPORT = probeSearchOptimization benchmarks six component choices
    %   and two deterministic prefixes on three identical grouped folds.
    %   Numerical scores and held-out predictions are checked first.
    %
    %   REPORT = probeSearchOptimization(Sizes=S,Repeats=R,Label=L) changes
    %   the default [20 250;100 1000;1000 3000] sample/variable sizes, three
    %   alternating timing pairs, and output label. Warmed TIMEIT excludes
    %   input generation, split construction and I/O. Both searches include
    %   final refitting and public result construction. No MATLAB pool is
    %   created. Results remain in artifacts/search_optimization_LABEL.json.
    %
    %   See also benchmarkTuning, patworks.modelSelection.plsPathSearch
    arguments
        options.Sizes {mustBeNumeric,mustBeReal,mustBeFinite,mustBeInteger,mustBePositive} = [20 250;100 1000;1000 3000]
        options.Repeats (1,1) {mustBeNumeric,mustBeReal,mustBeFinite,mustBeInteger,mustBePositive} = 3
        options.Label {mustBeTextScalar} = "path"
    end
    if size(options.Sizes,2)~=2 || any(options.Sizes(:,1)<20 | mod(options.Sizes(:,1),2)~=0) || ...
            any(options.Sizes(:,2)<20)
        error('patworks:benchmark:InvalidSizes','Use even sample counts >=20 and variables >=20.');
    end
    if isempty(regexp(options.Label,'^[A-Za-z0-9_-]+$','once'))
        error('patworks:benchmark:InvalidLabel','Use an alphanumeric, underscore or hyphen label.');
    end
    root = fileparts(fileparts(mfilename('fullpath')));
    oldPath = path; cleanup = onCleanup(@() path(oldPath));
    addpath(root);
    components = 1:6;
    candidates = struct('Scheme',{"sg","snvsg"});
    fullCandidates = expand(candidates,components);
    records = cell(size(options.Sizes,1),1);
    for sizeIndex=1:size(options.Sizes,1)
        n = options.Sizes(sizeIndex,1); p = options.Sizes(sizeIndex,2);
        stream = RandStream('mt19937ar','Seed',2300);
        axis = linspace(900,1700,p);
        peaks = exp(-((axis-[1100;1370;1530])./[38;55;22]).^2);
        concentrations = .3+rand(stream,n,3);
        X = concentrations*peaks+.008*randn(stream,n,p);
        y = concentrations(:,1)+.2*concentrations(:,2)+.005*randn(stream,n,1);
        groups = repelem((1:n/2).',2);
        splits = patworks.modelSelection.makeSplits(n,Method='group',Groups=groups,NumFolds=3);
        runIndependent = @() patworks.modelSelection.gridSearch( ...
            @fullModel,fullCandidates,X,y,Splits=splits);
        runPath = @() patworks.modelSelection.plsPathSearch( ...
            @prefix,candidates,components,X,y,Splits=splits,ModelOptions=struct('Scale',true));
        independent = runIndependent(); reused = runPath();
        scoreError = max(abs(independent.Results.MeanScore-reused.Results.MeanScore));
        predictionError = max(abs(independent.BestCV.OutOfFoldPredictions- ...
            reused.BestCV.OutOfFoldPredictions),[],'all');
        assert(scoreError<1e-10 && predictionError<1e-10 && ...
            independent.BestIndex==reused.BestIndex, ...
            'patworks:benchmark:PathMismatch','Path reuse disagrees with independent fitting.');
        independentTimes = zeros(options.Repeats,1); pathTimes = independentTimes;
        for repeat=1:options.Repeats
            if mod(repeat,2)==1
                independentTimes(repeat) = timeit(runIndependent);
                pathTimes(repeat) = timeit(runPath);
            else
                pathTimes(repeat) = timeit(runPath);
                independentTimes(repeat) = timeit(runIndependent);
            end
        end
        records{sizeIndex} = struct('Samples',n,'Variables',p, ...
            'Candidates',numel(fullCandidates),'PreprocessingCandidates',numel(candidates), ...
            'ComponentChoices',components,'Folds',numel(splits), ...
            'IndependentTimes',independentTimes,'PathTimes',pathTimes, ...
            'IndependentMedian',median(independentTimes),'PathMedian',median(pathTimes), ...
            'MedianSpeedup',median(independentTimes)/median(pathTimes), ...
            'MaxScoreError',scoreError,'MaxOOFPredictionError',predictionError, ...
            'BestIndex',reused.BestIndex,'PathWork',reused.Work);
        fprintf('PLS paths %dx%d: independent %.4fs, path %.4fs; speedup %.2fx\n', ...
            n,p,median(independentTimes),median(pathTimes), ...
            median(independentTimes)/median(pathTimes));
    end
    report = struct('Release',version('-release'),'Threads',maxNumCompThreads, ...
        'Timing','Warmed timeit, alternating independent/path order; data/splits/I-O excluded; final refit included.', ...
        'Label',string(options.Label),'Cases',[records{:}]);
    folder = fullfile(root,'artifacts'); if ~isfolder(folder), mkdir(folder); end
    fileID = fopen(fullfile(folder,"search_optimization_"+options.Label+".json"),'w','n','UTF-8');
    fileCleanup = onCleanup(@() fclose(fileID));
    fprintf(fileID,'%s\n',jsonencode(report,PrettyPrint=true));
end

function step = prefix(settings)
    steps = {};
    if settings.Scheme=="snvsg"
        steps{end+1} = patworks.preprocessing.SNV();
    end
    steps{end+1} = patworks.preprocessing.SavGol(Window=11,PolyOrder=2);
    step = patworks.Pipeline(steps);
end

function model = fullModel(settings)
    model = patworks.Pipeline({prefix(settings), ...
        patworks.regression.PLS(NumComponents=settings.Components)});
end

function result = expand(candidates,components)
    result = repmat(struct('Scheme',"sg",'Components',1),1,numel(candidates)*numel(components));
    for group=1:numel(candidates)
        for componentIndex=1:numel(components)
            row = (group-1)*numel(components)+componentIndex;
            result(row) = struct('Scheme',candidates(group).Scheme,'Components',components(componentIndex));
        end
    end
end
