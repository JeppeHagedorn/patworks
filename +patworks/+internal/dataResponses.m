function y = dataResponses(model, X, y)
    %dataResponses - The responses a SpectralData supplies to a model
    %   Y = dataResponses(MODEL,X,Y) returns Y unchanged unless Y is empty,
    %   X is a patworks.SpectralData and MODEL is a classifier (or a
    %   pipeline ending in one): then it returns X.classLabels(), the class
    %   labels from the Samples class column. The numeric responses X.Y are
    %   never used as labels; without a class column this raises
    %   patworks:classification:NoClassLabels. Call it before unwrapData,
    %   which fills an empty Y with X.Y for regressors.
    %
    %   See also patworks.internal.unwrapData, patworks.internal.isClassifier,
    %   patworks.SpectralData/classLabels
    if isempty(y) && isa(X, 'patworks.SpectralData') && patworks.internal.isClassifier(model)
        y = X.classLabels();
    end
end
