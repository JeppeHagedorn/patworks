function report=benchmarkModelExpansion(options)
    %benchmarkModelExpansion - Measure compact filters and contributions
    %   REPORT = benchmarkModelExpansion measures fit and out-of-sample transform
    %   separately at 20-by-250, 100-by-1000 and 1000-by-3000 shapes. TIMEIT
    %   provides warmup/repeated timing; data/model construction stays out
    %   of transform timings. These are estimates, not confidence bounds.
    %
    %   OutputFile selects the JSON report location. The local stream used
    %   to generate data does not alter caller randomness. Estimated numeric
    %   filter-state bytes exclude object overhead and are not peak memory.
    %
    %   See also timeit, patworks.preprocessing.GLSW
    arguments
        options.Shapes {mustBeNumeric,mustBeReal,mustBeFinite,mustBeInteger,mustBePositive}=[20 250;100 1000;1000 3000]
        options.OutputFile {mustBeTextScalar}=""
    end
    shapes=double(options.Shapes);
    if ~ismatrix(shapes) || size(shapes,2)~=2 || any(shapes(:,1)<3)
        error('patworks:benchmark:InvalidShapes','Shapes needs N-by-P rows with at least three samples.');
    end
    callerStream=RandStream.getGlobalStream(); callerState=callerStream.State;
    streamCleanup=onCleanup(@() restoreStream(callerStream,callerState)); %#ok<NASGU>
    root=fileparts(fileparts(mfilename('fullpath')));
    results=repmat(emptyResult(),size(shapes,1),1);
    for index=1:size(shapes,1)
        n=shapes(index,1); p=shapes(index,2);
        stream=RandStream('mt19937ar','Seed',2300+index);
        X=randn(stream,n,p);
        nuisance=randn(stream,min(20,n-1),p);
        y=X(:,1)+.3*X(:,min(2,p))+.01*randn(stream,n,1);
        template=patworks.preprocessing.GLSW(Alpha=.3);
        fitted=template.fit(nuisance);
        model=fit(patworks.regression.PLS( ...
            NumComponents=min([5,n-1,p]),Scale=false),X,y);
        contribution=patworks.diagnostics.modelContributions(model,X);
        expectedQ=sum((X-model.inverseTransform(model.transform(X))).^2,2);
        qError=max(abs(contribution.QResiduals-expectedQ));
        assert(qError<1e-7,'patworks:benchmark:NumericalMismatch', ...
            'Contributions must preserve existing native Q values.');
        clear contribution
        row=emptyResult(); row.Samples=n; row.Variables=p;
        row.NuisanceSamples=size(nuisance,1);
        row.RetainedDirections=size(fitted.Basis,2);
        row.NumericFilterStateBytes=8*(numel(fitted.Basis)+numel(fitted.Eigenvalues)+ ...
            numel(fitted.Attenuations)+numel(fitted.Offset));
        row.DenseMatrixBytesForComparison=8*p*p;
        row.NativeFitSeconds=timeit(@() template.fit(nuisance),1);
        row.NativeTransformSeconds=timeit(@() fitted.transform(X),1);
        row.NativeContributionsSeconds=timeit(@() patworks.diagnostics.modelContributions(model,X),1);
        row.ContributionQMaxAbsError=qError;
        results(index)=row;
    end
    report=struct('Passed',true,'MATLABVersion',version, ...
        'DateUTC',string(datetime('now',TimeZone='UTC')), ...
        'TimingMethod',"native fit and out-of-sample transform timeit estimates", ...
        'Results',results, ...
        'MemoryScope',"Numeric retained filter arrays only; dense-matrix bytes are a dimensional comparison, not a measured alternative");
    file=string(options.OutputFile);
    if file=="", file=fullfile(root,'artifacts','model_expansion_benchmark.json'); end
    folder=fileparts(file); if ~isfolder(folder), mkdir(folder); end
    id=fopen(file,'w','n','UTF-8');
    if id<0, error('patworks:benchmark:ReportWriteFailed','Cannot create benchmark report.'); end
    cleanup=onCleanup(@() fclose(id)); %#ok<NASGU>
    fprintf(id,'%s\n',jsonencode(report,PrettyPrint=true));
    disp(results);
end
function row=emptyResult()
    row=struct('Samples',0,'Variables',0,'NuisanceSamples',0, ...
        'RetainedDirections',0,'NumericFilterStateBytes',0, ...
        'DenseMatrixBytesForComparison',0,'NativeFitSeconds',NaN, ...
        'NativeTransformSeconds',NaN,'NativeContributionsSeconds',NaN, ...
        'ContributionQMaxAbsError',NaN);
end
function restoreStream(stream,state)
    stream.State=state;
    RandStream.setGlobalStream(stream);
end
