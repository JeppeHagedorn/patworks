function data = plsInnerRelations(model,X,Y,options)
    %plsInnerRelations - Compute observed-response PLS inner-relation scores
    %   DATA = plsInnerRelations(MODEL,X,Y) returns component-wise XScores
    %   and YScores for a fitted continuous PLS model. MODEL may be native
    %   PLS or a fitted pipeline ending with that native model.
    %   Y must contain observed responses in their original input units.
    %
    %   DATA = plsInnerRelations(...,Components=I) selects distinct
    %   one-based components while retaining every preceding deflation.
    %   No supplied model or preprocessing step is fitted or modified.
    %
    %   DATA = plsInnerRelations(...,YScoreMode=MODE) uses "deflated"
    %   (default), "unit-direction", or "projection". The first computes
    %   u_a = F_(a-1)*q_a/(q_a'*q_a), where F is observed Y after fitted
    %   scaling and removal of preceding t*q' terms. Unit-direction divides
    %   by norm(q_a) instead. Projection uses the original response block
    %   and global response rotations without sequential deflation.
    %
    %   DATA = plsInnerRelations(...,Metadata=M) forwards metadata through
    %   a fitted preprocessing prefix. Output Components names the selected
    %   score columns. ResidualYSSBefore and ResidualYSSAfter hold per-row
    %   squared response residual norms in fitted response-block units.
    %
    %   ResponseLoadings are effective native regression loadings, also
    %   retained in RawResponseLoadings. Undefined
    %   fitted components have NaN response scores, ValidComponents=false
    %   and explicit InvalidReasons. Regression-loading scaling absorbs
    %   the inner coefficient, so a calibration slope near one is expected
    %   by construction and does not establish predictive accuracy.
    %
    %   See also PLSInspector, patworks.plotting.ScoresPlot,
    %       patworks.regression.PLS
    arguments
        model
        X {mustBeNumeric,mustBeReal,mustBeFinite,mustBeNonempty}
        Y {mustBeNumeric,mustBeReal,mustBeFinite,mustBeNonempty}
        options.Components = []
        options.YScoreMode {mustBeTextScalar,mustBeMember( ...
            options.YScoreMode,["deflated","unit-direction","direct-scores","projection"])} = "deflated"
        options.Metadata (1,1) {mustBeA(options.Metadata,'struct')} = struct()
    end
    [estimator,prefix] = extractRegression(model);
    X = patworks.internal.matrix(X);
    rows = size(X,1);
    Y = patworks.regression.internal.responseMatrix(Y,rows,estimator.NumTargets);
    X = patworks.outliers.internal.applyPrefix(X,prefix,options.Metadata);
    if size(X,1)~=rows
        error('patworks:inspector:SampleCountChanged', ...
            'Inner relations require a preprocessing prefix that preserves rows.');
    end
    T = double(estimator.transform(X));
    if any(~isfinite(T),'all')
        error('patworks:inspector:NonFiniteScores', ...
            'The fitted model produced nonfinite predictor scores.');
    end
    [scaledY,Q,rawQ,mapResidual] = responseState(estimator,Y);
    count = size(T,2);
    components = selectedComponents(options.Components,count);
    if size(Q,2)~=count
        error('patworks:inspector:InvalidModel', ...
            'The fitted model has inconsistent response loading columns.');
    end
    mode = string(options.YScoreMode);
    lengths = vecnorm(Q,2,1);
    calibrationNorm = vecnorm(double(estimator.XScores),2,1);
    valid = lengths>0 & isfinite(lengths) & calibrationNorm>0;
    if isa(estimator,'patworks.regression.PLS')
        valid = valid & (1:count)<=estimator.MaxStableComponents;
    end
    reasons = repmat("",1,count);
    reasons(~valid) = "The fitted component is unstable or has zero response loading.";
    U = NaN(rows,count);
    before = zeros(rows,count);
    after = zeros(rows,count);
    residual = scaledY;
    for component=1:count
        before(:,component) = sum(residual.^2,2);
        if valid(component) && mode~="projection"
            direction = Q(:,component)/lengths(component);
            U(:,component) = residual*direction;
            if mode=="deflated"
                U(:,component) = U(:,component)/lengths(component);
            end
        end
        residual = residual-T(:,component)*Q(:,component).';
        after(:,component) = sum(residual.^2,2);
    end
    TOut = T;
    if mode=="direct-scores"
        TOut = NaN(size(T));
        TOut(:,valid) = T(:,valid)./calibrationNorm(valid);
    end
    if mode=="projection"
        U = projectResponses(estimator,Y,scaledY,Q);
        U(:,~valid) = NaN;
    end
    if any(~isfinite(U(:,valid)),'all')
        error('patworks:inspector:NonFiniteScores', ...
            'The fitted model produced nonfinite response scores.');
    end
    data = struct('XScores',TOut(:,components),'YScores',U(:,components), ...
        'Components',components,'ValidComponents',valid(components), ...
        'InvalidReasons',reasons(components),'YScoreMode',mode, ...
        'ScoreDefinition',scoreDefinition(mode), ...
        'ResponseLoadings',Q(:,components), ...
        'RawResponseLoadings',rawQ(:,components), ...
        'ResidualYSSBefore',before(:,components), ...
        'ResidualYSSAfter',after(:,components), ...
        'RegressionMapRelativeResidual',mapResidual, ...
        'NumComponentsTotal',count,'NumTargets',estimator.NumTargets);
end

function [estimator,prefix] = extractRegression(model)
    prefix = {};
    if isa(model,'patworks.decomposition.RotatedPredictor')
        rejectRotatedInnerRelations();
    end
    if ~isscalar(model) || ~(isa(model,'patworks.regression.PLS') || ...
            isa(model,'patworks.Pipeline'))
        error('patworks:inspector:InvalidModel', ...
            'Supply a fitted continuous PLS model or compatible pipeline.');
    end
    estimator = model;
    if isa(model,'patworks.Pipeline')
        estimator = model.Steps{end};
        prefix = model.Steps(1:end-1);
    end
    if isa(estimator,'patworks.decomposition.RotatedPredictor')
        rejectRotatedInnerRelations();
    end
    if patworks.outliers.internal.modelKind(estimator)~="pls" || ...
            isa(estimator,'patworks.classification.PLSDA')
        error('patworks:inspector:InvalidModel', ...
            'Inner relations require a continuous-response PLS model.');
    end
    if ~model.IsFitted || ~estimator.IsFitted
        error('patworks:NotFitted','Fit the supplied PLS model first.');
    end
end

function rejectRotatedInnerRelations()
    error('patworks:inspector:RotatedInnerRelations', ...
        'Rotated PLS coordinates have no sequential inner relations. Inspect the original calibrated model instead.');
end

function [scaledY,Q,rawQ,mapResidual] = responseState(estimator,Y)
    rawQ = double(estimator.YLoadings);
    typedY = cast(Y,estimator.DType);
    scaledY = double((typedY-estimator.YMean)./estimator.YStd);
    Q = rawQ;
    regression = (double(estimator.Coef.').*double(estimator.XStd(:)))./ ...
        double(estimator.YStd);
    rotations = double(estimator.XRotations);
    mapResidual = norm(rotations*Q.'-regression,'fro')/max(1,norm(regression,'fro'));
end

function U = projectResponses(estimator,Y,~,~)
    typedY = cast(Y,estimator.DType);
    U = double(((typedY-estimator.YMean)./estimator.YStd)*estimator.YRotations);
end

function components = selectedComponents(components,count)
    if isempty(components)
        components = 1:count;
        return
    end
    if ~isnumeric(components) || ~isreal(components) || ...
            ~isvector(components) || any(~isfinite(components)) || ...
            any(components<1 | components>count | fix(components)~=components) || ...
            numel(unique(components))~=numel(components)
        error('patworks:inspector:InvalidComponent', ...
            'Components must be distinct one-based integers within the fitted model.');
    end
    components = reshape(double(components),1,[]);
end

function definition = scoreDefinition(mode)
    switch mode
        case "deflated"
            definition = "Sequential observed-Y residual projection; regression-loading scaling";
        case "unit-direction"
            definition = "Sequential observed-Y residual projection onto a unit response direction";
        case "direct-scores"
            definition = "Orthonormal Direct-Scores X coordinate (||t_cal||=1) vs unit-direction Y residual (slope = sqrt(SSQ_Y))";
        otherwise
            definition = "Global observed-Y rotation projection; no sequential deflation";
    end
end
