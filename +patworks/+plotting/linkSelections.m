function link=linkSelections(views,options)
    %linkSelections - Link selected sample identities across diagnostic plots
    %   LINK = linkSelections({FIRST,SECOND,...}) synchronizes subsequent
    %   selections in both directions. Keep LINK; DELETE(LINK) disconnects.
    %   LinkComponents=true also synchronizes available component counts.
    %
    %   See also SelectionLink, InnerRelationsPlot, LatentDiagnosticsPlot
    arguments
        views {mustBeA(views,'cell')}
        options.LinkComponents (1,1) {mustBeA(options.LinkComponents,'logical')}=false
    end
    link=patworks.plotting.SelectionLink(views,LinkComponents=options.LinkComponents);
end
