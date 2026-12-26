function model=fitResponseSurface(schema,runs,y,options)
    %fitResponseSurface - Fit a polynomial response surface to designed runs
    %   MODEL = patworks.doe.fitResponseSurface(SCHEMA, RUNS, Y, Model=M)
    %   fits an ordinary least-squares polynomial in the factors to one or
    %   more responses and returns a ResponseSurfaceModel. Use it after the
    %   runs are made; use MODEL.predict for predictions with intervals and
    %   optimizeCandidates or designSpaceMC to search the factor space.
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
    %
    %   Notes:
    %       All model terms must be estimable (error otherwise). Replicates are
    %       separate rows. Blocks are not fitted unless you add them as factors.
    %
    %   References:
    %       Box, G.E.P. and Wilson, K.B. (1951). On the experimental attainment
    %         of optimum conditions. J. R. Stat. Soc. B 13, 1-45.
    %       Myers, R.H., Montgomery, D.C. and Anderson-Cook, C.M. (2016).
    %         Response Surface Methodology, 4th ed. Wiley.
    %
    %   Example:
    %       factors = patworks.doe.FactorSchema(["Temperature","pH"], Bounds=[20 80; 4 8]);
    %       plan = patworks.doe.design(factors, Replicates=2);
    %       runs = plan.PhysicalRuns;
    %       y = 2 + 0.05*runs.Temperature - 0.3*runs.pH + 0.1*sin((1:height(runs)).');
    %       model = patworks.doe.fitResponseSurface(factors, runs, y);
    %       [yhat, lower, upper] = model.predict(table(50, 6, VariableNames={'Temperature','pH'}))
    %
    %   See also ResponseSurfaceModel, modelMatrix, optimizeCandidates, patworks.plot.designSpace
    arguments
        schema (1,1) patworks.doe.FactorSchema
        runs {mustBeA(runs,'table')}
        y {mustBeNumeric,mustBeReal,mustBeFinite,mustBeNonempty}
        options.Model {mustBeTextScalar,mustBeMember(options.Model, ...
            ["linear","interactions","quadratic","purequadratic"])} = "linear"
        options.Terms = []
    end
    model=patworks.doe.ResponseSurfaceModel(schema,runs,y, ...
        Model=options.Model,Terms=options.Terms);
end
