function link=linkSelections(views,options)
    %linkSelections - Link sample selection across diagnostic views
    %   LINK = patworks.plotting.linkSelections({VIEW1, VIEW2, ...}) returns a
    %   SelectionLink: selecting samples in one view then selects them in the
    %   others. Keep LINK; delete(LINK) disconnects. Lower-level helper used
    %   by the inspectors.
    %
    %   Options:
    %       LinkComponents - also keep the component count in step (default
    %                        false)
    %
    %   Example:
    %       d = patworks.datasets.load("beer"); cal = d.role("calibration");
    %       model = fit(patworks.regression.PLS(NumComponents=3), cal.X, cal.Y);
    %       a = patworks.plotting.LatentDiagnosticsPlot(model, cal.X);
    %       b = patworks.plotting.RegressionInfluencePlot(model, cal.X, cal.Y, NJobs=1);
    %       link = patworks.plotting.linkSelections({a, b}, LinkComponents=true);
    %       b.selectSamples("calibration", [2 5]);
    %       numel(a.Selection)
    %
    %   See also SelectionLink, LatentDiagnosticsPlot, RegressionInfluencePlot
    arguments
        views {mustBeA(views,'cell')}
        options.LinkComponents (1,1) {mustBeA(options.LinkComponents,'logical')}=false
    end
    link=patworks.plotting.SelectionLink(views,LinkComponents=options.LinkComponents);
end
