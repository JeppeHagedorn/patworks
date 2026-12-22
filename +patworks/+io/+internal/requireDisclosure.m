function requireDisclosure(svm,allowed)
    %requireDisclosure - Refuse an export that embeds training rows unless allowed
    %   requireDisclosure(SVM, ALLOWED) errors (patworks:io:TrainingDataExport)
    %   when the export plan's SVM detail says the source would contain
    %   individual training rows (support vectors of a nonlinear SVR or
    %   SVM-DA, every training spectrum of a nonlinear LS-SVM) and ALLOWED
    %   is false. Linear machines collapse to weights and pass.
    if isempty(svm) || ~svm.ContainsFittedSpectra || allowed
        return
    end
    error('patworks:io:TrainingDataExport', ...
        ['This %s export would contain %s (individual training rows). ' ...
        'Check that the recipients may see the calibration data, then pass AllowTrainingData=true.'], ...
        svm.Kernel,svm.DataIncluded);
end
