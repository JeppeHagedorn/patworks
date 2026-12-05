function tf = isStandardRole(names)
    %isStandardRole - True for calibration/training, test and validation names
    tf = ismember(lower(string(names)), ["calibration","train","training","cal", ...
        "test","prediction","external","validation","val"]);
end
