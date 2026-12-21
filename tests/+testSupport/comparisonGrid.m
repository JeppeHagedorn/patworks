function report = comparisonGrid(filename)
%comparisonGrid - Compare PATworks with independent references, per output
%   REPORT = testSupport.comparisonGrid() reads tests/fixtures/
%   independent_grid.json (written by make_independent_grid_fixture.py with
%   the Python standard library) and returns one table row per check:
%   Scenario, Check, MaxAbs (infinity norm of the difference), Relative
%   (MaxAbs over the infinity norm of the reference; zero references and
%   integer supports must match exactly), Agrees (within tolerance),
%   Witness, Passed and Problem (the error, if the calculation failed).
%   Witness rows (MCD-sklearn, MCD-sklearn-center, only in a library grid)
%   record how a randomized third-party search compares: scikit-learn's
%   MinCovDet can stop in a local minimum, so they report Agrees but do not
%   count towards Passed (Passed = Agrees or Witness). The exhaustive
%   optimum (MCD-support, MCD-center) is the reference.
%
%   REPORT = testSupport.comparisonGrid(FILE) reads another grid, such as
%   the optional library_grid.json from the generator's --libraries mode.
%
%   See also IndependentGridTest
    arguments
        filename (1,1) string = fullfile(fileparts(fileparts(mfilename('fullpath'))), ...
            'fixtures','independent_grid.json')
    end
    data = jsondecode(fileread(filename));
    rows = cell(0,8);
    for c = data.cases(:)'
        scenario = string(c.name);
        x = c.x;
        z = c.z;
        y = c.y;
        for key = string(fieldnames(c.filters))'
            filter = patworks.preprocessing.SavGol(Window=7,PolyOrder=3, ...
                PaddingMode=extractBefore(key,strlength(key)),Derivative=str2double(extractAfter(key,strlength(key)-1)));
            check("SG-"+key,@() transform(fit(filter,x),z(1,:)),c.filters.(key)',1e-12)
        end
        for d = 1:2
            filter = patworks.preprocessing.NorrisWilliamsDerivative(Window=3,GapSize=3,Derivative=d);
            ref = {c.first,c.second};
            check("Norris-"+d,@() interior(filter,x,z),ref{d}',1e-12)
        end
        check("SNV",@() transform(fit(patworks.preprocessing.SNV(),x),z),c.snv,1e-12)
        check("MSC",@() transform(fit(patworks.preprocessing.MSC(),x),z),c.msc,1e-12)
        check("detrend",@() transform(fit(patworks.preprocessing.PolynomialBaseline(Order=1),x),z),c.detrend,1e-12)
        check("autoscale",@() transform(fit(patworks.preprocessing.StandardScaler(),x),z),c.autoscale,1e-12)
        check("PCA",@() reconstruct(x,z),c.pca,1e-10)
        check("PCR",@() predict(fit(patworks.regression.PCR(NumComponents=2),x,y),z),c.pcr,1e-10)
        for alg = {1,2,"simpls","dspls"}
            check("PLS-"+string(alg{1}),@() predict(fit(patworks.regression.PLS( ...
                Algorithm=alg{1},NumComponents=2),x,y),z),c.pls,1e-10)
        end
        % With full coverage both robust estimators document a
        % classical fit. This checks that limit without aligning signs.
        check("RobustPCA-alpha1",@() robustReconstruction(x,z),c.pca,1e-10)
        check("RobustPLS-alpha1",@() predict(fit(patworks.regression.RobustPLS( ...
            NumComponents=2,Alpha=1),x,y),z),c.pls,1e-10)
        model = fit(patworks.regression.PLS(NumComponents=2),x,y);
        [~,limits] = patworks.diagnostics.sampleDiagnostics(model,x,Y=y);
        keys = ["T2CalibrationLimit","T2PredictionLimit","QCritical"];
        for i = 1:numel(keys)
            check(keys(i),@() limits.(keys(i)),c.limits(i),1e-10)
        end
        keys = ["rmse","mae","r2","slope","sep","syx"];
        for i = 1:numel(keys)
            check(keys(i),@() patworks.metrics.evaluate(y,c.yhat,Metric=keys(i),SampleWeights=c.w),c.reg(i),1e-12)
        end
        keys = ["accuracy","balancedAccuracy","mcc"];
        for i = 1:numel(keys)
            check(keys(i),@() patworks.metrics.evaluate(c.truth,c.labels,Metric=keys(i),SampleWeights=c.w),c.classification(i),1e-12)
        end
    end
    scenario = "contaminated";
    m = patworks.internal.robust.fastMCD(data.mcd.x,8,500,RandStream('mt19937ar','Seed',319));
    check("MCD-support",@() sort(m.Subset(:)),data.mcd.subset,0)
    check("MCD-center",@() m.RawCenter(:),data.mcd.center,1e-12)
    if isfield(data.mcd,'sklearnSubset')
        check("MCD-sklearn",@() sort(m.Subset(:)),data.mcd.sklearnSubset,0,true)
    end
    if isfield(data.mcd,'sklearnCenter')
        check("MCD-sklearn-center",@() m.RawCenter(:),data.mcd.sklearnCenter,1e-12,true)
    end
    report = cell2table(rows,VariableNames={'Scenario','Check','MaxAbs','Relative', ...
        'Agrees','Witness','Passed','Problem'});

    function check(name,calculate,expected,tol,witness)
        if nargin < 5, witness = false; end
        try
            actual = calculate();
            assert(isequal(size(actual),size(expected)),'Unexpected output dimensions')
            difference = norm(double(actual(:))-expected(:),Inf);
            scale = norm(expected(:),Inf);
            relative = difference / scale;
            if scale == 0 && difference == 0, relative = 0; end
            agrees = isfinite(relative) && relative<=tol;
            rows(end+1,:) = {scenario,name,difference,relative,agrees,witness,agrees||witness,""};
        catch e
            rows(end+1,:) = {scenario,name,NaN,NaN,false,witness,witness,string(e.identifier)+" "+string(e.message)};
        end
    end
end

function result = interior(filter,x,z)
    a = transform(fit(filter,x),z(1,:));
    result = a(3:end-2);
end

function result = reconstruct(x,z)
    obj = fit(patworks.decomposition.PCA(NumComponents=2),x);
    result = inverseTransform(obj,transform(obj,z));
end

function result = robustReconstruction(x,z)
    model = fit(patworks.decomposition.RobustPCA(NumComponents=2,Alpha=1),x);
    result = inverseTransform(model,transform(model,z));
end
