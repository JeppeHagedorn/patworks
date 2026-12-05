function report = probeScalerBranchOptimization(options)
    %probeScalerBranchOptimization - Compare explicit scaler flag branches
    %   REPORT = probeScalerBranchOptimization measures the current scaler
    %   expression against equivalent mean-only, scale-only and identity
    %   branches. No production implementation is changed by this probe.
    %
    %   REPORT = probeScalerBranchOptimization(Sizes=S,Rounds=R,Label=L)
    %   changes sample/variable pairs, paired rounds and report suffix.
    %   Defaults are 20x250, 1000x3000 and three alternating TIMEIT pairs.
    %   Input generation, fitted statistics and comparisons are not timed.
    %
    %   Bit patterns, including signed zeros, are compared for ordinary
    %   data and extreme finite inputs. Raw identity timing returns a
    %   shared array; public validation cost remains outside these timings.
    %
    %   See also probePreprocessingOptimization, timeit
    arguments
        options.Sizes {mustBeNumeric,mustBeReal,mustBeFinite,mustBeInteger,mustBePositive} = [20 250;1000 3000]
        options.Rounds (1,1) {mustBeNumeric,mustBeReal,mustBeFinite,mustBeInteger,mustBePositive} = 3
        options.Label {mustBeTextScalar} = "candidates"
    end
    if ~ismatrix(options.Sizes) || size(options.Sizes,2)~=2 || ...
            isempty(regexp(options.Label,'^[A-Za-z0-9_-]+$','once'))
        error('patworks:probe:Options','Use N-by-2 sizes and a filename-safe label.');
    end
    stream=RandStream('mt19937ar','Seed',2300);
    flags=[true false;false true;false false;true true];
    names=["mean-only","scale-only","identity","both"];
    records=cell(size(options.Sizes,1)*size(flags,1),1);
    next=0;
    for sizeIndex=1:size(options.Sizes,1)
        n=options.Sizes(sizeIndex,1); p=options.Sizes(sizeIndex,2);
        X=randn(stream,n,p)+linspace(-.5,.5,p);
        [variance,mu]=var(X,1,1);
        spread=sqrt(variance); spread(spread==0)=1;
        for setting=1:size(flags,1)
            withMean=flags(setting,1); withStd=flags(setting,2);
            center=zeros(1,p); scale=ones(1,p);
            if withMean, center=mu; end
            if withStd, scale=spread; end
            reference=@() applyReference(X,center,scale);
            candidate=@() applyCandidate(X,center,scale,withMean,withStd);
            comparison=compareBits(reference(),candidate());
            assert(comparison.BitwiseEqual,'patworks:probe:ScalerMismatch', ...
                'Ordinary %s outputs differ before timing.',names(setting));
            seconds=zeros(options.Rounds,2);
            for repeat=1:options.Rounds
                if mod(repeat,2)==1
                    seconds(repeat,1)=timeit(reference);
                    seconds(repeat,2)=timeit(candidate);
                else
                    seconds(repeat,2)=timeit(candidate);
                    seconds(repeat,1)=timeit(reference);
                end
            end
            next=next+1;
            records{next}=struct('Name',names(setting),'WithMean',withMean, ...
                'WithStd',withStd,'Samples',n,'Variables',p, ...
                'ReferenceSeconds',median(seconds(:,1)), ...
                'CandidateSeconds',median(seconds(:,2)), ...
                'Speedup',median(seconds(:,1))/median(seconds(:,2)), ...
                'RawTimings',seconds,'Comparison',comparison);
            fprintf('Scaler %s %dx%d: %.3fx (%g -> %g s)\n', ...
                names(setting),n,p,records{next}.Speedup, ...
                records{next}.ReferenceSeconds,records{next}.CandidateSeconds);
        end
    end
    %% All flag combinations preserve signed zeros and extreme arithmetic
    negativeZero=-1/Inf;
    subnormal=realmin*eps;
    edge=[0 negativeZero subnormal -subnormal realmin -realmin realmax -realmax; ...
        negativeZero 0 -subnormal subnormal -realmin realmin -realmax realmax];
    mu=[negativeZero negativeZero 0 0 subnormal -subnormal -realmax/2 realmax/2];
    spread=[1 2 .5 4 realmin eps realmax/4 realmax/4];
    edges=cell(size(flags,1),1);
    for setting=1:size(flags,1)
        withMean=flags(setting,1); withStd=flags(setting,2);
        center=zeros(1,size(edge,2)); scale=ones(1,size(edge,2));
        if withMean, center=mu; end
        if withStd, scale=spread; end
        comparison=compareBits(applyReference(edge,center,scale), ...
            applyCandidate(edge,center,scale,withMean,withStd));
        assert(comparison.BitwiseEqual,'patworks:probe:ScalerEdgeMismatch', ...
            'Extreme %s outputs differ.',names(setting));
        edges{setting}=struct('Name',names(setting),'Comparison',comparison);
    end
    report=struct('Release',version('-release'),'Threads',maxNumCompThreads, ...
        'Rounds',options.Rounds,'Cases',{[records{:}]},'Edges',{[edges{:}]}, ...
        'Notes',"Isolated double-precision transform expressions; public validation and fitting excluded. Identity returns the input by shared value, so raw gains are not public-transform gains.");
    root=fileparts(fileparts(mfilename('fullpath')));
    folder=fullfile(root,'artifacts'); if ~isfolder(folder), mkdir(folder); end
    fileID=fopen(fullfile(folder,'scaler_branch_optimization_'+string(options.Label)+'.json'),'w','n','UTF-8');
    cleanup=onCleanup(@() fclose(fileID));
    fprintf(fileID,'%s\n',jsonencode(report,PrettyPrint=true));
end

function Y=applyReference(X,center,scale)
    Y=(X-center)./scale;
end

function Y=applyCandidate(X,center,scale,withMean,withStd)
    if withMean
        if withStd
            Y=(X-center)./scale;
        else
            Y=X-center;
        end
    elseif withStd
        Y=X./scale;
    else
        Y=X;
    end
end

function result=compareBits(reference,candidate)
    finite=isfinite(reference)&isfinite(candidate);
    deltas=abs(reference(finite)-candidate(finite));
    maximum=0; if ~isempty(deltas), maximum=max(deltas); end
    result=struct('BitwiseEqual',isequal(typecast(reference(:),'uint64'), ...
        typecast(candidate(:),'uint64')),'MaxAbsoluteDifference',maximum, ...
        'NaNPatternEqual',isequal(isnan(reference),isnan(candidate)), ...
        'InfinityPatternEqual',isequal(isinf(reference),isinf(candidate)));
end
