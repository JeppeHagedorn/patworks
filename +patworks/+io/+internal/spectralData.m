function data=spectralData(result)
    %spectralData - Wrap a reader result struct in patworks.SpectralData
    %   DATA = spectralData(R) uses R.X, R.Metadata.XAxis (when it has one
    %   finite value per column), AxisLabel, XAxisUnits and SampleIDs,
    %   R.SampleMetadata as the sample table, R.Y with
    %   R.Metadata.ResponseNames/ResponseUnits when present, and R.Source as
    %   Provenance.Source.
    metadata=result.Metadata;p=size(result.X,2);
    xAxis=[];axisName="Variable";axisUnits="";
    if isfield(metadata,'XAxis') && isnumeric(metadata.XAxis) && numel(metadata.XAxis)==p && ...
            all(isfinite(metadata.XAxis))
        xAxis=metadata.XAxis;
    end
    if isfield(metadata,'AxisLabel') && strlength(string(metadata.AxisLabel))>0
        axisName=string(metadata.AxisLabel);
    end
    if isfield(metadata,'XAxisUnits'),axisUnits=string(metadata.XAxisUnits);end
    samples=table();
    if isfield(result,'SampleMetadata') && isstruct(result.SampleMetadata) && ...
            ~isempty(fieldnames(result.SampleMetadata))
        samples=struct2table(result.SampleMetadata);
    end
    if ~ismember('SampleID',samples.Properties.VariableNames) && isfield(metadata,'SampleIDs')
        ids=reshape(string(metadata.SampleIDs),[],1);
        if width(samples)==0
            samples=table(ids,VariableNames={'SampleID'});
        else
            samples.SampleID=ids;
        end
    end
    responses=[];responseNames=[];responseUnits=[];
    if isfield(result,'Y') && ~isempty(result.Y)
        responses=result.Y;
        if isfield(metadata,'ResponseNames'),responseNames=metadata.ResponseNames;end
        if isfield(metadata,'ResponseUnits'),responseUnits=metadata.ResponseUnits;end
    end
    provenance=struct();
    if isfield(result,'Source'),provenance.Source=result.Source;end
    data=patworks.SpectralData(result.X,Axis=xAxis,AxisName=axisName,AxisUnits=axisUnits, ...
        Y=responses,ResponseNames=responseNames,ResponseUnits=responseUnits, ...
        Samples=samples,Provenance=provenance);
end
