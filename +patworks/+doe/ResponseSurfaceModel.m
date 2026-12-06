classdef ResponseSurfaceModel
    %ResponseSurfaceModel - Fitted polynomial response surface with intervals
    %   OBJ = patworks.doe.ResponseSurfaceModel(SCHEMA, RUNS, Y, Model=M)
    %   fits an ordinary least-squares polynomial (via QR) to one or more
    %   response columns. Create it with fitResponseSurface; use predict for
    %   predictions with mean or prediction intervals.
    %
    %   Options:
    %       Model - "linear" (default), "interactions" or "quadratic"
    %       Terms - explicit exponent matrix (see modelMatrix); overrides Model
    %
    %   predict:
    %       [YHAT, LOWER, UPPER, DETAILS] = predict(OBJ, RUNS, Confidence=C,
    %       Interval=I) predicts at a table of physical settings. Interval is
    %       "mean" (default; the fitted mean) or "prediction" (a new single
    %       run); Confidence defaults to 0.95 (Alpha=1-C is a deprecated
    %       alias). DETAILS holds Leverage, DFE, UncertaintyDefined,
    %       Confidence, Alpha and CriticalValue.
    %
    %   Properties:
    %       Coefficients     - one column per response, rows follow TermNames
    %       TermNames, Terms - the model terms
    %       FittedResponse, Residuals - in-sample fit
    %       ResidualVariance - per response (NaN when DFE = 0)
    %       DFE              - residual degrees of freedom
    %       Rank, ConditionNumber, Model, ModelInfo, Schema
    %
    %   Notes:
    %       Intervals are Student-t, per response, and assume independent
    %       Gaussian errors with constant variance. A saturated fit (DFE = 0)
    %       gives NaN intervals. Training residuals are not a validation.
    %
    %   Example:
    %       factors = patworks.doe.FactorSchema(["Temperature","pH"], Bounds=[20 80; 4 8]);
    %       plan = patworks.doe.design(factors, Replicates=2);
    %       runs = plan.PhysicalRuns;
    %       y = 2 + 0.05*runs.Temperature - 0.3*runs.pH + 0.1*sin((1:height(runs)).');
    %       model = patworks.doe.fitResponseSurface(factors, runs, y);
    %       [yhat, lo, hi] = model.predict(runs(1:2,:), Interval="prediction")
    %
    %   See also fitResponseSurface, optimizeCandidates, designSpaceMC
    properties (SetAccess=private)
        Schema % Physical factor declaration
        Terms % Polynomial exponent rows
        TermNames % Explicit term names
        Coefficients % Ordinary least-squares coefficients
        DFE % Residual degrees of freedom
        ResidualVariance % Response-specific residual variance estimates
        Residuals % Observed minus fitted responses
        FittedResponse % In-sample fitted values
        Rank % Number of estimable coefficient terms
        ConditionNumber % Singular-value condition number
        Model % Declared model family
        ModelInfo % Basis and mixture-reference information
    end
    properties (Access=private)
        RFactor % QR factor for leverage and uncertainty calculations
    end
    methods
        function obj=ResponseSurfaceModel(schema,runs,y,options)
            arguments
                schema (1,1) patworks.doe.FactorSchema
                runs {mustBeA(runs,'table')}
                y {mustBeNumeric,mustBeReal,mustBeFinite,mustBeNonempty}
                options.Model {mustBeTextScalar,mustBeMember(options.Model, ...
                    ["linear","interactions","quadratic"])} = "linear"
                options.Terms = []
            end
            if isvector(y) && numel(y)==height(runs), y=y(:); end
            if ~ismatrix(y) || size(y,1)~=height(runs)
                error('patworks:doe:ResponseSize','Supply one finite response row per design run.');
            end
            [matrix,info]=patworks.doe.modelMatrix(schema,runs, ...
                Model=options.Model,Terms=options.Terms);
            [u,r]=qr(matrix,0); singular=svd(matrix);
            modelRank=sum(singular>max(size(matrix))*eps(max([singular;1])));
            if modelRank~=size(matrix,2)
                error('patworks:doe:RankDeficient', ...
                    'Response surface terms are aliased; inspect design diagnostics.');
            end
            coefficients=r\(u.'*double(y));
            fitted=matrix*coefficients; residuals=double(y)-fitted;
            dof=size(matrix,1)-size(matrix,2);
            variance=NaN(1,size(y,2));
            if dof>0, variance=sum(residuals.^2,1)/dof; end
            obj.Schema=schema; obj.Terms=info.Terms; obj.TermNames=info.TermNames;
            obj.Coefficients=coefficients; obj.DFE=dof;
            obj.ResidualVariance=variance; obj.Residuals=residuals;
            obj.FittedResponse=fitted; obj.Rank=modelRank;
            obj.ConditionNumber=singular(1)/singular(end);
            obj.RFactor=r; obj.Model=string(options.Model); obj.ModelInfo=info;
        end

        function [prediction,lower,upper,details]=predict(obj,runs,options)
            %PREDICT - Predict surfaces and marginal response intervals
            %   Y = PREDICT(OBJ,RUNS) predicts at physical factor settings.
            %
            %   [Y,LOWER] = PREDICT(...) also returns lower interval limits.
            %
            %   [Y,LOWER,UPPER] = PREDICT(...,Confidence=C,Interval=I) also
            %   returns upper limits. I is mean or prediction and C defaults
            %   to 0.95. Alpha=A (= 1 - C) is a deprecated alias of Confidence.
            %   Intervals assume independent homoscedastic Gaussian errors;
            %   they are marginal by response, not simultaneous guarantees.
            %
            %   [Y,LOWER,UPPER,DETAILS] = PREDICT(...) also describes leverage,
            %   degrees of freedom and whether uncertainty is defined.
            %
            %   See also fitResponseSurface, diagnostics
            arguments
                obj (1,1) patworks.doe.ResponseSurfaceModel
                runs {mustBeA(runs,'table')}
                options.Confidence (1,1) {mustBeNumeric,mustBeReal,mustBeFinite, ...
                    mustBeGreaterThan(options.Confidence,0),mustBeLessThan(options.Confidence,1)} = .95
                options.Alpha (1,1) {mustBeNumeric,mustBeReal,mustBeFinite, ...
                    mustBePositive,mustBeLessThan(options.Alpha,1)}   % deprecated: 1 - Confidence
                options.Interval {mustBeTextScalar,mustBeMember(options.Interval, ...
                    ["mean","prediction"])} = "mean"
            end
            alpha=.05;   % exactly the earlier default (1-.95 differs by one ulp)
            if options.Confidence~=.95
                alpha=1-double(options.Confidence);
            end
            if isfield(options,'Alpha')
                patworks.internal.deprecationWarning("patworks.doe.ResponseSurfaceModel.predict","Alpha","Confidence (= 1 - Alpha)");
                if options.Confidence~=.95 && abs((1-options.Confidence)-options.Alpha)>eps
                    error('patworks:arguments:AliasConflict', ...
                        'predict: Confidence and its deprecated alias Alpha disagree; use Confidence only.');
                end
                alpha=double(options.Alpha);
            end
            matrix=patworks.doe.modelMatrix(obj.Schema,runs, ...
                Model=obj.Model,Terms=obj.Terms);
            prediction=matrix*obj.Coefficients;
            leverage=sum((matrix/obj.RFactor).^2,2);
            defined=obj.DFE>0;
            lower=NaN(size(prediction)); upper=lower; critical=NaN;
            if defined
                tail=betaincinv(alpha,obj.DFE/2,.5);
                critical=sqrt(obj.DFE*(1/tail-1));
                varianceFactor=leverage+double(string(options.Interval)=="prediction");
                halfWidth=critical*sqrt(varianceFactor*obj.ResidualVariance);
                lower=prediction-halfWidth; upper=prediction+halfWidth;
            end
            details=struct('Leverage',leverage,'DFE',obj.DFE, ...
                'UncertaintyDefined',defined,'Alpha',alpha,'Confidence',1-alpha, ...
                'Interval',string(options.Interval),'CriticalValue',critical, ...
                'Assumptions',"Independent homoscedastic Gaussian errors; marginal intervals");
        end
    end

    methods (Hidden)
        function Rinv = inverseRFactor(obj)
            %inverseRFactor - Inverse of the fitted design's R factor
            %   RINV = inverseRFactor(OBJ) returns inv(R) from the QR
            %   decomposition of the training model matrix, so that
            %   inv(X'*X) = RINV*RINV' and the leverage of a row x is
            %   ||x*RINV||^2 (used by designSpaceMC).
            if isempty(obj.RFactor) || size(obj.RFactor, 1) ~= size(obj.RFactor, 2)
                error('patworks:doe:MissingRFactor', ...
                    'The model has no stored R factor; refit it with fitResponseSurface.');
            end
            Rinv = obj.RFactor \ eye(size(obj.RFactor));
        end
    end
end
