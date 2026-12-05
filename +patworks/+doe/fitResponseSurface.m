function model=fitResponseSurface(schema,runs,y,options)
    %fitResponseSurface - Fit native OLS with explicit physical factor terms
    %   MODEL = fitResponseSurface(SCHEMA,RUNS,Y) fits linear terms and an
    %   intercept to one or more finite response columns using native QR.
    %
    %   MODEL = fitResponseSurface(...,Model=M,Terms=T) selects interactions,
    %   quadratic or explicit polynomial terms. Replicates are separate
    %   response rows. Blocking alone does not fit block effects or supply
    %   split-plot error strata; define an appropriate model separately.
    %
    %   See also ResponseSurfaceModel, modelMatrix, diagnostics
    arguments
        schema (1,1) patworks.doe.FactorSchema
        runs {mustBeA(runs,'table')}
        y {mustBeNumeric,mustBeReal,mustBeFinite,mustBeNonempty}
        options.Model {mustBeTextScalar,mustBeMember(options.Model, ...
            ["linear","interactions","quadratic"])} = "linear"
        options.Terms = []
    end
    model=patworks.doe.ResponseSurfaceModel(schema,runs,y, ...
        Model=options.Model,Terms=options.Terms);
end
