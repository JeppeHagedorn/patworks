classdef ResponseSurfaceModel
    %ResponseSurfaceModel - Fitted polynomial response surface with intervals
    %   OBJ = patworks.doe.ResponseSurfaceModel(SCHEMA, RUNS, Y, Model=M)
    %   fits an ordinary least-squares polynomial (via QR) to one or more
    %   response columns. Create it with fitResponseSurface; use analyze for
    %   the analysis of variance, and predict for predictions with mean or
    %   prediction intervals.
    %
    %   Options:
    %       Model - "linear" (default), "interactions", "quadratic" or
    %               "purequadratic" (linear terms and squares, no products)
    %       Terms - explicit exponent matrix (see modelMatrix); overrides Model
    %       WholePlots, Blocks, BlockEffects - whole plots and blocks of the
    %               runs, as in fitResponseSurface
    %
    %   predict:
    %       [YHAT, LOWER, UPPER, DETAILS] = predict(OBJ, RUNS, Confidence=C,
    %       Interval=I) predicts at a table of physical settings. Interval is
    %       "mean" (default; the fitted mean) or "prediction" (a new single
    %       run); Confidence defaults to 0.95. DETAILS holds Leverage, DFE,
    %       UncertaintyDefined, Confidence, Alpha (= 1 - Confidence),
    %       CriticalValue and StandardError.
    %
    %   analyze:
    %       RESULT = analyze(OBJ, Confidence=C, SumOfSquares=S,
    %       ResponseNames=N) returns the coefficient table, the analysis of
    %       variance with lack of fit, and fit statistics such as R2 and
    %       predicted R2. See help patworks.doe.ResponseSurfaceModel.analyze.
    %
    %   Properties:
    %       Coefficients     - one column per response, rows follow TermNames
    %       TermNames, Terms - the model terms
    %       FittedResponse, Residuals - in-sample fit
    %       ResidualVariance - per response (NaN when DFE = 0); the
    %                          run-to-run variance with whole plots or random
    %                          blocks
    %       DFE              - residual degrees of freedom; NaN with whole plots
    %                          or random blocks, where they differ by term
    %       CoefficientStandardError, CoefficientDFE - standard error of every
    %                          coefficient and the degrees of freedom of its t
    %                          distribution; same size as Coefficients
    %       ErrorStructure   - Type ("independent", "fixed-blocks" or "mixed"),
    %                          BlockEffects, and WholePlots and Blocks numbered
    %                          in order of first appearance
    %       VarianceComponents - for whole plots or random blocks a table with
    %                          Response, Component ("Block", "WholePlot",
    %                          "Run"), Variance, DegreesOfFreedom and AtZero
    %       BlockCoefficients - effect of every fixed block, one row per block;
    %                          they add up to zero
    %       Runs             - the physical settings of the fit, one row per run
    %       Rank, ConditionNumber, Model, ModelInfo, Schema
    %
    %   Notes:
    %       Intervals are Student-t, per response, and assume Gaussian errors
    %       with constant variance, independent between runs unless WholePlots
    %       or random Blocks are given. A saturated fit (DFE = 0) gives NaN
    %       intervals. Training residuals are not a validation.
    %       With fixed blocks FittedResponse includes the block effects, and
    %       predict returns the average over the blocks. With whole plots or
    %       random blocks both are the fitted mean, without the estimated
    %       shifts of single plots or blocks. fitResponseSurface describes the
    %       method.
    %
    %   References:
    %       Box, G.E.P. and Wilson, K.B. (1951). On the experimental attainment
    %         of optimum conditions. J. R. Stat. Soc. B 13, 1-45.
    %       Myers, R.H., Montgomery, D.C. and Anderson-Cook, C.M. (2016).
    %         Response Surface Methodology, 4th ed. Wiley.
    %       Kenward, M.G. and Roger, J.H. (1997). Small sample inference for
    %         fixed effects from restricted maximum likelihood. Biometrics 53,
    %         983-997.
    %
    %   Example:
    %       factors = patworks.doe.FactorSchema(["Temperature","pH"], Bounds=[20 80; 4 8]);
    %       plan = patworks.doe.design(factors, Replicates=2);
    %       runs = plan.PhysicalRuns;
    %       y = 2 + 0.05*runs.Temperature - 0.3*runs.pH + 0.1*sin((1:height(runs)).');
    %       model = patworks.doe.fitResponseSurface(factors, runs, y);
    %       [yhat, lo, hi] = model.predict(runs(1:2,:), Interval="prediction")
    %       result = model.analyze();
    %       result.Anova
    %       result.Statistics
    %
    %   See also fitResponseSurface, optimizeCandidates, designSpaceMC
    properties (SetAccess=private)
        Schema % Physical factor declaration
        Terms % Polynomial exponent rows
        TermNames % Explicit term names
        Coefficients % Fitted coefficients, one column per response
        DFE % Residual degrees of freedom; NaN where they differ by term
        ResidualVariance % Response-specific residual (run-to-run) variances
        Residuals % Observed minus fitted responses
        FittedResponse % In-sample fitted values
        Rank % Number of estimable coefficient terms
        ConditionNumber % Singular-value condition number
        Model % Declared model family
        ModelInfo % Basis and mixture-reference information
        Runs = [] % Physical settings of the fit; [] in models saved by 1.2.0
        % Stated whole plots and blocks. The defaults also serve models that
        % were saved before these properties existed.
        ErrorStructure = struct('Type',"independent",'WholePlots',zeros(0,1), ...
            'Blocks',zeros(0,1),'BlockEffects',"none")
        VarianceComponents = table() % REML variances (whole plots, random blocks)
        BlockCoefficients = [] % Effects of fixed blocks; they add up to zero
    end
    properties (Dependent,SetAccess=private)
        CoefficientStandardError % Standard errors, one column per response
        CoefficientDFE % Degrees of freedom of every standard error
    end
    properties (Access=private)
        RFactor % QR factor for leverage and uncertainty calculations
        Mixed = [] % fitVarianceComponents result, one element per response
    end
    methods
        function obj=ResponseSurfaceModel(schema,runs,y,options)
            arguments
                schema (1,1) patworks.doe.FactorSchema
                runs {mustBeA(runs,'table')}
                y {mustBeNumeric,mustBeReal,mustBeFinite,mustBeNonempty}
                options.Model {mustBeTextScalar,mustBeMember(options.Model, ...
                    ["linear","interactions","quadratic","purequadratic"])} = "linear"
                options.Terms = []
                options.WholePlots = []
                options.Blocks = []
                options.BlockEffects {mustBeTextScalar,mustBeMember(options.BlockEffects, ...
                    ["fixed","random"])} = "fixed"
            end
            if isvector(y) && numel(y)==height(runs), y=y(:); end
            if ~ismatrix(y) || size(y,1)~=height(runs)
                error('patworks:doe:ResponseSize','Supply one finite response row per design run.');
            end
            [matrix,info]=patworks.doe.modelMatrix(schema,runs, ...
                Model=options.Model,Terms=options.Terms);
            [termRank,~,singular]=patworks.doe.internal.modelRank(matrix,schema);
            if termRank~=size(matrix,2)
                error('patworks:doe:RankDeficient', ...
                    'Response surface terms are aliased; inspect design diagnostics.');
            end
            [u,r]=qr(matrix,0);
            coefficients=r\(u.'*double(y));
            fitted=matrix*coefficients; residuals=double(y)-fitted;
            dof=size(matrix,1)-size(matrix,2);
            variance=NaN(1,size(y,2));
            if dof>0, variance=sum(residuals.^2,1)/dof; end
            obj.Schema=schema; obj.Runs=runs; obj.Terms=info.Terms; obj.TermNames=info.TermNames;
            obj.Coefficients=coefficients; obj.DFE=dof;
            obj.ResidualVariance=variance; obj.Residuals=residuals;
            obj.FittedResponse=fitted; obj.Rank=termRank;
            obj.ConditionNumber=singular(1)/singular(end);
            obj.RFactor=r; obj.Model=string(options.Model); obj.ModelInfo=info;
            obj=fitErrorStructure(obj,matrix,double(y),options);
        end

        function value=get.CoefficientStandardError(obj)
            [value,~]=coefficientUncertainty(obj);
        end

        function value=get.CoefficientDFE(obj)
            [~,value]=coefficientUncertainty(obj);
        end

        function [prediction,lower,upper,details]=predict(obj,runs,options)
            %PREDICT - Predict surfaces and marginal response intervals
            %   Y = PREDICT(OBJ,RUNS) predicts at physical factor settings.
            %
            %   [Y,LOWER] = PREDICT(...) also returns lower interval limits.
            %
            %   [Y,LOWER,UPPER] = PREDICT(...,Confidence=C,Interval=I) also
            %   returns upper limits. I is mean or prediction and C defaults
            %   to 0.95.
            %
            %   [...] = PREDICT(...,Interval="prediction",NumNewRuns=M) returns
            %   the interval for the average of M new runs at each setting
            %   (default 1: a single new run). Use it to judge confirmation
            %   runs. M above 1 needs Interval="prediction".
            %
            %   Intervals assume homoscedastic Gaussian errors, independent
            %   unless the model was fitted with whole plots or random blocks;
            %   they are marginal by response, not simultaneous guarantees.
            %
            %   With fixed blocks the predictions are for an average block.
            %   With whole plots or random blocks a prediction interval is for
            %   a run in a new whole plot and a new block. The M runs of
            %   NumNewRuns then share that whole plot and that block.
            %
            %   [Y,LOWER,UPPER,DETAILS] = PREDICT(...) also describes leverage,
            %   standard errors, degrees of freedom, critical values and
            %   whether uncertainty is defined. With whole plots or random
            %   blocks these have one column per response, and one row per
            %   setting except for UncertaintyDefined.
            %
            %   See also fitResponseSurface, diagnostics
            arguments
                obj (1,1) patworks.doe.ResponseSurfaceModel
                runs {mustBeA(runs,'table')}
                options.Confidence (1,1) {mustBeNumeric,mustBeReal,mustBeFinite, ...
                    mustBeGreaterThan(options.Confidence,0),mustBeLessThan(options.Confidence,1)} = .95
                options.Interval {mustBeTextScalar,mustBeMember(options.Interval, ...
                    ["mean","prediction"])} = "mean"
                options.NumNewRuns (1,1) {mustBeNumeric,mustBeReal,mustBeFinite, ...
                    mustBeInteger,mustBePositive} = 1
            end
            numNewRuns=double(options.NumNewRuns);
            if string(options.Interval)=="mean"
                if numNewRuns>1
                    error('patworks:doe:NewRuns', ...
                        ['NumNewRuns needs Interval="prediction": the interval for the ' ...
                        'fitted mean does not depend on new runs.']);
                end
                numNewRuns=0;
            end
            alpha=.05;   % exactly the earlier default (1-.95 differs by one ulp)
            if options.Confidence~=.95
                alpha=1-double(options.Confidence);
            end
            matrix=patworks.doe.modelMatrix(obj.Schema,runs, ...
                Model=obj.Model,Terms=obj.Terms);
            prediction=matrix*obj.Coefficients;
            if obj.ErrorStructure.Type=="mixed"
                [lower,upper,details]=mixedIntervals(obj,matrix,prediction,alpha, ...
                    string(options.Interval),numNewRuns);
                return
            end
            leverage=sum((matrix/obj.RFactor).^2,2);
            defined=obj.DFE>0;
            lower=NaN(size(prediction)); upper=lower; critical=NaN; standardError=lower;
            if defined
                tail=betaincinv(alpha,obj.DFE/2,.5);
                critical=sqrt(obj.DFE*(1/tail-1));
                varianceFactor=leverage;
                if numNewRuns>0, varianceFactor=leverage+1/numNewRuns; end
                standardError=sqrt(varianceFactor*obj.ResidualVariance);
                halfWidth=critical*standardError;
                lower=prediction-halfWidth; upper=prediction+halfWidth;
            end
            assumptions="Independent homoscedastic Gaussian errors; marginal intervals";
            if obj.ErrorStructure.Type=="fixed-blocks"
                assumptions="Fixed block effects; independent homoscedastic Gaussian errors; "+ ...
                    "marginal intervals; predictions for an average block";
            end
            if numNewRuns>1
                assumptions=assumptions+sprintf("; prediction interval for the average of %d runs",numNewRuns);
            end
            details=struct('Leverage',leverage,'DFE',obj.DFE, ...
                'UncertaintyDefined',defined,'Alpha',alpha,'Confidence',1-alpha, ...
                'Interval',string(options.Interval),'CriticalValue',critical, ...
                'Assumptions',assumptions,'StandardError',standardError);
        end

        function result=analyze(obj,options)
            %ANALYZE - Coefficient table, analysis of variance and fit statistics
            %   RESULT = ANALYZE(OBJ) shows which terms matter, whether the
            %   model describes the runs, and how well it may predict.
            %
            %   RESULT = ANALYZE(OBJ,Name=Value) sets options:
            %       Confidence    - level of the coefficient intervals
            %                       (default 0.95)
            %       SumOfSquares  - "partial" (default; every term adjusted for
            %                       the others, type III) or "sequential" (for
            %                       the terms before it, type I)
            %       ResponseNames - one name per response (default "Y1",
            %                       "Y2", ...)
            %
            %   RESULT is a struct. Its tables have the rows of the first
            %   response, then those of the second, and so on.
            %       Coefficients - Response, Term, Estimate, StandardError,
            %                      DFE, tStatistic, pValue, Lower, Upper and
            %                      VIF (variance inflation factor, 1 for a term
            %                      without correlation to the others; NaN for
            %                      the intercept, in a model without intercept,
            %                      and with whole plots or random blocks)
            %       Blending     - for mixtures: the coefficients of Scheffe,
            %                      one per part and per pair of parts. That of a
            %                      part is the prediction for the pure part,
            %                      with the other factors at the middle of
            %                      their bounds and categories at their first
            %                      label; it has no test against zero.
            %                      Otherwise no rows
            %       Anova        - Response, RowType, Source, DF,
            %                      DenominatorDF, SumSq, MeanSq, F and pValue.
            %                      RowType is "blocks", "model", "term",
            %                      "residual", "lack-of-fit", "pure-error" or
            %                      "total". Select rows by it, since a factor
            %                      may be called Model or Total
            %       Statistics   - Response, NumRuns, DFE, ResidualSD, R2,
            %                      AdjustedR2, PredictedR2, PRESS, LackOfFitP
            %                      and TotalCorrected. R2 is NaN if the response
            %                      has no variation to explain, such as a
            %                      constant one
            %       SumOfSquares, Confidence - as used
            %       Notes        - string column: the assumption about the
            %                      errors, and what to mind in these tables
            %
            %   A term is a factor, a product or a power. The labels of a
            %   category, and the parts of a mixture, share one row of Anova.
            %   That row does not depend on which label comes first or which
            %   part comes last; the coefficients do. With products in the
            %   model their p-values can therefore differ from Anova. For a
            %   mixture read Blending and Anova.
            %
            %   Lack of fit compares the residuals with the scatter of
            %   repeated runs: a small pValue means that the model misses
            %   something. It needs repeated settings. Predicted R2 comes from
            %   PRESS, the squared errors when every run is left out in turn;
            %   it can be negative. Without an intercept Total and R2 are not
            %   corrected for the mean (TotalCorrected is false).
            %
            %   Values that the runs cannot give are NaN, and Notes says why. A
            %   saturated model, or one that fits a response exactly, has no
            %   estimate of the error and so no standard errors or tests.
            %
            %   With fixed blocks all terms are adjusted for the blocks and R2
            %   refers to the variation inside the blocks. Block effects are
            %   taken to add to those of the factors, as in the fit. Settings
            %   repeated in different blocks therefore count as repeats for
            %   the pure error, after the block effects are removed (Gilmour
            %   and Trinca, 2000).
            %
            %   With whole plots or random blocks Anova has the F tests of the
            %   terms by the method of Kenward and Roger, each with its own
            %   DenominatorDF: few for a factor that is hard to change, more
            %   for the others. There are no sums of squares; R2, PRESS, lack
            %   of fit and VIF are NaN, and "sequential" is not available.
            %
            %   References:
            %       Allen, D.M. (1974). The relationship between variable
            %         selection and data augmentation and a method for
            %         prediction. Technometrics 16, 125-127.
            %       Draper, N.R. and Smith, H. (1998). Applied Regression
            %         Analysis, 3rd ed. Wiley.
            %       Gilmour, S.G. and Trinca, L.A. (2000). Some practical
            %         advice on polynomial regression analysis from blocked
            %         response surface designs. Commun. Stat. Theory Methods
            %         29, 2157-2180.
            %       Marquardt, D.W. (1970). Generalized inverses, ridge
            %         regression, biased linear estimation, and nonlinear
            %         estimation. Technometrics 12, 591-612.
            %       Scheffe, H. (1958). Experiments with mixtures. J. R. Stat.
            %         Soc. B 20, 344-360.
            %       Searle, S.R. (1971). Linear Models. Wiley.
            %
            %   Example:
            %       factors = patworks.doe.FactorSchema(["Temperature","pH"], ...
            %           Bounds=[20 80; 4 8]);
            %       plan = patworks.doe.design(factors, Replicates=2);
            %       runs = plan.PhysicalRuns;
            %       y = 2 + 0.05*runs.Temperature - 0.3*runs.pH + ...
            %           0.1*sin((1:height(runs)).');
            %       model = patworks.doe.fitResponseSurface(factors, runs, y);
            %       result = model.analyze(ResponseNames="Yield");
            %       result.Anova
            %       result.Notes
            %
            %   See also fitResponseSurface, predict
            arguments
                obj (1,1) patworks.doe.ResponseSurfaceModel
                options.Confidence (1,1) {mustBeNumeric,mustBeReal,mustBeFinite, ...
                    mustBeGreaterThan(options.Confidence,0),mustBeLessThan(options.Confidence,1)} = .95
                options.SumOfSquares {mustBeTextScalar,mustBeMember(options.SumOfSquares, ...
                    ["partial","sequential"])} = "partial"
                options.ResponseNames {mustBeText} = strings(1,0)
            end
            patworks.doe.internal.requireRuns(obj.Runs,size(obj.Residuals,1));
            numResponses=size(obj.Coefficients,2);
            names=reshape(string(options.ResponseNames),1,[]);
            if isempty(names), names="Y"+(1:numResponses); end
            if numel(names)~=numResponses || any(ismissing(names))
                error('patworks:doe:ResponseSize', ...
                    'ResponseNames needs one name per response (%d).',numResponses);
            end
            alpha=.05;   % as in predict
            if options.Confidence~=.95, alpha=1-double(options.Confidence); end
            result=patworks.doe.internal.analysisTables(obj,alpha, ...
                string(options.SumOfSquares),names);
        end
    end

    methods (Hidden)
        function Rinv = inverseRFactor(obj)
            %inverseRFactor - Inverse of the fitted design's R factor
            %   RINV = inverseRFactor(OBJ) returns inv(R) from the QR
            %   decomposition of the training model matrix, so that
            %   inv(X'*X) = RINV*RINV' and the leverage of a row x is
            %   ||x*RINV||^2 (used by designSpaceMC). With fixed blocks it
            %   allows for the estimated block effects.
            if obj.ErrorStructure.Type=="mixed"
                error('patworks:doe:MixedModelNotSupported', ...
                    ['A model with whole plots or random blocks has no single residual ' ...
                    'variance and therefore no R factor.']);
            end
            if isempty(obj.RFactor) || size(obj.RFactor, 1) ~= size(obj.RFactor, 2)
                error('patworks:doe:MissingRFactor', ...
                    'The model has no stored R factor; refit it with fitResponseSurface.');
            end
            Rinv = obj.RFactor \ eye(size(obj.RFactor));
        end

        function [estimate,standardError,df]=contrast(obj,C,response)
            %contrast - Estimate linear combinations of the coefficients
            %   [E,SE,DF] = contrast(OBJ,C,RESPONSE) returns for every row c of
            %   C the estimate c*b of response number RESPONSE, its standard
            %   error and its degrees of freedom. C has one column per term.
            if obj.ErrorStructure.Type=="mixed"
                fit=obj.Mixed(response);
                [estimate,standardError,df]= ...
                    patworks.doe.internal.mixedContrast(fit,withoutBlocks(C,fit),0);
                return
            end
            estimate=C*obj.Coefficients(:,response);
            standardError=sqrt(sum((C/obj.RFactor).^2,2)*obj.ResidualVariance(response));
            df=repmat(obj.DFE,size(C,1),1);
        end

        function [F,dfNum,dfDen,p,scale]=contrastTest(obj,C,response)
            %contrastTest - Joint F test of several contrasts
            %   [F,DFNUM,DFDEN,P,SCALE] = contrastTest(OBJ,C,RESPONSE) tests
            %   that C*b is zero for response number RESPONSE. The rows of C
            %   are linearly independent. SCALE is the factor of Kenward and
            %   Roger (1997) that F contains, 1 without whole plots or random
            %   blocks. F and P are NaN when the uncertainty is not defined.
            if obj.ErrorStructure.Type=="mixed"
                fit=obj.Mixed(response);
                [F,dfNum,dfDen,scale]= ...
                    patworks.doe.internal.mixedContrastTest(fit,withoutBlocks(C,fit));
            else
                [~,T]=qr((C/obj.RFactor).',0);
                standardized=T.'\(C*obj.Coefficients(:,response));
                dfNum=size(C,1); dfDen=obj.DFE; scale=1;
                F=(standardized.'*standardized)/(dfNum*obj.ResidualVariance(response));
            end
            p=NaN;
            if dfDen>0 && ~isnan(F)
                p=betainc(dfDen/(dfDen+dfNum*F),dfDen/2,dfNum/2);
            end
        end
    end

    methods (Access=private)
        function obj=fitErrorStructure(obj,matrix,y,options)
            % Refit with the stated whole plots and blocks. Without labels the
            % ordinary fit stays as it is.
            hasPlots=~isempty(options.WholePlots); hasBlocks=~isempty(options.Blocks);
            effects=string(options.BlockEffects);
            if effects=="random" && ~hasBlocks
                error('patworks:doe:Blocks','Random block effects need Blocks, one label per run.');
            end
            if ~hasPlots && ~hasBlocks, return; end
            [numRuns,q]=size(matrix); labels=obj.ErrorStructure; settings={};
            if hasBlocks
                labels.Blocks=patworks.doe.internal.runLabels(options.Blocks,numRuns,"Blocks");
                labels.BlockEffects=effects;
                if max(labels.Blocks)<2
                    error('patworks:doe:Blocks','Blocks needs at least two different labels.');
                end
                settings={'Blocks',labels.Blocks,'BlockEffects',effects};
            end
            if hasPlots
                labels.WholePlots=patworks.doe.internal.runLabels( ...
                    options.WholePlots,numRuns,"WholePlots");
                if max(labels.WholePlots)<2
                    error('patworks:doe:WholePlots', ...
                        'WholePlots needs at least two different labels.');
                end
                if hasBlocks && size(unique([labels.WholePlots,labels.Blocks],'rows'),1)> ...
                        max(labels.WholePlots)
                    error('patworks:doe:WholePlots', ...
                        ['A whole plot has runs in more than one block. ' ...
                        'Give the whole plots of different blocks different labels.']);
                end
                settings=[settings,{'WholePlots',labels.WholePlots}];
            end
            parts=patworks.doe.internal.errorStructure(numRuns,settings{:});
            contrasts=parts.BlockColumns; numContrasts=size(contrasts,2);
            if numContrasts>0
                added=patworks.doe.internal.errorDegreesOfFreedom(matrix,{contrasts});
                if added(1)<numContrasts
                    error('patworks:doe:RankDeficient', ...
                        ['Terms are confounded with blocks. Fit fewer terms, ' ...
                        'or spread their settings over the blocks.']);
                end
            end

            if ~hasPlots && effects=="fixed"
                labels.Type="fixed-blocks";
                full=[contrasts,matrix];
                [u,r]=qr(full,0); solution=r\(u.'*y);
                trailing=numContrasts+(1:q);
                obj.Coefficients=solution(trailing,:); obj.RFactor=r(trailing,trailing);
                obj.FittedResponse=full*solution; obj.Residuals=y-obj.FittedResponse;
                obj.DFE=numRuns-size(full,2); obj.ResidualVariance=NaN(1,size(y,2));
                if obj.DFE>0
                    obj.ResidualVariance=sum(obj.Residuals.^2,1)/obj.DFE;
                end
                blockPart=solution(1:numContrasts,:);
            else
                labels.Type="mixed";
                indicators={parts.BlockIndicator,parts.PlotIndicator};
                names=["Block","WholePlot"]; random=~cellfun(@isempty,indicators);
                names=names(random);
                [obj.Mixed,df]=patworks.doe.internal.fitVarianceComponents( ...
                    [matrix,contrasts],y,indicators(random),names);
                solution=[obj.Mixed.Coefficients];
                obj.Coefficients=solution(1:q,:); obj.RFactor=[]; obj.DFE=NaN;
                obj.FittedResponse=[matrix,contrasts]*solution;
                obj.Residuals=y-obj.FittedResponse;
                blockPart=solution(q+1:end,:);
                variances=vertcat(obj.Mixed.Theta); atZero=vertcat(obj.Mixed.AtZero);
                obj.ResidualVariance=variances(:,end).';
                numParts=size(variances,2); numResponses=size(y,2);
                obj.VarianceComponents=table(repelem((1:numResponses).',numParts,1), ...
                    repmat([names,"Run"].',numResponses,1),reshape(variances.',[],1), ...
                    repmat(df.',numResponses,1),reshape(atZero.',[],1), ...
                    VariableNames={'Response','Component','Variance','DegreesOfFreedom','AtZero'});
                warnAtZero(atZero(:,1:end-1) & [obj.Mixed.Defined].',names);
            end
            if numContrasts>0, obj.BlockCoefficients=[blockPart;-sum(blockPart,1)]; end
            obj.ErrorStructure=labels;
        end

        function [standardError,df]=coefficientUncertainty(obj)
            [q,numResponses]=size(obj.Coefficients);
            standardError=NaN(q,numResponses); df=standardError;
            for k=1:numResponses
                [~,standardError(:,k),df(:,k)]=contrast(obj,eye(q),k);
            end
        end

        function [lower,upper,details]=mixedIntervals(obj,matrix,prediction,alpha,interval,numNewRuns)
            % Every setting and response has its own degrees of freedom.
            standardError=NaN(size(prediction)); df=standardError;
            critical=standardError; leverage=standardError;
            for k=1:size(prediction,2)
                fit=obj.Mixed(k);
                [~,standardError(:,k),df(:,k),variance]=patworks.doe.internal.mixedContrast( ...
                    fit,withoutBlocks(matrix,fit),numNewRuns);
                if fit.Defined, variance=variance/fit.Theta(end); end
                leverage(:,k)=variance;
            end
            known=df>0;
            if any(known,'all')
                tail=betaincinv(alpha,df(known)/2,.5);
                critical(known)=sqrt(df(known).*(1./tail-1));
            end
            halfWidth=critical.*standardError;
            defined=[obj.Mixed.Defined];
            halfWidth(standardError==0 & defined)=0;      % a row that estimates nothing
            lower=prediction-halfWidth; upper=prediction+halfWidth;
            hasPlots=~isempty(obj.ErrorStructure.WholePlots);
            random="Random whole plots"; place="a new whole plot";
            if obj.ErrorStructure.BlockEffects=="random" && hasPlots
                random="Random blocks and whole plots"; place="a new block";
            elseif ~hasPlots
                random="Random blocks"; place="a new block";
            elseif obj.ErrorStructure.BlockEffects=="fixed"
                random="Fixed block effects; random whole plots";
                place="a new whole plot of an average block";
            end
            what="a run"; if numNewRuns>1, what=sprintf("the average of %d runs",numNewRuns); end
            details=struct('Leverage',leverage,'DFE',df, ...
                'UncertaintyDefined',defined,'Alpha',alpha,'Confidence',1-alpha, ...
                'Interval',interval,'CriticalValue',critical, ...
                'Assumptions',random+"; Gaussian errors; marginal intervals; "+ ...
                "prediction interval for "+what+" in "+place,'StandardError',standardError);
        end
    end
end

function C=withoutBlocks(C,fit)
    % Contrasts of the model terms in a fit that also has block contrasts.
    C=[C,zeros(size(C,1),size(fit.R,1)-size(C,2))];
end

function warnAtZero(atZero,names)
    % One warning per fit. ATZERO is responses by random components.
    labels=["block","whole-plot"]; labels=labels(ismember(["Block","WholePlot"],names));
    parts=strings(1,0);
    for k=find(any(atZero,1))
        part=labels(k)+" variance";
        if size(atZero,1)>1
            part=part+" of response(s) "+strjoin(string(find(atZero(:,k)).'),", ");
        end
        parts(end+1)=part; %#ok<AGROW>
    end
    if isempty(parts), return; end
    warning('patworks:doe:ZeroVarianceComponent', ...
        ['Estimated as zero: %s. The degrees of freedom are kept, so that intervals ' ...
        'are rather too wide than too narrow (see fitResponseSurface).'], ...
        strjoin(parts,"; "));
end
