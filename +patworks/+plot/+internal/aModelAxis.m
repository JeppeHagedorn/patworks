function [axis, axisText, d, source] = aModelAxis(estimator, prep, data)
    %aModelAxis - Spectral axis of the variables a fitted model sees
    %   [AXIS,LABEL,D,SOURCE] = aModelAxis(ESTIMATOR,PREP,DATA) returns one
    %   coordinate per input variable of ESTIMATOR (NumFeaturesIn), taken
    %   from, in order:
    %     1. DATA (SpectralData or matrix) routed through the fitted
    %        preprocessing PREP (so selectors and range steps keep the
    %        right coordinates);
    %     2. DATA's own axis when its width already matches;
    %     3. the estimator's fitted FeatureSchema axis, when it has one;
    %     4. 1..p ("Variable").
    %   LABEL is "Name (units)"; D is the SpectralData (empty without
    %   DATA); SOURCE is "data", "schema" or "index".
    p = estimator.NumFeaturesIn;
    axis = 1:p;
    axisText = "Variable";
    source = "index";
    d = [];
    if ~isempty(data)
        d = patworks.plot.internal.asData(data);
        routed = [];
        if ~isempty(prep)
            try
                metadata = prep.transformMetadata(d.metadata());
                if isfield(metadata, 'XAxis') && numel(metadata.XAxis) == p
                    routed = double(reshape(metadata.XAxis, 1, []));
                end
            catch
                routed = [];
            end
        end
        if isempty(routed) && d.NumVariables == p
            routed = d.Axis;
        end
        if ~isempty(routed)
            axis = routed;
            axisText = d.axisLabel();
            source = "data";
            return
        end
    end
    if isprop(estimator, 'FeatureSchema') && ~isempty(estimator.FeatureSchema)
        try
            schema = estimator.FeatureSchema.Schema;
            if isfield(schema, 'XAxis') && numel(schema.XAxis) == p
                axis = double(reshape(schema.XAxis, 1, []));
                axisText = "Spectral axis";
                if isfield(schema, 'XAxisUnits') && strlength(string(schema.XAxisUnits)) > 0
                    axisText = axisText + " (" + string(schema.XAxisUnits) + ")";
                end
                source = "schema";
            end
        catch
        end
    end
end
