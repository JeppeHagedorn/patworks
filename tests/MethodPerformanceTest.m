classdef MethodPerformanceTest < matlab.unittest.TestCase
    methods (Test)
        function versionIsThePackageVersion(t)
            % The result records the PATworks version that produced it
            % (it was the fixed text "0.15.0").
            a = assess(curvatureStudy(),NumSimulations=0);
            t.verifyClass(a.Version,'string');
            t.verifyEqual(a.Version,patworks.version);
            t.verifyNotEqual(a.Version,"0.15.0");
        end
        function curvatureSurvivesPerfectAgreement(t)
            d = curvatureStudy();
            a = assess(d,IndependentUnit="ReportID",LinearityLimit=.2,BiasLimit=.2);
            t.verifyEqual(a.Agreement.Slope,1,AbsTol=1e-12);
            t.verifyEqual(a.Agreement.Intercept,0,AbsTol=1e-12);
            t.verifyEqual(a.Agreement.Bias,0,AbsTol=1e-12);
            t.verifyEqual(a.Agreement.MaxDeparture,.36,AbsTol=1e-12);
            t.verifyEqual(a.Levels.Bias,[.36;-.18;-.36;-.18;.36],AbsTol=1e-12);
            t.verifyTrue(any(a.Criteria.Status=="outside criterion"));
        end
        function nestedComponentsHaveKnownValues(t)
            d = nestedStudy();
            a = assess(d,ScansPerResult=4,NumSimulations=0);
            % Classical balanced ANOVA mean squares are 2, 16, 128, 1024.
            v = [2;7;28;112];
            t.verifyEqual(a.Components.Variance,v,AbsTol=1e-9);
            t.verifyEqual(a.Precision.SD,sqrt([.5;7.5;35.5;147.5]),AbsTol=1e-8);
        end
        function scanAveragingOnlyReducesScanVariance(t)
            d = nestedStudy();
            a = assess(d,NumSimulations=0);
            b = assess(d,ScansPerResult=4,NumSimulations=0);
            t.verifyEqual(a.Precision.SD.^2-b.Precision.SD.^2,repmat(1.5,4,1),AbsTol=1e-8);
        end
        function confoundedTermsAreDisclosed(t)
            d = nestedStudy();
            d.Analyst = d.Day;
            a = assess(d,NumSimulations=0);
            rows = ismember(a.Components.Source,["Day","Analyst"]);
            t.verifyTrue(all(isnan(a.Components.Variance(rows))));
            t.verifyEqual(a.Precision.SD(3),sqrt(37),AbsTol=1e-8);
            t.verifyTrue(any(contains(a.Design.Notes,"Day") & contains(a.Design.Notes,"Analyst")));
        end
        function singleLabCannotSupportReproducibility(t)
            d = nestedStudy();
            a = assess(d(d.Lab==1,:),Scope="reproducibility",PrecisionLimit=100);
            t.verifyTrue(isnan(a.Precision.SD(4)));
            t.verifyEqual(a.Criteria.Status(a.Criteria.Characteristic=="Precision"),"insufficient evidence");
        end
        function deterministicPrecisionUncertainty(t)
            d = nestedStudy();
            initial = rng;
            a = assess(d,NumSimulations=80,Seed=12);
            b = assess(d,NumSimulations=80,Seed=12);
            t.verifyEqual(rng,initial);
            t.verifyEqual(a.Precision.Upper,b.Precision.Upper,AbsTol=1e-10);
            t.verifyTrue(all(a.Precision.Upper>a.Precision.Lower));
        end
        function reusedPreparationLabelsAreSeparatePreparations(t)
            % 5 levels x 3 preparations x 2 scans. Labels 1..3 at every
            % level describe the same 15 preparations as "P1-L1".."P3-L5",
            % which sort in the same order and so get the same draws: every
            % estimate, interval and count must agree. The two days are
            % shared by all levels and stay two.
            [~,prep,level] = ndgrid(1:2,1:3,1:5);
            k = (1:30)';
            result = 10*level(:)+2*sin(2.1*ceil(k/2))+0.5*cos(1.3*k);
            day = "D"+(1+(prep(:)==3));
            reused = table(10*level(:),result,prep(:),day,VariableNames=["Reference","Result","Preparation","Day"]);
            compound = reused;
            compound.Preparation = "P"+prep(:)+"-L"+level(:);
            a = assess(reused,NumSimulations=60,Seed=4,PrecisionByLevel=true);
            b = assess(compound,NumSimulations=60,Seed=4,PrecisionByLevel=true);
            t.verifyEqual(a.Components.Source',["Scan","Preparation","Day"]);
            t.verifyEqual(a.Components.Groups,[30;15;2]);
            t.verifyEqual(a.Components,b.Components);
            t.verifyEqual(a.Precision,b.Precision);
            t.verifyEqual(a.PrecisionByLevel,b.PrecisionByLevel);
            t.verifyTrue(isfinite(a.Components.Upper(a.Components.Source=="Preparation")));
        end
        function preparationLabelsMayRepeatOnTheDaysOfOtherLevels(t)
            % Preparation labels 1..3 at each of two levels, each level
            % measured on two days of its own (preparations 1 and 2 on the
            % first, 3 on the second): six preparations and no warning.
            % Unique labels in the same order give the same numbers.
            [~,prep,level] = ndgrid(1:2,1:3,1:2);
            k = (1:12)';
            result = 10*level(:)+2*sin(2.1*ceil(k/2))+0.5*cos(1.3*k);
            day = "D"+(2*level(:)-1+(prep(:)==3));
            reused = table(10*level(:),result,prep(:),day,VariableNames=["Reference","Result","Preparation","Day"]);
            compound = reused;
            compound.Preparation = "P"+prep(:)+"-L"+level(:);
            a = t.verifyWarningFree(@() assess(reused,NumSimulations=60,Seed=4,PrecisionByLevel=true));
            b = assess(compound,NumSimulations=60,Seed=4,PrecisionByLevel=true);
            t.verifyEqual(a.Components.Groups,[12;6;4]);
            t.verifyEqual(a.Components,b.Components);
            t.verifyEqual(a.Precision,b.Precision);
            t.verifyEqual(a.PrecisionByLevel,b.PrecisionByLevel);
            % Label 1 on both days of one level still warns; the same
            % label in a row without a level does not take part.
            merged = reused;
            merged.Preparation(prep(:)==3 & level(:)==2) = 1;
            t.verifyWarning(@() assess(merged,NumSimulations=0),'patworks:validation:NestedIdentity');
            blank = reused([1:12 12],:);
            blank.Reference(13) = NaN;
            blank.Preparation(13) = 1;
            blank.Role = [repmat("validation",12,1);"blank"];
            t.verifyWarningFree(@() assess(blank,NumSimulations=0));
        end
        function unequalScanCountsGiveEqualWeightToReports(t)
            d = table([10;10;10;10],[12;12;12;8],["a";"a";"a";"b"], ...
                VariableNames=["Reference","Result","ReportID"]);
            a = assess(d,IndependentUnit="ReportID");
            t.verifyEqual(a.Levels.Bias,0,AbsTol=1e-12);
            t.verifyEqual(a.Levels.Reports,2);
            t.verifyEqual(sort(a.Reports.Scans),[1;3]);
        end
        function repeatedDecimalTargetRetainsExactLevelAndScans(t)
            target = .9;
            result = (1:30)';
            d = table(repmat(target,30,1),result,ones(30,1),ones(30,1), ...
                VariableNames=["Reference","Result","ReportID","Preparation"]);
            a = assess(d,PrecisionByLevel=true,NumSimulations=0);
            t.verifyEqual(a.Reports.Reference,target);
            t.verifyEqual(a.Levels.Reference,target);
            t.verifyEqual(a.PrecisionByLevel.SD(a.PrecisionByLevel.Scope=="scan"), ...
                std(result),AbsTol=1e-10);
        end
        function noInventedIndependentResults(t)
            d = curvatureStudy();
            d.Lab = ones(height(d),1);
            a = assess(d,IndependentUnit="Lab",ErrorLimit=.5);
            t.verifyTrue(all(isnan(a.Levels.FutureLower)));
            t.verifyTrue(all(a.Criteria.Status=="insufficient evidence"));
        end
        function intervalForIndividualWiderThanMean(t)
            a = assess(curvatureStudy(),IndependentUnit="ReportID",ErrorLimit=.6);
            t.verifyGreaterThan(a.Levels.FutureUpper,a.Levels.BiasUpper);
            t.verifyTrue(all(isfinite(a.Levels.FutureLower)));
        end
        function missingAndZeroReference(t)
            d = table([0;0;NaN],[.1;.2;NaN],VariableNames=["Reference","Result"]);
            a = assess(d);
            t.verifyTrue(isnan(a.Levels.RecoveryPercent));
            t.verifyEqual(a.Design.MissingResults,1);
            t.verifyTrue(isnan(a.Agreement.Slope));
        end
        function noCriteriaProducesNoVerdict(t)
            a = assess(curvatureStudy());
            t.verifyEqual(a.Conclusion,"no criteria supplied");
        end
        function signalAndAgreementAreDifferent(t)
            d = curvatureStudy();
            d.Signal = 3*d.Reference+4;
            a = assess(d,SignalUnits="AU",IndependentUnit="ReportID",VarianceRatio=1);
            t.verifyEqual(a.Sensitivity.Slope,3,AbsTol=1e-12);
            t.verifyEqual(a.Sensitivity.Units,"AU / mg/mL");
            t.verifyGreaterThan(a.Agreement.DemingSlope,0);
        end
        function blankLowLevelAndSystemChecks(t)
            d = table([0;0;0;1;1;2;2;3;3;5;5;5], ...
                [0;0;0;1;1.1;2;2;3;3;5.05;5.4;NaN], ...
                [-1;0;1;2;2;4;4;6;6;10;10;10], ...
                [repmat("blank",3,1);repmat("low-level",2,1);repmat("validation",4,1);repmat("system-check",3,1)], ...
                VariableNames=["Reference","Result","Signal","Role"]);
            d.ReportID = (1:height(d))';
            a = assess(d,CheckLimit=.1,IndependentUnit="ReportID");
            t.verifyEqual(a.Sensitivity.BlankSD,1,AbsTol=1e-12);
            t.verifyEqual(a.Sensitivity.EstimatedDL,1.65,AbsTol=1e-12);
            t.verifyEqual(a.Sensitivity.EstimatedQL,5,AbsTol=1e-12);
            t.verifyEqual(a.LowLevels.Reports,2);
            t.verifyEqual(a.SystemChecks.Status,["within criterion";"outside criterion";"insufficient evidence"]);
            t.verifyEqual(a.Agreement.Reports,4);
        end
        function duplicateScansRejected(t)
            d = curvatureStudy(); d.ScanID = ones(height(d),1);
            t.verifyError(@()assess(d),'patworks:validation:ScanID');
        end
        function inconsistentReportReferencesRejected(t)
            d = curvatureStudy(); d.ReportID(:) = 1;
            t.verifyError(@()assess(d),'patworks:validation:MixedReport');
        end
        function conditionSpecificEvidence(t)
            d = curvatureStudy();
            e = d; d.Condition(:) = "static"; e.Condition(:) = "moving";
            e.ReportID = e.ReportID+height(d); e.Result = e.Result+1;
            a = assess([d;e],IndependentUnit="ReportID");
            t.verifyEqual(sort(a.Agreement.Bias),[0;1],AbsTol=1e-12);
        end
        function userCanAssessPrecisionWithoutAssays(t)
            d = nestedStudy(); d.Level = repmat("control",height(d),1);
            d.Reference(:) = NaN;
            a = assess(d,NumSimulations=0);
            t.verifyEqual(a.Precision.SD(1),sqrt(2),AbsTol=1e-9);
            t.verifyEmpty(a.Levels);
        end
        function plotLabelsAndLegendAreReadable(t)
            % Two large errors at the low levels, small ones above: the bias
            % line falls steeply through the middle of the axes and only the
            % upper right corner is free.
            reference = [4.2 7.1 10.1 10.4 10.5 10.6 10.7 11.2 11.5 12.1 13 15.6 16.2].';
            bias = [2.07 2.12 -.06 .28 -.83 .44 -.42 .09 -.41 -.6 -.09 -.89 -.75].';
            study = table(reference,reference+bias,(1:13).', ...
                'VariableNames',{'Reference','Result','ReportID'});
            a = assess(study,ErrorLimit=1,NumSimulations=0);
            f = patworks.validation.plotMethodPerformance(a,Visible="off");
            t.addTeardown(@close,f);
            shown = findall(f,'Type','axes');
            titles = arrayfun(@(ax) string(ax.Title.String),shown);
            errors = shown(startsWith(titles,"Error"));
            precision = shown(startsWith(titles,"Precision"));
            t.assertNumElements(errors,1); t.assertNumElements(precision,1);
            % One result per level lies on its mean: the mean shows around it.
            mean_ = findall(errors,'Type','line','DisplayName','Mean bias');
            result = findall(errors,'Type','scatter');
            t.verifyGreaterThan(mean_.MarkerSize,2*sqrt(max(result.SizeData)));
            t.verifyEqual(string(errors.Legend.Location),"northeast");
            t.verifyEqual(reshape(string(precision.XTickLabel),1,[]),["Scan" "Repeat." "Interm." "Reprod."]);
            t.verifyEqual(precision.XTickLabelRotation,0);
            t.verifyEqual(string(precision.XLabel.String),"Precision scope");
            % One result per level: a sentence instead of an empty 0 to 1 axis.
            t.assertFalse(any(isfinite(a.Precision.SD)));
            texts = findall(precision,'Type','text');
            shownText = arrayfun(@(h) join(reshape(string(h.String),1,[])," "),texts);
            t.verifyEqual(nnz(shownText=="Not estimable (N/E): needs repeated results with Preparation labels"),1);
            t.verifyFalse(any(shownText=="N/E"));
            t.verifyEmpty(precision.YTick);
        end
        function scopesWithoutAnEstimateAreMarkedAboveTheAxis(t)
            d = nestedStudy(); d.Lab = [];
            a = assess(d,NumSimulations=0);
            missingScope = find(~isfinite(a.Precision.SD));
            t.assertEqual(missingScope,4);   % no labs: no reproducibility
            f = patworks.validation.plotMethodPerformance(a,Visible="off");
            t.addTeardown(@close,f);
            shown = findall(f,'Type','axes');
            titles = arrayfun(@(ax) string(ax.Title.String),shown);
            precision = shown(startsWith(titles,"Precision"));
            note = findall(precision,'Type','text','String','N/E');
            t.assertNumElements(note,1);
            t.verifyEqual(string(note.Units),"normalized");
            t.verifyEqual(note.Position(1:2),[.875 .04],AbsTol=1e-12);
            t.verifyNotEmpty(precision.YTick);
        end
        function reportAndPlotUseStoredEstimates(t)
            a = assess(curvatureStudy(),IndependentUnit="ReportID",BiasLimit=.4);
            f = patworks.validation.plotMethodPerformance(a,Visible="off");
            t.addTeardown(@close,f);
            t.verifyGreaterThanOrEqual(numel(findall(f,'Type','axes')),2);
            dest = fullfile(t.applyFixture(matlab.unittest.fixtures.TemporaryFolderFixture).Folder,'assessment');
            saved = patworks.validation.writeMethodPerformanceReport(a,dest);
            t.verifyTrue(isfile(saved.HTMLFile));
            t.verifyTrue(isfile(fullfile(dest,'levels.csv')));
            t.verifyTrue(contains(fileread(saved.HTMLFile),'mg/mL'));
        end
    end
end

function a = assess(data,varargin)
    a = patworks.validation.assessMethodPerformance(data,'Units',"mg/mL",varargin{:});
end

function d = curvatureStudy()
    reference = repelem((10:5:30)',4);
    bias = repelem([.36;-.18;-.36;-.18;.36],4);
    result = reference+bias+repmat([-.06;-.02;.02;.06],5,1);
    d = table(reference,result,(1:20)',repmat("standard",20,1), ...
        VariableNames=["Reference","Result","ReportID","Condition"]);
end

function d = nestedStudy()
    [scan,prep,day,lab] = ndgrid([-1;1],[-1;1],[-1;1],[-1;1]);
    y = 50+scan+2*prep+4*day+8*lab;
    p = findgroups(lab(:),day(:),prep(:));
    d = table(repmat(50,16,1),y(:),p,findgroups(lab(:),day(:)),findgroups(lab(:)), ...
        VariableNames=["Reference","Result","Preparation","Day","Lab"]);
end
