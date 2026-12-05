function report = benchmarkOptimization(label,options)
    %benchmarkOptimization - Compare optimized code with archived version 0.1
    %   REPORT = benchmarkOptimization(LABEL) alternates warmed TIMEIT
    %   comparisons against the isolated benchmarkReference namespace.
    %   The reference is copied from the sealed 0.1.0 installer, changing
    %   qualified namespace references only. Numerical inputs are shared.
    %
    %   REPORT = benchmarkOptimization(...,Repeats=R,Sizes=S) changes the
    %   paired repetitions and sample/variable sizes. Defaults are three
    %   repetitions at 20x250, 100x1000 and 1000x3000. Comparisons include
    %   complete fits, prediction and whole searches, not startup or I/O.
    %   IncludePath controls the explicit component-path search comparison.
    %
    %   Timing order reverses each round. Raw measurements, medians and
    %   numerical differences are saved; a small ratio is not automatically
    %   interpreted as a meaningful speedup. Host scheduling is uncontrolled.
    %
    %   See also benchmarkTuning, probePLSOptimization,
    %       patworks.modelSelection.plsPathSearch
    arguments
        label {mustBeTextScalar}
        options.Repeats (1,1) {mustBeNumeric,mustBeReal,mustBeFinite,mustBeInteger,mustBePositive} = 3
        options.Sizes {mustBeNumeric,mustBeReal,mustBeFinite,mustBeInteger,mustBePositive} = [20 250;100 1000;1000 3000]
        options.IncludePath (1,1) {mustBeA(options.IncludePath,'logical')} = true
    end
    if isempty(regexp(label,'^[A-Za-z0-9_-]+$','once')) || ...
            ~ismatrix(options.Sizes) || size(options.Sizes,2)~=2 || ...
            any(options.Sizes(:,1)<16 | mod(options.Sizes(:,1),2)~=0) || ...
            any(options.Sizes(:,2)<21)
        error('patworks:benchmark:Options','Use a safe label and valid sample/variable sizes.');
    end
    root = fileparts(fileparts(mfilename('fullpath')));
    oldPath = path; cleanup = onCleanup(@() path(oldPath));
    addpath(root,fullfile(root,'artifacts','optimization_baseline'));
    if isempty(which('benchmarkReference.Pipeline'))
        error('patworks:benchmark:MissingReference','Prepare the archived reference implementation first.');
    end
    records = {};
    for sizeIndex=1:size(options.Sizes,1)
        n = options.Sizes(sizeIndex,1); p = options.Sizes(sizeIndex,2);
        stream = RandStream('mt19937ar','Seed',2300);
        axis = linspace(900,1700,p);
        peaks = exp(-((axis-[1100;1370;1530])./[38;55;22]).^2);
        concentrations = .3+rand(stream,n,3);
        X = concentrations*peaks+.008*randn(stream,n,p);
        y = concentrations(:,1)+.2*concentrations(:,2)+.005*randn(stream,n,1);
        before = @() fitModel('benchmarkReference',X,y,6);
        after = @() fitModel('patworks',X,y,6);
        records{end+1} = measure('PLS fit',before,after,n,p,options.Repeats,@modelSummary);
        fitBefore = before(); fitAfter = after();
        records{end+1} = measure('PLS predict',@() fitBefore.predict(X), ...
            @() fitAfter.predict(X),n,p,options.Repeats,@identity);
        groups = repelem((1:n/2).',2);
        splits = patworks.modelSelection.makeSplits(n,Method='group',Groups=groups,NumFolds=3);
        candidates = struct('Scatter',{"none","none","snv","snv"}, ...
            'Components',{2,4,2,4});
        before = @() runGrid('benchmarkReference',candidates,X,y,splits);
        after = @() runGrid('patworks',candidates,X,y,splits);
        records{end+1} = measure('Generic grid',before,after,n,p,options.Repeats,@searchSummary);
        if options.IncludePath
            prefixes = struct('Scatter',{"none","snv"});
            components = 1:8;
            expanded = repmat(struct('Scatter',"none",'Components',1),1,16);
            for prefix=1:2
                for component=components
                    row = 8*(prefix-1)+component;
                    expanded(row) = struct('Scatter',prefixes(prefix).Scatter,'Components',component);
                end
            end
            before = @() runGrid('benchmarkReference',expanded,X,y,splits);
            after = @() patworks.modelSelection.plsPathSearch( ...
                @(settings) buildPrefix('patworks',settings),prefixes,components, ...
                X,y,Splits=splits,Scoring='rmse');
            records{end+1} = measure('PLS component search',before,after,n,p,options.Repeats,@searchSummary);
        end
        if sizeIndex==size(options.Sizes,1)
            oldMethods = {'scatter.StandardNormalVariate','smooth.SavitzkyGolayFilter', ...
                'scatter.ExtendedMultiplicativeScatterCorrection','smooth.WhittakerSmooth', ...
                'scale.StandardScaler'};
            newMethods = {'preprocessing.SNV','preprocessing.SavGol', ...
                'preprocessing.EMSC','preprocessing.WhittakerFilter', ...
                'preprocessing.StandardScaler'};
            for methodIndex=1:numel(newMethods)
                oldMethod = oldMethods{methodIndex};
                newMethod = newMethods{methodIndex};
                oldArgs = {}; newArgs = {};
                if contains(newMethod,'SavGol')
                    oldArgs={'WindowLength',11,'Polyorder',2};
                    newArgs={'Window',11,'PolyOrder',2};
                end
                if contains(newMethod,'Whittaker')
                    oldArgs={'Lambda',1e4};
                    newArgs={'Lambda',1e4};
                end
                oldConstructor = str2func("benchmarkReference."+oldMethod);
                newConstructor = str2func("patworks."+newMethod);
                oldTemplate = oldConstructor(oldArgs{:}); newTemplate = newConstructor(newArgs{:});
                oldStep = oldTemplate.fit(X); newStep = newTemplate.fit(X);
                records{end+1} = measure(string(newMethod)+" transform", ...
                    @() oldStep.transform(X),@() newStep.transform(X),n,p,options.Repeats,@identity);
            end
            settings = struct('Scatter',"snv",'Components',6);
            oldTemplate = buildPipeline('benchmarkReference',settings);
            newTemplate = buildPipeline('patworks',settings);
            oldPipeline = oldTemplate.fit(X,y); newPipeline = newTemplate.fit(X,y);
            records{end+1} = measure('Pipeline predict',@() oldPipeline.predict(X), ...
                @() newPipeline.predict(X),n,p,options.Repeats,@identity);
        end
    end
    report = struct('Release',version('-release'),'Label',string(label), ...
        'Threads',maxNumCompThreads,'BLAS',version('-blas'),'Cases',[records{:}], ...
        'Timing','Alternating paired warmed timeit; constructors included in fits/searches; setup, startup, I/O and numerical checks excluded.', ...
        'Reference','Version 0.1.0 archive, qualified namespace references changed only.');
    folder = fullfile(root,'artifacts');
    fileID = fopen(fullfile(folder,"optimization_"+string(label)+".json"),'w','n','UTF-8');
    fileCleanup = onCleanup(@() fclose(fileID));
    fprintf(fileID,'%s\n',jsonencode(report,PrettyPrint=true));
end

function result = measure(name,before,after,n,p,repeats,summary)
    old = summary(before()); new = summary(after());
    assert(isequal(size(old),size(new)) && isequal(isfinite(old),isfinite(new)) && ...
        isequal(isnan(old),isnan(new)) && isequal(isinf(old),isinf(new)), ...
        'patworks:benchmark:Shape','Compared outputs differ in shape or finite pattern.');
    finite = isfinite(old);
    maxAbsolute = max(abs(double(old(finite))-double(new(finite))),[],'all');
    if isempty(maxAbsolute), maxAbsolute=0; end
    maxScaled = max(abs(double(old(finite))-double(new(finite)))./(1+abs(double(old(finite)))),[],'all');
    if isempty(maxScaled), maxScaled=0; end
    assert(maxScaled<1e-9,'patworks:benchmark:NumericalChange', ...
        'Numerical disagreement for %s: %.3g.',name,maxScaled);
    oldTimes = zeros(1,repeats); newTimes = oldTimes;
    for repeat=1:repeats
        if mod(repeat,2)==1
            oldTimes(repeat) = timeit(before); newTimes(repeat) = timeit(after);
        else
            newTimes(repeat) = timeit(after); oldTimes(repeat) = timeit(before);
        end
    end
    result = struct('Name',string(name),'Samples',n,'Variables',p, ...
        'ReferenceSeconds',oldTimes,'CurrentSeconds',newTimes, ...
        'MedianReferenceSeconds',median(oldTimes),'MedianCurrentSeconds',median(newTimes), ...
        'Speedup',median(oldTimes)/median(newTimes), ...
        'MaxAbsoluteDifference',maxAbsolute,'MaxScaledDifference',maxScaled);
    fprintf('%s %dx%d: %.5fs -> %.5fs (%.2fx), scaled difference %.3g\n', ...
        name,n,p,result.MedianReferenceSeconds,result.MedianCurrentSeconds,result.Speedup,maxScaled);
end

function fitted = fitModel(namespace,X,y,count)
    if namespace=="patworks"
        constructor = str2func("patworks.regression.PLS");
    else
        constructor = str2func(namespace+".regression.PLSRegression");
    end
    template = constructor(NumComponents=count);
    fitted = template.fit(X,y);
end

function prefix = buildPrefix(namespace,settings)
    pipeline = str2func(namespace+".Pipeline");
    steps = {};
    if namespace=="patworks"
        smooth = str2func("patworks.preprocessing.SavGol");
        scaler = str2func("patworks.preprocessing.StandardScaler");
        if settings.Scatter=="snv"
            snv = str2func("patworks.preprocessing.SNV");
            steps{end+1} = snv();
        end
        steps = [steps {smooth(Window=11,PolyOrder=2),scaler(WithStd=false)}];
    else
        smooth = str2func(namespace+".smooth.SavitzkyGolayFilter");
        scaler = str2func(namespace+".scale.StandardScaler");
        if settings.Scatter=="snv"
            snv = str2func(namespace+".scatter.StandardNormalVariate");
            steps{end+1} = snv();
        end
        steps = [steps {smooth(WindowLength=11,Polyorder=2),scaler(WithStd=false)}];
    end
    prefix = pipeline(steps);
end

function model = buildPipeline(namespace,settings)
    prefix = buildPrefix(namespace,settings);
    if namespace=="patworks"
        constructor = str2func("patworks.regression.PLS");
    else
        constructor = str2func(namespace+".regression.PLSRegression");
    end
    pipeline = str2func(namespace+".Pipeline");
    model = pipeline({prefix,constructor(NumComponents=settings.Components)});
end

function result = runGrid(namespace,candidates,X,y,splits)
    search = str2func(namespace+".modelSelection.gridSearch");
    result = search(@(settings) buildPipeline(namespace,settings), ...
        candidates,X,y,Splits=splits,Scoring='rmse');
end

function values = modelSummary(model)
    names = {'XScores','XWeights','YWeights','XLoadings','YLoadings', ...
        'XRotations','Coef','Intercept','XMean','YMean','XStd','YStd', ...
        'ComponentCoefficients','ExplainedXVarianceRatio','ExplainedYVarianceRatio'};
    values = [];
    for index=1:numel(names)
        part = model.(names{index}); values=[values;part(:)]; %#ok<AGROW>
    end
end

function values = searchSummary(result)
    values = result.Results.MeanScore;
end

function output = identity(input)
    output = input;
end
