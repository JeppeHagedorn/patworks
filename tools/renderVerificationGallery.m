function paths = renderVerificationGallery
    %renderVerificationGallery - Export native plot examples for visual review
    %   PATHS = renderVerificationGallery creates two hidden figures with
    %   fitted spectral/latent views and regression diagnostics. PNG files
    %   are written under artifacts. No input data files are modified.
    %
    %   See also exportgraphics, patworks.plotting.BasePlot
    root = fileparts(fileparts(mfilename('fullpath')));
    addpath(root);
    folder = fullfile(root,'artifacts');
    [~,~] = mkdir(folder);
    axis = linspace(900,1800,151);
    samples = (1:36).';
    groups = mod(samples-1,3)+1;
    latent = [sin(samples/4),cos(samples/7),samples/36];
    X = 2+latent*[exp(-((axis-1150)/70).^2); ...
        exp(-((axis-1450)/100).^2);0.1*cos(axis/100)] ...
        +0.015*sin(samples*axis/250);
    y = 1+latent*[.6;-.3;.2]+.025*cos(samples/2);
    template = patworks.regression.PLS(NumComponents=3);
    model = template.fit(X,y);
    predicted = model.predict(X);
    residuals = y-predicted;
    selected = axis<1250 | axis>1400;
    plots = { ...
        patworks.plotting.SpectraPlot(axis,X,ColorBy=groups), ...
        patworks.plotting.ScoresPlot(model.XScores,ColorBy=groups,ConfidenceEllipse=true), ...
        patworks.plotting.FeatureSelectionPlot(axis,X(1:4,:),selected), ...
        patworks.plotting.LoadingsPlot(model.XLoadings, ...
            Components=[1 2],FeatureNames=axis,ComponentLabel='LV')};
    titles = ["Spectra by group","Latent scores","Selected spectral regions","Loadings"];
    paths = strings(2,1);
    paths(1) = fullfile(folder,'spectral_gallery.png');
    paths(2) = fullfile(folder,'diagnostic_gallery.png');
    first = drawPanels(plots,titles);
    closeFirst = onCleanup(@() close(first));
    exportgraphics(first,paths(1),Resolution=120);
    plots = { ...
        patworks.plotting.PredictedVsActualPlot(y,predicted,Label='Calibration'), ...
        patworks.plotting.YResidualsPlot(residuals,AddConfidenceBand=true), ...
        patworks.plotting.QQPlot(residuals,AddConfidenceBand=true), ...
        patworks.plotting.ResidualDistributionPlot(residuals)};
    titles = ["Predicted vs actual","Response residuals","Normal quantiles","Residual distribution"];
    second = drawPanels(plots,titles);
    closeSecond = onCleanup(@() close(second));
    exportgraphics(second,paths(2),Resolution=120);
    fprintf('Wrote %s\n',paths);
end

function fig = drawPanels(plots,titles)
    fig = figure('Visible','off','Color','white','Units','inches', ...
        'Position',[1 1 12 8]);
    layout = tiledlayout(fig,2,2,'TileSpacing','compact','Padding','compact');
    for index=1:numel(plots)
        ax = nexttile(layout);
        plots{index}.render(ax,Title=titles(index));
    end
    drawnow;
end
