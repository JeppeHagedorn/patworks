function report = probePLSOptimizationMeanReuse(options)
    %probePLSOptimizationMeanReuse - Check combined variance and mean reuse
    %   REPORT = probePLSOptimizationMeanReuse compares complete states
    %   with the preserved original for the same 32 numerical edge cases.
    %   This isolated prototype reuses STD's mean output when scaling.
    %
    %   REPORT = probePLSOptimizationMeanReuse(Measure=true) also alternates
    %   paired warmed timings of carry-only and combined candidates on
    %   1000-by-3000 input. Repeats defaults to three paired measurements.
    %   It does not modify production code or the first probe's report.
    %
    %   See also probePLSOptimization, timeit
    arguments
        options.Measure (1,1) {mustBeA(options.Measure,'logical')} = false
        options.Repeats (1,1) {mustBeNumeric,mustBeReal,mustBeInteger,mustBeFinite,mustBePositive} = 3
    end
    root = fileparts(fileparts(mfilename('fullpath')));
    oldPath = path; cleanup = onCleanup(@() path(oldPath));
    addpath(fullfile(root,'artifacts','optimization_reference'), ...
        fullfile(root,'artifacts','prototypes'));
    warningState = warning('off','patworks:regression:UnstableComponents');
    warningCleanup = onCleanup(@() warning(warningState));
    stream = RandStream('mt19937ar','Seed',2300);
    cases = makePLSOptimizationCases(stream);
    records = repmat(struct('Name',"",'Exact',false),numel(cases),1);
    for index=1:numel(cases)
        c = cases(index);
        expected = fitIKPLSReference(c.X,c.Y,c.Components,c.Scale,c.Algorithm,c.DType);
        actual = fitIKPLSCandidateMean(c.X,c.Y,c.Components,c.Scale,c.Algorithm,c.DType);
        records(index) = struct('Name',c.Name,'Exact',isequaln(expected,actual));
    end
    report = struct('AllStatesExact',all([records.Exact]), ...
        'Correctness',records,'Release',version('-release'), ...
        'Threads',maxNumCompThreads,'Timing',struct());
    destination = fullfile(root,'artifacts','pls_mean_reuse_optimization.json');
    if report.AllStatesExact && options.Measure
        X = randn(stream,1000,3000);
        Y = .3*X(:,1)-.8*X(:,2)+.01*randn(stream,1000,1);
        carry = @() fitIKPLSCandidate(X,Y,6,true,1,'double');
        combined = @() fitIKPLSCandidateMean(X,Y,6,true,1,'double');
        assert(isequaln(carry(),combined()), ...
            'patworks:probe:MeanTimingState','Combined timing-case states differ.');
        carrySeconds = zeros(1,options.Repeats); combinedSeconds = carrySeconds;
        for repeat=1:options.Repeats
            if mod(repeat,2)==1
                carrySeconds(repeat) = timeit(carry);
                combinedSeconds(repeat) = timeit(combined);
            else
                combinedSeconds(repeat) = timeit(combined);
                carrySeconds(repeat) = timeit(carry);
            end
        end
        report.Timing = struct('Samples',1000,'Variables',3000,'Components',6, ...
            'CarrySeconds',carrySeconds,'CombinedSeconds',combinedSeconds, ...
            'MedianCarrySeconds',median(carrySeconds), ...
            'MedianCombinedSeconds',median(combinedSeconds), ...
            'AdditionalSpeedup',median(carrySeconds)/median(combinedSeconds));
    end
    fileID = fopen(destination,'w','n','UTF-8');
    fileCleanup = onCleanup(@() fclose(fileID));
    fprintf(fileID,'%s\n',jsonencode(report,PrettyPrint=true));
    assert(report.AllStatesExact,'patworks:probe:MeanStateChanged', ...
        'STD mean reuse changes at least one complete kernel state; inspect the report.');
    fprintf('Combined mean/variance candidate: %d complete states match exactly.\n',numel(cases));
end
