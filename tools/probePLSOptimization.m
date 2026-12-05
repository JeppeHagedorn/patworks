function report = probePLSOptimization(options)
    %probePLSOptimization - Compare isolated PLS kernels and paired timings
    %   REPORT = probePLSOptimization checks complete kernel states against
    %   the preserved original, including NaN/Inf locations and precision.
    %   It then alternates warmed TIMEIT measurements of both kernels.
    %
    %   REPORT = probePLSOptimization(Measure=false) runs correctness only.
    %   Sizes selects rows/variables; Repeats defaults to three paired runs.
    %   The probe uses local randomness and does not modify native source.
    %
    %   See also timeit, patworks.regression.PLS
    arguments
        options.Measure (1,1) {mustBeA(options.Measure,'logical')} = true
        options.Sizes {mustBeNumeric,mustBeReal,mustBeInteger,mustBeFinite,mustBePositive} = [20 250;100 1000;1000 3000]
        options.Repeats (1,1) {mustBeNumeric,mustBeReal,mustBeInteger,mustBeFinite,mustBePositive} = 3
    end
    if ~ismatrix(options.Sizes) || size(options.Sizes,2)~=2
        error('patworks:probe:InvalidSizes','Sizes must have sample/variable columns.');
    end
    root = fileparts(fileparts(mfilename('fullpath')));
    oldPath = path;
    pathCleanup = onCleanup(@() path(oldPath));
    addpath(fullfile(root,'artifacts','optimization_reference'), ...
        fullfile(root,'artifacts','prototypes'));
    warningState = warning('off','patworks:regression:UnstableComponents');
    warningCleanup = onCleanup(@() warning(warningState));
    stream = RandStream('mt19937ar','Seed',2300);
    cases = makeCases(stream);
    correctness = repmat(struct('Name',"",'Exact',false,'MaxAbsoluteDifference',NaN), ...
        numel(cases),1);
    for index=1:numel(cases)
        c = cases(index);
        original = fitIKPLSReference(c.X,c.Y,c.Components,c.Scale,c.Algorithm,c.DType);
        candidate = fitIKPLSCandidate(c.X,c.Y,c.Components,c.Scale,c.Algorithm,c.DType);
        correctness(index).Name = c.Name;
        correctness(index).Exact = isequaln(original,candidate);
        correctness(index).MaxAbsoluteDifference = maxDifference(original,candidate);
        assert(correctness(index).Exact,'patworks:probe:PLSStateChanged', ...
            'Complete kernel states differ for %s; maximum difference %.4g.', ...
            c.Name,correctness(index).MaxAbsoluteDifference);
    end
    records = cell(size(options.Sizes,1),1);
    if options.Measure
        for index=1:size(options.Sizes,1)
            n = options.Sizes(index,1); p = options.Sizes(index,2);
            X = randn(stream,n,p);
            Y = .3*X(:,1)-.8*X(:,2)+.01*randn(stream,n,1);
            reference = @() fitIKPLSReference(X,Y,6,true,1,'double');
            candidate = @() fitIKPLSCandidate(X,Y,6,true,1,'double');
            assert(isequaln(reference(),candidate()), ...
                'patworks:probe:PLSTimingInput','Timing-case states differ.');
            before = zeros(1,options.Repeats); after = before;
            for repeat=1:options.Repeats
                if mod(repeat,2)==1
                    before(repeat) = timeit(reference);
                    after(repeat) = timeit(candidate);
                else
                    after(repeat) = timeit(candidate);
                    before(repeat) = timeit(reference);
                end
            end
            records{index} = struct('Samples',n,'Variables',p,'Components',6, ...
                'ReferenceSeconds',before,'CandidateSeconds',after, ...
                'MedianReferenceSeconds',median(before), ...
                'MedianCandidateSeconds',median(after), ...
                'Speedup',median(before)/median(after));
            fprintf('PLS kernel %dx%d: %.4fs -> %.4fs (%.2fx)\n', ...
                n,p,median(before),median(after),median(before)/median(after));
        end
        records = [records{:}];
    else
        records = struct([]);
    end
    report = struct('Release',version('-release'),'Threads',maxNumCompThreads, ...
        'Correctness',correctness,'AllStatesExact',all([correctness.Exact]), ...
        'Cases',records,'TimingMethod', ...
        'Alternating warmed timeit; construction, paired state checks and I/O excluded.');
    destination = fullfile(root,'artifacts','pls_kernel_optimization.json');
    fileID = fopen(destination,'w','n','UTF-8');
    fileCleanup = onCleanup(@() fclose(fileID));
    fprintf(fileID,'%s\n',jsonencode(report,PrettyPrint=true));
    fprintf('%d complete-state comparisons passed exactly.\n',numel(cases));
end

function cases = makeCases(stream)
    prototype = struct('Name',"",'X',[],'Y',[],'Components',4, ...
        'Scale',true,'Algorithm',1,'DType','double');
    cases = repmat(prototype,0,1);
    X = randn(stream,32,12); Y = X(:,1:3)*[.2 -.6;.4 .2;-.5 .7]+.02*randn(stream,32,2);
    for algorithm=[1 2]
        for scale=[false true]
            for type=["double","single"]
                c = prototype;
                c.Name = "random_a"+algorithm+"_s"+scale+"_"+type;
                c.X = X; c.Y = Y; c.Algorithm = algorithm;
                c.Scale = scale; c.DType = char(type);
                cases(end+1,1) = c;
                c.Name = "more_responses_a"+algorithm+"_s"+scale+"_"+type;
                c.X = X(:,1:3); c.Y = [Y X(:,1:3)]; c.Components = 3;
                cases(end+1,1) = c;
            end
        end
    end
    for algorithm=[1 2]
        for type=["double","single"]
            c = prototype; c.Algorithm = algorithm; c.DType = char(type);
            c.Name = "offset_a"+algorithm+"_"+type;
            c.X = 1e5+X; c.Y = 1e4+Y; cases(end+1,1) = c;
            c.Name = "rank_one_a"+algorithm+"_"+type;
            c.X = (1:32).'*[1 2 3 4]; c.Y = 2*(1:32).';
            c.Components = 4; cases(end+1,1) = c;
            c.Name = "constant_y_a"+algorithm+"_"+type;
            c.X = X; c.Y = repmat([2 3],32,1); cases(end+1,1) = c;
            c.Name = "constant_x_a"+algorithm+"_"+type;
            c.X = ones(32,4); c.Y = Y; cases(end+1,1) = c;
        end
    end
end

function difference = maxDifference(original,candidate)
    difference = 0;
    names = fieldnames(original);
    for index=1:numel(names)
        left = double(original.(names{index}));
        right = double(candidate.(names{index}));
        finite = isfinite(left) & isfinite(right);
        if any(finite,'all')
            difference = max(difference,max(abs(left(finite)-right(finite))));
        end
        if ~isequal(isnan(left),isnan(right)) || ~isequal(isinf(left),isinf(right))
            difference = Inf;
        end
    end
end
