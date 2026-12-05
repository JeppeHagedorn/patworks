function result = demoSNV(options)
    %demoSNV - Follow the same replicate scans through row-wise normalization
    %   R = demoSNV plots the raw synthetic spectra, highlights the specimen
    %   with the widest gap between its two scans, then applies SNV. Click a
    %   curve in either final panel to compare another specimen's replicates.
    %   R.ScanStatistics and R.PairComparison contain all scans and specimens.
    %   PauseBetweenSteps="echo" narrates without waiting. false runs quietly.
    %
    %   See also demoMSC, demoVSN, patworks.preprocessing.SNV
    arguments
        options.Visible {mustBeMember(options.Visible,{'on','off'})} = demoSupport.defaultVisibility()
        options.PauseBetweenSteps = demoSupport.defaultStepMode()
    end
    mode = options.PauseBetweenSteps;
    demoSupport.reviewStep(mode,1,"Load and plot the raw replicate spectra", ...
        "Each simulated specimen was scanned twice. Look at the baseline near 900 nm and the height of the band near 1110 nm.");
    % @demo 1
    d = demoSupport.makeSpectra();
    raw = d.Test.Scatter;
    wavelength = d.Axis;
    fig = demoSupport.newFigure('SNV on replicate scans',Visible=options.Visible);
    layout = tiledlayout(fig,1,2,'TileSpacing','compact','Padding','compact');
    axRaw = nexttile(layout,[1 2]);
    rawLines = plot(axRaw,wavelength,raw.');
    % @end
    axRaw.Tag = 'SNVRaw';
    formatAxes(axRaw,'Raw held-out scans','Intensity (a.u.)');
    greySubtitle(axRaw,sprintf('%d scans from %d specimens',size(raw,1),numel(unique(d.Test.Groups))));
    demoSupport.observe(mode,fig);

    demoSupport.reviewStep(mode,2,"Compare two scans of one specimen", ...
        "Highlight the pair with the largest raw RMS difference. How much of the separation could a change in offset or gain explain?");
    % @demo 2
    group = d.Test.Groups;
    specimens = unique(group,'stable');
    rawGap = zeros(size(specimens));
    for k = 1:numel(specimens)
        pair = raw(group==specimens(k),:);
        rawGap(k) = sqrt(mean((pair(1,:)-pair(2,:)).^2));
    end
    [~,largest] = max(rawGap);
    focus = specimens(largest);
    % @end
    scan = (1:size(raw,1)).';
    stats = table(scan,group,mean(raw,2),std(raw,1,2),d.Test.Offset,d.Test.Scale, ...
        VariableNames=["Scan","Specimen","RawMean","RawPopulationSD","SimulatedOffset","SimulatedGain"]);
    markPair(axRaw,rawLines,group,focus);
    demoSupport.observe(mode,stats(group==focus,:));
    demoSupport.observe(mode,fig);

    demoSupport.reviewStep(mode,3,"Apply SNV and compare the same pair", ...
        "SNV subtracts each scan's own mean and divides by its population SD. Predict which differences between the two curves will survive.");
    % @demo 3
    snv = patworks.preprocessing.SNV();
    fitted = snv.fit(d.Cal.Scatter);
    corrected = fitted.transform(raw);
    axRaw.Layout.TileSpan = [1 1];
    axSnv = nexttile(layout,2);
    snvLines = plot(axSnv,wavelength,corrected.');
    % @end
    axSnv.Tag = 'SNVCorrected';
    formatAxes(axSnv,'After SNV','Normalized intensity (SD units)');
    linkaxes([axRaw axSnv],'x');
    markPair(axSnv,snvLines,group,focus);
    title(layout,'Click a scan to highlight both replicates in both panels');
    for row = 1:numel(group)
        callback = @(~,~) selectPair(axRaw,rawLines,axSnv,snvLines,group,group(row));
        rawLines(row).UserData = row;
        snvLines(row).UserData = row;
        rawLines(row).ButtonDownFcn = callback;
        snvLines(row).ButtonDownFcn = callback;
    end
    stats.SNVMean = mean(corrected,2);
    stats.SNVPopulationSD = std(corrected,1,2);
    demoSupport.observe(mode,stats(group==focus,["Scan","RawMean","RawPopulationSD","SNVMean","SNVPopulationSD"]));
    % @demo 3
    manualSNV = (raw-mean(raw,2))./std(raw,1,2);
    formulaError = max(abs(corrected-manualSNV),[],'all');
    % @end
    cleanSNV = (d.Test.Clean-mean(d.Test.Clean,2))./std(d.Test.Clean,1,2);
    metrics = struct('MaxAbsRowMean',max(abs(stats.SNVMean)), ...
        'MaxPopulationStdError',max(abs(stats.SNVPopulationSD-1)), ...
        'MaxFormulaError',formulaError, ...
        'NormalizedShapeRMSE',sqrt(mean((corrected-cleanSNV).^2,'all')));
    result = demoSupport.result(mfilename,fig,metrics, ...
        "The two scans share a clean spectrum. In the noise-free case SNV cancels the offset and positive gain exactly. These simulations include noise, and the normalized spectra also lose absolute band height.");
    result.ScanStatistics = stats;
    result.PairComparison = table(specimens,rawGap,VariableNames=["Specimen","RawPairRMS"]);
    result.HighlightedSpecimen = focus;
end

function formatAxes(ax,heading,yLabel)
    % House style: left-aligned bold title, units in both axis labels.
    patworks.plotting.internal.styleAxes(ax,Mode="spectral");
    title(ax,heading,'FontWeight','bold');
    ax.TitleHorizontalAlignment = 'left';
    xlabel(ax,'Wavelength (nm)'); ylabel(ax,yLabel);
end

function greySubtitle(ax,text)
    % The subtitle names the data in grey under the title.
    handle = subtitle(ax,text);
    handle.Color = [0.38 0.38 0.38];
end

function selectPair(rawAxes,rawLines,snvAxes,snvLines,group,id)
    markPair(rawAxes,rawLines,group,id);
    markPair(snvAxes,snvLines,group,id);
end

function markPair(ax,lines,group,id)
    % The two accent colours always identify the same scan in both panels.
    set(lines,'Color',[.72 .74 .76],'LineWidth',.8,'LineStyle','-');
    rows = find(group==id);
    palette = patworks.plotting.internal.colorMap('tab10');
    for k = 1:numel(rows)
        set(lines(rows(k)),'Color',palette(k,:),'LineWidth',2);
    end
    selected = lines(flipud(rows));
    other = ax.Children(~ismember(ax.Children,selected));
    ax.Children = [selected(:);other(:)];
    lines(rows(2)).LineStyle = '--';
    gap = sqrt(mean((lines(rows(1)).YData-lines(rows(2)).YData).^2));
    greySubtitle(ax,sprintf('Specimen %d  |  solid %d, dashed %d  |  RMS gap %.3g', ...
        id,rows(1),rows(2),gap));
end
