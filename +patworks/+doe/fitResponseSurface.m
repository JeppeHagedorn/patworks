function model=fitResponseSurface(schema,runs,y,options)
    %fitResponseSurface - Fit a polynomial response surface to designed runs
    %   MODEL = patworks.doe.fitResponseSurface(SCHEMA, RUNS, Y, Model=M)
    %   fits an ordinary least-squares polynomial in the factors to one or
    %   more responses and returns a ResponseSurfaceModel. Use it after the
    %   runs are made; use MODEL.analyze to see which terms matter and how well
    %   the model fits, MODEL.predict for predictions with intervals and
    %   optimizeCandidates or designSpaceMC to search the factor space.
    %
    %   MODEL = patworks.doe.fitResponseSurface(..., WholePlots=W) fits a
    %   split-plot experiment: a factor that is hard to change was set once per
    %   whole plot, and several runs were made before it was set again. Give
    %   one label per run. Runs share a label only when the factor was not set
    %   again between them; setting it anew, also to the same value, starts a
    %   new whole plot. Without the labels the intervals of the hard-to-change
    %   factors are usually far too narrow.
    %
    %   MODEL = patworks.doe.fitResponseSurface(..., Blocks=B) allows for
    %   differences between blocks, such as days or lots of raw material.
    %
    %   Inputs:
    %       SCHEMA - patworks.doe.FactorSchema
    %       RUNS   - table of physical settings, one row per run (usually
    %                plan.PhysicalRuns)
    %       Y      - responses, one row per run (columns = responses)
    %
    %   Options:
    %       Model - "linear" (default), "interactions", "quadratic" or
    %               "purequadratic" (linear terms and squares, no products)
    %       Terms - explicit exponent matrix (see modelMatrix); overrides Model
    %       WholePlots   - one whole-plot label per run: numeric, string,
    %                      cellstr or categorical (default none)
    %       Blocks       - one block label per run (default none)
    %       BlockEffects - "fixed" (default) removes the differences between
    %                      these blocks and predicts for their average;
    %                      "random" treats the blocks as a sample, so that a
    %                      prediction interval covers a run in a new block. It
    %                      needs five or more blocks to be useful
    %
    %   Notes:
    %       All model terms must be estimable (error otherwise). Replicates are
    %       separate rows. Without WholePlots or Blocks all runs are taken as
    %       independent, whatever the plan says.
    %
    %       Fixed blocks are fitted by least squares. With whole plots or random
    %       blocks the variances between plots, blocks and runs are estimated
    %       by restricted maximum likelihood (REML), separately for every
    %       response, and the coefficients by generalised least squares with
    %       the standard errors and degrees of freedom of Kenward and Roger
    %       (1997). MODEL.VarianceComponents and MODEL.CoefficientDFE hold them.
    %
    %       Whole plots have to be repeated: a plan with one whole plot per
    %       setting of the hard-to-change factors cannot tell the variation
    %       between whole plots from the effect of those factors, and the fit
    %       refuses it (patworks:doe:VarianceComponents). Set the factors anew
    %       for every whole plot, also when the setting stays the same.
    %
    %       A variance that is estimated as zero is kept in the degrees of
    %       freedom, with a warning. Intervals are then too wide rather than
    %       too narrow. Dropping it, as many programs do, gives intervals that
    %       are too narrow when there are few whole plots.
    %
    %       Whole plots lie inside blocks: a whole plot has all its runs in one
    %       block. Crossed (strip-plot) experiments are not supported, and
    %       designSpaceMC does not take models with whole plots or random blocks.
    %
    %   References:
    %       Box, G.E.P. and Wilson, K.B. (1951). On the experimental attainment
    %         of optimum conditions. J. R. Stat. Soc. B 13, 1-45.
    %       Myers, R.H., Montgomery, D.C. and Anderson-Cook, C.M. (2016).
    %         Response Surface Methodology, 4th ed. Wiley.
    %       Patterson, H.D. and Thompson, R. (1971). Recovery of inter-block
    %         information when block sizes are unequal. Biometrika 58, 545-554.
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
    %       [yhat, lower, upper] = model.predict(table(50, 6, VariableNames={'Temperature','pH'}))
    %
    %       % Temperature was set six times, for two runs each
    %       wholePlot = [1;1;2;2;3;3;4;4;5;5;6;6];
    %       runs = table(repelem([20;80;20;80;20;80],2), repmat([4;8],6,1), ...
    %           VariableNames=["Temperature","pH"]);
    %       y = 50 + runs.Temperature/10 - runs.pH + repelem([.6;-.4;-.7;.5;.1;-.3],2) + ...
    %           repmat([.1;-.2;.15;-.05;.2;-.1],2,1);
    %       model = patworks.doe.fitResponseSurface(factors, runs, y, WholePlots=wholePlot);
    %       model.VarianceComponents
    %       model.CoefficientDFE
    %
    %   See also ResponseSurfaceModel, modelMatrix, optimizeCandidates, patworks.plot.designSpace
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
    model=patworks.doe.ResponseSurfaceModel(schema,runs,y, ...
        Model=options.Model,Terms=options.Terms,WholePlots=options.WholePlots, ...
        Blocks=options.Blocks,BlockEffects=options.BlockEffects);
end
