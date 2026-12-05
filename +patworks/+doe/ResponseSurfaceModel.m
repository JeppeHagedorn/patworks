classdef ResponseSurfaceModel
    %ResponseSurfaceModel - Retain a native ordinary least-squares surface
    %   OBJ = ResponseSurfaceModel(SCHEMA,RUNS,Y) fits a linear response
    %   surface. Normally construct it with fitResponseSurface.
    %
    %   OBJ = ResponseSurfaceModel(...,Model=M,Terms=T) fits explicit linear,
    %   interactions or quadratic terms. Full column rank is required.
    %   Multiple response columns share the same design matrix.
    %
    %   ResponseSurfaceModel functions:
    %       predict - Predict responses and marginal Student-t intervals
    %
    %   ResponseSurfaceModel properties:
    %       Schema           - Physical factor declaration
    %       Terms            - Independent-basis polynomial exponents
    %       TermNames        - Explicit polynomial term names
    %       Coefficients     - Ordinary least-squares coefficients
    %       DFE              - Residual degrees of freedom
    %       ResidualVariance - Per-response residual variance estimates
    %       Residuals        - Observed minus fitted responses
    %       FittedResponse   - In-sample fitted responses
    %       Rank             - Model matrix rank
    %       ConditionNumber  - Model matrix singular-value condition number
    %       Model            - Declared model family
    %       ModelInfo        - Basis names and omitted mixture references
    %
    %   See also fitResponseSurface, modelMatrix, diagnostics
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
            %   [Y,LOWER,UPPER] = PREDICT(...,Alpha=A,Interval=I) also returns
            %   upper limits. I is mean or prediction and A defaults to .05.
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
                options.Alpha (1,1) {mustBeNumeric,mustBeReal,mustBeFinite, ...
                    mustBePositive,mustBeLessThan(options.Alpha,1)} = .05
                options.Interval {mustBeTextScalar,mustBeMember(options.Interval, ...
                    ["mean","prediction"])} = "mean"
            end
            matrix=patworks.doe.modelMatrix(obj.Schema,runs, ...
                Model=obj.Model,Terms=obj.Terms);
            prediction=matrix*obj.Coefficients;
            leverage=sum((matrix/obj.RFactor).^2,2);
            defined=obj.DFE>0;
            lower=NaN(size(prediction)); upper=lower; critical=NaN;
            if defined
                tail=betaincinv(double(options.Alpha),obj.DFE/2,.5);
                critical=sqrt(obj.DFE*(1/tail-1));
                varianceFactor=leverage+double(string(options.Interval)=="prediction");
                halfWidth=critical*sqrt(varianceFactor*obj.ResidualVariance);
                lower=prediction-halfWidth; upper=prediction+halfWidth;
            end
            details=struct('Leverage',leverage,'DFE',obj.DFE, ...
                'UncertaintyDefined',defined,'Alpha',double(options.Alpha), ...
                'Interval',string(options.Interval),'CriticalValue',critical, ...
                'Assumptions',"Independent homoscedastic Gaussian errors; marginal intervals");
        end
    end
end
