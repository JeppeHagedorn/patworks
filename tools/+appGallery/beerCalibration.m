function data = beerCalibration()
    %beerCalibration - The calibration rows of the bundled beer data
    %
    %   See also appGalleryStates
    data = appGallery.beerData();
    data = data.role("calibration");
end
