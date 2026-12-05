function report = probePreprocessingOptimization(options)
    %probePreprocessingOptimization - Compare isolated preprocessing kernels
    %   REPORT = probePreprocessingOptimization measures unchanged reference
    %   formulas and proposed candidates with warmed, alternating TIMEIT
    %   order. No production implementation is modified by this probe.
    %
    %   REPORT = probePreprocessingOptimization(Cases=C,Sizes=S,Rounds=R)
    %   selects snv, scale, emsc, whittaker or validation. Sizes contains
    %   sample/variable pairs; defaults are 20x250 and 1000x3000. R defaults
    %   to two. Raw kernels exclude public validation unless named as such.
    %
    %   REPORT = probePreprocessingOptimization(Label=L) changes the output
    %   suffix under artifacts. Input generation, fitted operators, I/O and
    %   comparison are outside measurement. Finite/nonfinite patterns and
    %   scaled errors are checked before each pair is timed.
    %
    %   See also benchmarkTuning, benchmarkPort, timeit
    arguments
        options.Cases = ["snv","scale","emsc","whittaker","validation"]
        options.Sizes {mustBeNumeric,mustBeReal,mustBeFinite,mustBeInteger,mustBePositive} = [20 250;1000 3000]
        options.Rounds (1,1) {mustBeNumeric,mustBeReal,mustBeFinite,mustBeInteger,mustBePositive} = 2
        options.Label {mustBeTextScalar} = "candidates"
    end
    names = string(options.Cases);
    if ~isvector(names) || any(~ismember(names,["snv","scale","emsc","whittaker","validation"])) || ...
            ~ismatrix(options.Sizes) || size(options.Sizes,2)~=2 || ...
            any(options.Sizes(:,2)<3) || isempty(regexp(options.Label,'^[A-Za-z0-9_-]+$','once'))
        error('patworks:probe:Options','Invalid case names, sizes or output label.');
    end
    root = fileparts(fileparts(mfilename('fullpath')));
    stream = RandStream('mt19937ar','Seed',2300);
    records = {};
    for sizeIndex=1:size(options.Sizes,1)
        n=options.Sizes(sizeIndex,1); p=options.Sizes(sizeIndex,2);
        axis=linspace(-1,1,p);
        X=.4+rand(stream,n,3)*exp(-((axis-[-.5;.1;.6])./[.12;.18;.09]).^2) ...
            +.005*randn(stream,n,p);
        if any(names=="snv")
            records{end+1}=measure('SNV mean returned by STD',@() snvReference(X),@() snvCandidate(X),n,p,options.Rounds);
        end
        if any(names=="scale")
            records{end+1}=measure('StandardScaler mean returned by VAR',@() scaleReference(X),@() scaleCandidate(X),n,p,options.Rounds);
        end
        if any(names=="emsc")
            for weighted=[false true]
                weights=ones(1,p);
                if weighted, weights=.5+(axis+1)/4; end
                state=emscState(X,weights);
                kind="unit"; if weighted, kind="weighted"; end
                records{end+1}=measure('EMSC skip unit weights '+kind, ...
                    @() emscReference(X,state),@() emscSkipUnit(X,state),n,p,options.Rounds);
                records{end+1}=measure('EMSC right baseline multiply '+kind, ...
                    @() emscReference(X,state),@() emscRightMultiply(X,state),n,p,options.Rounds);
                records{end+1}=measure('EMSC weighted operator '+kind, ...
                    @() emscReference(X,state),@() emscPreweighted(X,state),n,p,options.Rounds);
            end
        end
        if any(names=="whittaker")
            penalty=patworks.preprocessing.internal.whittakerPenalty(p,"banded");
            lower=chol(1e4*penalty+speye(p),'lower'); upper=lower.';
            weights=ones(p,1);
            records{end+1}=measure('Whittaker skip unit weights', ...
                @() ((upper\(lower\(X.'.*weights))).'), ...
                @() ((upper\(lower\X.')).'),n,p,options.Rounds);
        end
        if any(names=="validation")
            records{end+1}=measure('Single finite scan at unchanged-input boundary', ...
                @() validateTwice(X),@() validateOnce(X),n,p,options.Rounds);
        end
    end
    %% Independent difficult inputs check returned means and constant bounds
    edges={zeros(3,1),ones(3,5),1e12+reshape(1:30,6,5), ...
        [ones(6,1) (1:6).'*1e-12],realmax/32*ones(3,4)};
    edgeReport=cell(numel(edges),1);
    for index=1:numel(edges)
        X=edges{index};
        edgeReport{index}=struct('Size',size(X),'SNV',difference(snvReference(X),snvCandidate(X)), ...
            'Scale',difference(scaleReference(X),scaleCandidate(X)));
    end
    report=struct('Release',version('-release'),'Threads',maxNumCompThreads, ...
        'Rounds',options.Rounds,'Cases',{[records{:}]},'Edges',{[edgeReport{:}]}, ...
        'Notes',"Isolated candidate formulas only; public fit/predict speedups require separate measurement. Weighted-operator/right-multiply candidates may reorder arithmetic.");
    folder=fullfile(root,'artifacts'); if ~isfolder(folder), mkdir(folder); end
    fileID=fopen(fullfile(folder,'preprocessing_optimization_'+string(options.Label)+'.json'),'w','n','UTF-8');
    cleanup=onCleanup(@() fclose(fileID));
    fprintf(fileID,'%s\n',jsonencode(report,PrettyPrint=true));
end

function record=measure(name,reference,candidate,n,p,rounds)
    comparison=difference(reference(),candidate());
    assert(comparison.NonfiniteMatch && comparison.MaxScaledDifference<1e-11, ...
        'patworks:probe:Disagreement','Candidate differs from the reference: %s',name);
    timings=zeros(rounds,2);
    for repeat=1:rounds
        if mod(repeat,2)==1
            timings(repeat,1)=timeit(reference); timings(repeat,2)=timeit(candidate);
        else
            timings(repeat,2)=timeit(candidate); timings(repeat,1)=timeit(reference);
        end
    end
    record=struct('Name',string(name),'Samples',n,'Variables',p, ...
        'ReferenceSeconds',median(timings(:,1)),'CandidateSeconds',median(timings(:,2)), ...
        'Speedup',median(timings(:,1))/median(timings(:,2)), ...
        'RawTimings',timings,'Comparison',comparison);
    fprintf('%s %dx%d: %.3fx (%g -> %g s), scaled error %g\n', ...
        name,n,p,record.Speedup,record.ReferenceSeconds,record.CandidateSeconds,comparison.MaxScaledDifference);
end

function result=difference(reference,candidate)
    finite=isfinite(reference)&isfinite(candidate);
    absolute=abs(reference(finite)-candidate(finite));
    if isempty(absolute), maximum=0; else, maximum=max(absolute); end
    values=reference(finite); scale=max([1;abs(values(:))]);
    result=struct('MaxAbsoluteDifference',maximum,'MaxScaledDifference',maximum/scale, ...
        'NonfiniteMatch',isequal(isnan(reference),isnan(candidate)) && ...
        isequal(isinf(reference),isinf(candidate)) && ...
        isequal(sign(reference(isinf(reference))),sign(candidate(isinf(candidate)))));
end

function Y=snvReference(X)
    spread=std(X,1,2); Y=(X-mean(X,2))./spread;
end

function Y=snvCandidate(X)
    [spread,center]=std(X,1,2); Y=(X-center)./spread;
end

function result=scaleReference(X)
    center=mean(X,1); variance=var(X,1,1); n=size(X,1); mu=mean(X,1);
    constant=variance<=n.*eps.*variance+(n.*mu.*eps).^2;
    scale=sqrt(variance); scale(constant)=1; result=[center;scale];
end

function result=scaleCandidate(X)
    [variance,center]=var(X,1,1); n=size(X,1);
    constant=variance<=n.*eps.*variance+(n.*center.*eps).^2;
    scale=sqrt(variance); scale(constant)=1; result=[center;scale];
end

function state=emscState(X,weights)
    p=size(X,2); axis=linspace(-1,1,p).';
    design=[axis.^(0:2) mean(X,1).'];
    [left,singular,right]=svd(design.*weights(:),'econ');
    singular=diag(singular); right=right(:,1:numel(singular));
    keep=singular>eps*max(size(design))*max(singular);
    operator=(right(:,keep)./singular(keep).')*left(:,keep).';
    state=struct('Weights',weights,'Unit',all(weights==1),'Design',design, ...
        'Operator',operator,'PreweightedOperator',operator.*weights);
end

function Y=emscReference(X,state)
    coefficients=state.Operator*(X.*state.Weights).';
    slopes=coefficients(4,:).'; coefficients(4,:)=0;
    Y=(X-(state.Design*coefficients).')./slopes;
end

function Y=emscSkipUnit(X,state)
    if state.Unit, coefficients=state.Operator*X.';
    else, coefficients=state.Operator*(X.*state.Weights).'; end
    slopes=coefficients(4,:).'; coefficients(4,:)=0;
    Y=(X-(state.Design*coefficients).')./slopes;
end

function Y=emscRightMultiply(X,state)
    coefficients=state.Operator*(X.*state.Weights).';
    slopes=coefficients(4,:).'; coefficients(4,:)=0;
    Y=(X-coefficients.'*state.Design.')./slopes;
end

function Y=emscPreweighted(X,state)
    coefficients=state.PreweightedOperator*X.';
    slopes=coefficients(4,:).'; coefficients(4,:)=0;
    Y=(X-(state.Design*coefficients).')./slopes;
end

function X=validateTwice(X)
    arguments
        X {mustBeNumeric,mustBeReal,mustBeFinite,mustBeNonempty}
    end
    X=patworks.internal.matrix(X);
end

function X=validateOnce(X)
    arguments
        X {mustBeNumeric,mustBeReal,mustBeNonempty}
    end
    X=patworks.internal.matrix(X);
end
