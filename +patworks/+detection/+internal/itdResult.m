function result = itdResult(fit,roi,imageSize,names,possible,noCall)
    %itdResult - Return decisions and diagnostics in original pixel order
    % Fitting supplies cumulative evidence. Prediction uses one pass with the calibrated detector.
    calls = repmat("clutter",size(possible));
    calls(possible) = "possible";
    calls(fit.Detected) = "detected";
    calls(noCall,:) = "no-call";
    pixelClass = repmat("clutter",size(noCall));
    pixelClass(any(calls=="possible",2)) = "possible";
    pixelClass(any(calls=="detected",2)) = "detected";
    pixelClass(noCall) = "no-call";

    count = numel(roi);
    nTargets = numel(names);
    result.ImageSize = imageSize;
    result.TargetNames = names;
    result.Classifications = repmat("excluded",count,nTargets);
    result.Classifications(roi,:) = calls;
    result.PixelClass = repmat("excluded",count,1);
    result.PixelClass(roi) = pixelClass;
    result.Contributions = nan(count,nTargets);
    result.Contributions(roi,:) = fit.Contributions;
    result.Scores = nan(count,nTargets);
    result.Scores(roi,:) = fit.Scores;
    result.QResiduals = nan(count,1);
    result.QResiduals(roi) = fit.Q;
    result.QLimit = fit.Model.QLimit;
    result.ClutterMask = result.PixelClass=="clutter";
end
