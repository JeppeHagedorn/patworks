classdef FeatureUnion < patworks.compose.ColumnTransformer
    %FeatureUnion - Apply several preprocessings to the same spectra and join the results
    %   OBJ = patworks.compose.FeatureUnion(BRANCHES) takes an N-by-2 cell
    %   array of rows {NAME, STEP}. Every STEP is fitted on all columns (and
    %   the same responses) and the outputs are placed side by side. Use it
    %   as a Pipeline step to give one model several views of the spectra
    %   (e.g. SNV and a derivative); use ColumnTransformer when each step
    %   should see only some columns, and regression.SPORT to fit the views
    %   one after the other and see what each adds.
    %
    %   Options:
    %       PrefixFeatureNames - prefix output names with "NAME__" (true)
    %
    %   Properties and methods are those of ColumnTransformer (every branch
    %   uses COLUMNS "all").
    %
    %   Notes:
    %       The output is wider than the input: N blocks of columns. With PLS
    %       Scale=false, a block with larger values gets more weight.
    %
    %   Example:
    %       d = patworks.datasets.load("beer");
    %       cal = d.role("calibration");
    %       test = d.role("test");
    %       union = patworks.compose.FeatureUnion({"snv", patworks.preprocessing.SNV(); "d1", patworks.preprocessing.SavGol(Window=15, PolyOrder=2, Derivative=1)});
    %       model = fit(patworks.Pipeline({union, patworks.regression.PLS(NumComponents=4)}), cal.X, cal.Y);
    %       fprintf("RMSEP %.3f\n", patworks.metrics.rmse(test.Y, predict(model, test.X)));
    %
    %   See also patworks.compose.ColumnTransformer, patworks.regression.SPORT,
    %   patworks.Pipeline

    methods
        function obj = FeatureUnion(branches, options)
            arguments
                branches {mustBeA(branches, 'cell')}
                options.PrefixFeatureNames (1,1) {mustBeA(options.PrefixFeatureNames, 'logical')} = true
            end
            if ~ismatrix(branches) || size(branches, 2) ~= 2 || isempty(branches)
                error('patworks:compose:InvalidBranches', ...
                    'FeatureUnion requires a nonempty N-by-2 cell array.');
            end
            expanded = [branches, repmat({"all"}, size(branches, 1), 1)];
            obj@patworks.compose.ColumnTransformer( ...
                expanded, PrefixFeatureNames=options.PrefixFeatureNames);
        end
    end
end
