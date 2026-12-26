classdef SpectralPrecisionTest < matlab.unittest.TestCase
    %SpectralPrecisionTest - assessSpectralPrecision against closed forms, the scalar estimator and a NumPy port
    %   Known answers: the balanced nested study of MethodPerformanceTest
    %   (mean squares 2, 16, 128, 1024; components 2, 7, 28, 112). The
    %   scalar estimator: assessMethodPerformance on the same values must
    %   give the same components, SDs and bootstrap intervals. Independent
    %   port: tests/fixtures/spectral_precision_reference.json, written by
    %   tests/fixtures/make_spectral_precision_fixture.py (explicit pair
    %   enumeration, exact NNLS by support enumeration, and the check
    %   b' Sigma_f b = projected component).

    methods (Test)
        function nestedChannelsRecoverClosedForm(t)
            [X,study] = nestedStudy();
            rr = assess(X,study,ScansPerResult=4,NumSimulations=0);
            v = [2;7;28;112];
            t.verifyEqual(rr.Components.Source',["Scan","Preparation","Day","Lab"]);
            t.verifyEqual(rr.Components.Variance(:,1),v,AbsTol=1e-9);
            t.verifyEqual(rr.Components.Variance(:,2),4*v,AbsTol=1e-8);
            t.verifyEqual(rr.Components.SignedVariance,rr.Components.Variance,AbsTol=1e-9);
            four = rr.Precision(rr.Precision.Scans==4,:);
            t.verifyEqual(four.Scope',["scan","repeatability","intermediate","reproducibility"]);
            t.verifyEqual(four.SD(:,1),sqrt([.5;7.5;35.5;147.5]),AbsTol=1e-8);
            t.verifyEqual(four.SD(:,2),2*sqrt([.5;7.5;35.5;147.5]),AbsTol=1e-8);
            t.verifyEqual(four.Includes(2),"Scan/4 + Preparation");
            % The scalar estimator on channel 1 gives the same numbers.
            scalar = table(X(:,1),study.Material,study.Preparation,study.Day,study.Lab, ...
                VariableNames=["Result","Level","Preparation","Day","Lab"]);
            a = patworks.validation.assessMethodPerformance(scalar,ScansPerResult=4,NumSimulations=0);
            t.verifyEqual(rr.Components.Variance(:,1),a.Components.Variance,AbsTol=1e-10);
            t.verifyEqual(four.SD(:,1),a.Precision.SD,AbsTol=1e-10);
            % Four scans are a projection from two observed per preparation.
            t.verifyTrue(any(contains(rr.Design.Notes,"4") & contains(rr.Design.Notes,"projection")));
            t.verifyEqual(rr.Design.Counts.Pairs,120);
        end

        function projectionUsesTheCovarianceAcrossWavelengths(t)
            % x2 = 2*x1 + 7, so b = [2;-1] projects every scan to -7: the
            % predicted result has no variance. Per-wavelength variances
            % alone (b.^2 weighting) would claim 8 times channel 1.
            [X,study] = nestedStudy();
            rr = assess(X,study,Model=[2;-1],NumSimulations=0);
            t.verifyEqual(rr.Response.Components.Variance,zeros(4,1),AbsTol=1e-12);
            t.verifyEqual(rr.Response.Precision.SD(rr.Response.Precision.Estimable), ...
                zeros(nnz(rr.Response.Precision.Estimable),1),AbsTol=1e-12);
            diagonalOnly = rr.Components.Variance*[4;1];
            t.verifyEqual(diagonalOnly,8*[2;7;28;112],AbsTol=1e-8);
            t.verifyEqual(rr.Observations.Prediction,repmat(-7,16,1));
        end

        function matchesIndependentReference(t)
            ref = jsondecode(fileread(fullfile(fileparts(mfilename('fullpath')), ...
                'fixtures','spectral_precision_reference.json')));
            cases = ref.Cases;
            if ~iscell(cases), cases = num2cell(cases); end
            for k = 1:numel(cases)
                c = cases{k};
                name = string(c.Name);
                study = table(string(c.Material),c.Order,VariableNames=["Material","AcquisitionOrder"]);
                factors = string(fieldnames(c.IDs))';
                for f = factors
                    study.(f) = string(c.IDs.(f));
                end
                scans = unique(c.Scans)'; preps = unique(c.Preparations)';
                args = {'ScansPerResult',scans,'PreparationsPerResult',preps,'NumSimulations',0};
                if ~isempty(c.Coefficients)
                    args = [args,{'Model',c.Coefficients}]; %#ok<AGROW>
                end
                rr = assess(c.X,study,args{:});
                p = size(c.X,2);
                t.verifyEqual(rr.Components.Source',string(c.Sources(:))',name);
                t.verifyEqual(rr.Design.Counts.Pairs,c.Pairs,name);
                t.verifyEqual(rr.Design.Counts.Patterns,c.Patterns,name);
                t.verifyEqual(rr.Components.SignedVariance,c.Signed(1:p,:)',name+" signed",AbsTol=1e-10,RelTol=1e-9);
                t.verifyEqual(rr.Components.Variance,c.Constrained(1:p,:)',name+" constrained",AbsTol=1e-10,RelTol=1e-9);
                for r = 1:numel(c.Scans)
                    row = rr.Precision(rr.Precision.Scope==string(c.Scope{r}) & ...
                        rr.Precision.Preparations==c.Preparations(r) & rr.Precision.Scans==c.Scans(r),:);
                    t.assertEqual(height(row),1,name);
                    t.verifyEqual(row.Variance,c.ScopeVariance(1:p,r)',name+" scope",AbsTol=1e-10,RelTol=1e-9);
                end
                if ~isempty(c.Coefficients)
                    t.verifyEqual(rr.Response.Components.SignedVariance,c.Signed(p+1,:)',name,AbsTol=1e-10,RelTol=1e-9);
                    t.verifyEqual(rr.Response.Components.Variance,c.Constrained(p+1,:)',name,AbsTol=1e-10,RelTol=1e-9);
                end
                averaging = c.Averaging;
                if iscell(averaging), averaging = [averaging{:}]; end
                for r = 1:numel(averaging)
                    row = rr.AveragingCheck(rr.AveragingCheck.Scans==averaging(r).Scans,:);
                    t.verifyEqual(row.DF,averaging(r).DF,name);
                    t.verifyEqual(row.Blocks,averaging(r).Blocks,name);
                    if averaging(r).DF>0
                        t.verifyEqual(row.ObservedMeanVariance,mean(averaging(r).Observed(1:p)), ...
                            name,AbsTol=1e-12,RelTol=1e-10);
                    else
                        t.verifyTrue(isnan(row.ObservedMeanVariance),name);
                    end
                end
                if name=="negative"
                    prep = rr.Components.Source=="Preparation";
                    t.verifyTrue(all(rr.Components.Boundary(prep,:)),name);
                    t.verifyEqual(rr.Components.Variance(prep,:),[0 0],name);
                end
            end
        end

        function driftMakesAveragingWorseThanProjected(t)
            % Rows are stored in reverse acquisition order; a linear drift
            % within each preparation makes consecutive scans alike, so the
            % mean of four consecutive scans varies 5.4 times more than
            % s2_scan/4 (NumPy fixture "drift").
            c = referenceCase("drift");
            study = table(string(c.Material),string(c.IDs.Preparation),c.Order, ...
                VariableNames=["Material","Preparation","AcquisitionOrder"]);
            rr = assess(c.X,study,Model=[1;0],ScansPerResult=[1 2 4],NumSimulations=0);
            check = rr.Response.AveragingCheck;
            observed = c.Averaging(3).Observed(1);
            projected = c.Constrained(1,1)/4;
            t.verifyEqual(check.ObservedVariance(3),observed,RelTol=1e-10);
            t.verifyEqual(check.ProjectedVariance(3),projected,RelTol=1e-9);
            t.verifyGreaterThan(check.Ratio(3),5);
            t.verifyEqual(check.Ratio(1),1,AbsTol=1e-10);
            t.verifyEqual(rr.Design.OrderBasis,"AcquisitionOrder");
            % Ignoring the acquisition order changes the blocks.
            plain = assess(c.X,study(:,["Material","Preparation"]),Model=[1;0],ScansPerResult=[1 2 4],NumSimulations=0);
            t.verifyEqual(plain.Design.OrderBasis,"row order");
            t.verifyEqual(plain.Response.AveragingCheck.ObservedVariance(1),check.ObservedVariance(1),RelTol=1e-10);
        end

        function bootstrapEqualsScalarAssessment(t)
            c = referenceCase("crossed");
            study = table(string(c.Material),string(c.IDs.Preparation),string(c.IDs.Day),string(c.IDs.Instrument), ...
                VariableNames=["Material","Preparation","Day","Instrument"]);
            before = rng;
            rr = assess(c.X,study,Model=c.Coefficients,ScansPerResult=2,NumSimulations=60,Seed=7);
            t.verifyEqual(rng,before);
            scalar = table(c.X*c.Coefficients,study.Material,study.Preparation,study.Day,study.Instrument, ...
                VariableNames=["Result","Level","Preparation","Day","Instrument"]);
            a = patworks.validation.assessMethodPerformance(scalar,ScansPerResult=2,NumSimulations=60,Seed=7);
            comp = rr.Response.Components;
            t.verifyEqual(comp.Variance,a.Components.Variance,AbsTol=1e-10);
            t.verifyEqual(comp.Lower,a.Components.Lower,AbsTol=1e-8);
            t.verifyEqual(comp.Upper,a.Components.Upper,AbsTol=1e-8);
            prec = rr.Response.Precision(rr.Response.Precision.Preparations==1 & rr.Response.Precision.Scans==2,:);
            t.verifyEqual(prec.SD,a.Precision.SD,AbsTol=1e-10);
            t.verifyEqual(prec.Lower,a.Precision.Lower,AbsTol=1e-8);
            t.verifyEqual(prec.Upper,a.Precision.Upper,AbsTol=1e-8);
            t.verifyTrue(all(prec.Upper(prec.Estimable)>prec.Lower(prec.Estimable)));
            again = assess(c.X,study,Model=c.Coefficients,ScansPerResult=2,NumSimulations=60,Seed=7);
            t.verifyEqual(again.Response.Precision.Upper,rr.Response.Precision.Upper);
        end

        function aliasedFactorsKeepTheirSum(t)
            [X,study] = nestedStudy();
            study.Analyst = study.Day;
            rr = assess(X,study,NumSimulations=0);
            rows = ismember(rr.Components.Source,["Day","Analyst"]);
            t.verifyFalse(any(rr.Components.Estimable(rows)));
            t.verifyTrue(all(isnan(rr.Components.Variance(rows,:)),'all'));
            inter = rr.Precision(rr.Precision.Scope=="intermediate" & rr.Precision.Scans==1,:);
            t.verifyTrue(inter.Estimable);
            t.verifyEqual(inter.SD(1),sqrt(37),AbsTol=1e-8);
            notes = rr.Design.Sources.Note(rr.Design.Sources.Source=="Day");
            t.verifyTrue(contains(notes,"Analyst"));
            t.verifyTrue(any(contains(rr.Design.Notes,"Day") & contains(rr.Design.Notes,"Analyst")));
        end

        function inadequateReplicationIsDisclosed(t)
            [X,study] = nestedStudy();
            lab1 = study.Lab==study.Lab(1);
            rr = assess(X(lab1,:),study(lab1,:),NumSimulations=0);
            repro = rr.Precision(rr.Precision.Scope=="reproducibility",:);
            t.verifyFalse(any(repro.Estimable));
            t.verifyTrue(all(isnan(repro.SD),'all'));
            t.verifyTrue(all(contains(repro.Reason,"laboratories")));
            % One scan per preparation: rescans and preparations cannot be
            % separated, so neither the scan scope nor any projection to
            % more scans is estimable, but one scan of one preparation is.
            first = [true;false];
            single = repmat(first,8,1);
            rr = assess(X(single,:),study(single,:),ScansPerResult=[1 4],NumSimulations=0);
            scan = rr.Components(rr.Components.Source=="Scan",:);
            t.verifyFalse(scan.Estimable);
            t.verifyTrue(contains(rr.Design.Sources.Note(rr.Design.Sources.Source=="Scan"),"Preparation"));
            rep = rr.Precision(rr.Precision.Scope=="repeatability",:);
            t.verifyEqual(rep.Estimable,[true;false]);
            t.verifyFalse(any(rr.Precision.Estimable(rr.Precision.Scope=="scan")));
        end

        function rowOrderAndIdentityAreRespected(t)
            [X,study] = nestedStudy();
            base = assess(X,study,NumSimulations=0);
            order = [9 3 16 1 12 5 14 7 2 11 6 13 4 15 8 10]';
            moved = assess(X(order,:),study(order,:),NumSimulations=0);
            t.verifyEqual(moved.Components.Variance,base.Components.Variance,AbsTol=1e-10);
            % A SpectralData and an independently reordered study join on ID.
            ids = "S"+(1:16)';
            d = patworks.SpectralData(X,SampleIDs=ids,Axis=[1100 1200],AxisUnits="nm");
            study.ScanID = ids;
            joined = assess(d,study(order,:),NumSimulations=0);
            t.verifyEqual(joined.Components.Variance,base.Components.Variance,AbsTol=1e-10);
            t.verifyEqual(joined.Design.Alignment,"joined on ScanID = SampleID");
            t.verifyEqual(joined.Observations.ScanID,ids);
            t.verifyEqual(joined.AxisUnits,"nm");
            t.verifyError(@() assess(d,study(1:15,:)),'patworks:validation:ScanAlignment');
            other = study; other.ScanID(3) = "S99";
            t.verifyError(@() assess(d,other),'patworks:validation:ScanAlignment');
            duplicate = study; duplicate.ScanID(2) = duplicate.ScanID(1);
            t.verifyError(@() assess(X,duplicate),'patworks:validation:ScanID');
            t.verifyError(@() assess(X,study(1:15,:)),'patworks:validation:ScanAlignment');
            t.verifyError(@() assess(X,study,Axis=1:3),'patworks:validation:AxisMismatch');
            t.verifyError(@() assess(X,removevars(study,"Material")),'patworks:validation:Material');
        end

        function exclusionsAreTraced(t)
            [X,study] = nestedStudy();
            X(3,2) = NaN;
            study.ExclusionReason = strings(16,1);
            study.ExclusionReason(5) = "probe fouled";
            study.Preparation = string(study.Preparation);
            study.Preparation(7) = missing;
            rr = assess(X,study,NumSimulations=0);
            t.verifyEqual(rr.Exclusions.OriginalRow,[3;5;7]);
            t.verifyEqual(rr.Exclusions.Reason,["non-finite spectral values";"probe fouled";"missing Preparation ID"]);
            t.verifyEqual(height(rr.Observations),13);
            t.verifyEqual(rr.Design.Counts.Scans,13);
        end

        function conditionContrastsKeepTheirSign(t)
            % Moving: scan effect +-2 instead of +-1, so the scan mean
            % square is 8 instead of 2. The two scans of a preparation are
            % -2 and +2, so the preparation means (mean square 16) do not
            % change, and the method of moments gives s2_prep = (16 - 8)/2
            % = 4 instead of (16 - 2)/2 = 7: a deterministic, perfectly
            % balanced scan effect is not the random effect the ANOVA
            % expects. Day and lab are unchanged. A second material
            % shifted by 100 changes no component.
            [X,study] = nestedStudy();
            [scan,~,~,~] = ndgrid([-1;1],[-1;1],[-1;1],[-1;1]);
            moving = X+[scan(:),2*scan(:)];
            study.Condition = repmat("static",16,1);
            other = study; other.Condition(:) = "moving";
            other.Preparation = other.Preparation+100;
            shifted = other; shifted.Material(:) = 2;
            shifted.Preparation = shifted.Preparation+100;
            stacked = [X;moving;moving+100];
            rr = assess(stacked,[study;other;shifted],NumSimulations=0);
            m = rr.Components(rr.Components.Condition=="moving",:);
            t.verifyEqual(m.Variance(:,1),[8;4;28;112],AbsTol=1e-9);
            c = rr.Contrasts;
            t.verifyEqual(c.Baseline(1),"static");
            t.verifyEqual(c.Materials,ones(4,1));
            t.verifyEqual(c.UnmatchedMaterials,ones(4,1));
            t.verifyEqual(c.SignedDifference(:,1),[6;-3;0;0],AbsTol=1e-9);
            % Channel 2 = 2*channel 1 + 7: scan coefficient 2 (static) and 4
            % (moving); scan mean squares 8 and 32, preparation mean square
            % 64, so preparation 28 and 16.
            t.verifyEqual(c.SignedDifference(:,2),[24;-12;0;0],AbsTol=1e-9);
            reverse = assess(stacked,[study;other;shifted],BaselineCondition="moving",NumSimulations=0);
            t.verifyEqual(reverse.Contrasts.SignedDifference(:,1),[-6;3;0;0],AbsTol=1e-9);
            t.verifyError(@() assess(stacked,[study;other;shifted],BaselineCondition="dynamic"), ...
                'patworks:validation:Condition');
        end

        function planningReducesOnlyTheScanTerm(t)
            [X,study] = nestedStudy();
            rr = assess(X,study,Model=[1;0],ScansPerResult=[1 2 4 8 16], ...
                PreparationsPerResult=[1 2],TargetSD=2.5,Cost=[10 1],NumSimulations=0);
            plan = rr.Planning(rr.Planning.Preparations==1,:);
            t.verifyEqual(plan.SD.^2,7+2./[1;2;4;8;16],AbsTol=1e-9);
            t.verifyEqual(plan.FloorSD,repmat(sqrt(7),5,1),AbsTol=1e-9);
            t.verifyEqual(plan.ScanShare(1),2/9,AbsTol=1e-12);
            t.verifyEqual(plan.Cost,10+[1;2;4;8;16]);
            two = rr.Planning(rr.Planning.Preparations==2,:);
            t.verifyEqual(two.SD.^2,3.5+1./[1;2;4;8;16],AbsTol=1e-9);
            advice = rr.Recommendation;
            t.verifyTrue(isnan(advice.FirstScansMeetingTarget));
            t.verifyEqual(advice.RequiredScans,Inf);
            t.verifyEqual(advice.SuggestedDesign,"2 preparation(s) x 1 scan(s)");
            t.verifyEqual(advice.SuggestedBasis,"lowest cost");
            t.verifyEqual(advice.OptimalScansPerPreparation,sqrt(20/7),AbsTol=1e-9);
            t.verifyTrue(contains(advice.Decision,"Average preparations"));
            % A reachable target: four tested scans, three required.
            rr = assess(X,study,Model=[1;0],ScansPerResult=[1 2 4 8],TargetSD=2.8,NumSimulations=0);
            t.verifyEqual(rr.Recommendation.FirstScansMeetingTarget,4);
            t.verifyEqual(rr.Recommendation.RequiredScans,3);
            t.verifyTrue(startsWith(rr.Recommendation.Decision,"More scans help"));
            % Below every tested floor.
            rr = assess(X,study,Model=[1;0],TargetSD=1,NumSimulations=0);
            t.verifyTrue(contains(rr.Recommendation.Decision,"below the floor"));
            t.verifyEqual(rr.Recommendation.SuggestedDesign,"");
        end

        function spectraOnlyPlanOnTheChannelMean(t)
            [X,study] = nestedStudy();
            rr = assess(X,study,NumSimulations=0);
            t.verifyEqual(rr.Response.Components,table());
            t.verifyEqual(rr.Planning.Quantity(1),"RMS over channels");
            t.verifyEqual(rr.Planning.SD(1),sqrt(mean([9 36])),AbsTol=1e-9);
            t.verifyTrue(all(isnan(rr.Planning.Lower)));
            prec = rr.Precision(rr.Precision.Scope=="repeatability" & rr.Precision.Scans==1,:);
            t.verifyEqual(prec.RMSSD,sqrt(mean([9 36])),AbsTol=1e-9);
            t.verifyEqual(rr.Components.Share,[2;7;28;112]/149,AbsTol=1e-12);
        end

        function wideSpectraMatchTheScalarEstimate(t)
            [X,study] = nestedStudy();
            p = 3000;
            scale = 1+(0:p-1)/p;
            wide = X(:,1)*scale;
            tic; rr = assess(wide,study,NumSimulations=0); elapsed = toc;
            t.verifyEqual(rr.Components.Variance,[2;7;28;112]*scale.^2,RelTol=1e-9);
            t.verifyLessThan(elapsed,30);
            t.verifyEqual(size(rr.Precision.SD,2),p);
        end

        function nonlinearPipelinePredictsEveryScan(t)
            s = RandStream('mt19937ar','Seed',11);
            axis = linspace(1100,2400,60);
            band = exp(-((axis-1700)/90).^2);
            back = exp(-((axis-2100)/200).^2);
            calY = linspace(5,15,30)';
            calX = (calY*band+(20-calY)*back).*(1+.05*randn(s,30,1))+.002*randn(s,30,60);
            calibration = patworks.SpectralData(calX,Axis=axis,AxisUnits="nm",Y=calY);
            model = fit(patworks.Pipeline({patworks.preprocessing.SNV(), ...
                patworks.regression.PLS(NumComponents=2)}),calibration);
            [~,study] = nestedStudy();
            level = 8+study.Preparation/4;
            X = (level*band+(20-level)*back).*(1+.03*randn(s,16,1))+.004*randn(s,16,60);
            d = patworks.SpectralData(X,Axis=axis,AxisUnits="nm");
            rr = assess(d,study,Model=model,ResponseNames="API",ResponseUnits="% w/w",NumSimulations=0);
            predicted = double(predict(model,d));
            t.verifyEqual(rr.Observations.Prediction,predicted,AbsTol=1e-12);
            scalar = table(predicted,study.Material,study.Preparation,study.Day,study.Lab, ...
                VariableNames=["Result","Level","Preparation","Day","Lab"]);
            a = patworks.validation.assessMethodPerformance(scalar,NumSimulations=0);
            t.verifyEqual(rr.Response.Components.Variance,a.Components.Variance,AbsTol=1e-10);
            t.verifyEqual(rr.Response.Components.Response(1),"API");
            t.verifyEqual(rr.Options.Model,"patworks.Pipeline");
        end

        function deterministicAndPortable(t)
            [X,study] = nestedStudy();
            X(:,1) = X(:,1)+.1*sin(1:16)';
            before = rng;
            a = assess(X,study,Model=[1;1],NumSimulations=40,Seed=3);
            b = assess(X,study,Model=[1;1],NumSimulations=40,Seed=3);
            t.verifyEqual(rng,before);
            t.verifyEqual(a.Response.Precision,b.Response.Precision);
            file = fullfile(t.applyFixture(matlab.unittest.fixtures.TemporaryFolderFixture).Folder,'rr.mat');
            save(file,'a');
            loaded = load(file);
            t.verifyEqual(loaded.a,a);
            t.verifyEqual(a.Version,patworks.version);
        end

        function invalidSettingsAreRejected(t)
            [X,study] = nestedStudy();
            t.verifyError(@() assess(X,study,NumSimulations=1),'patworks:validation:Simulations');
            t.verifyError(@() assess(X,study,TargetSD=-1),'patworks:validation:Limit');
            t.verifyError(@() assess(X,study,Cost=[1 NaN]),'patworks:validation:Cost');
            t.verifyError(@() assess(X,study,Model=ones(3,1)),'patworks:validation:Model');
            t.verifyError(@() assess(X,study,Model=ones(2,2),ResponseNames="a"),'patworks:validation:Model');
            t.verifyError(@() assess(X,study,Model=struct('a',1)),'patworks:validation:Model');
            t.verifyError(@() assess(X),'patworks:validation:Input');
            t.verifyError(@() assess({X},study),'patworks:validation:Input');
            t.verifyError(@() assess(X,study,ColumnMap=struct('Unknown',"Lab")),'patworks:validation:Mapping');
            bad = study; bad.ExclusionReason = repmat("bad",16,1);
            t.verifyError(@() assess(X,bad),'patworks:validation:NoScans');
        end

        function columnMapRenamesStudyHeadings(t)
            [X,study] = nestedStudy();
            renamed = renamevars(study,["Material","Preparation"],["Blend","Cup"]);
            rr = assess(X,renamed,ColumnMap=struct('Material',"Blend",'Preparation',"Cup"),NumSimulations=0);
            t.verifyEqual(rr.Components.Variance(:,1),[2;7;28;112],AbsTol=1e-9);
        end

        function plotShowsSourcesPlanningAndContrast(t)
            [X,study] = nestedStudy();
            study.Condition = repmat("static",16,1);
            other = study; other.Condition(:) = "moving";
            rr = assess([X;X*1.5],[study;other],Model=[1;0],TargetSD=3,NumSimulations=20);
            f = patworks.validation.plotSpectralPrecision(rr,Condition="moving",Visible="off");
            t.addTeardown(@() close(f));
            t.verifyEqual(numel(findall(f,'Type','axes')),3);
            g = patworks.validation.plotSpectralPrecision(rr,Visible="off");
            t.addTeardown(@() close(g));
            t.verifyEqual(numel(findall(g,'Type','axes')),3);
            t.verifyError(@() patworks.validation.plotSpectralPrecision(struct('a',1),Visible="off"), ...
                'patworks:validation:PrecisionResult');
            t.verifyError(@() patworks.validation.plotSpectralPrecision(rr,Condition="none",Visible="off"), ...
                'patworks:validation:Condition');
            single = assess(X,study(:,["Material","Preparation","Day","Lab"]),NumSimulations=0);
            h = patworks.validation.plotSpectralPrecision(single,Visible="off");
            t.addTeardown(@() close(h));
            t.verifyEqual(numel(findall(h,'Type','axes')),2);
        end

        function byMaterialRecoversEachMaterial(t)
            % Material 2 is 50 + 3*(material 1 - 50), so its components are
            % 9*[2 7 28 112] = [18 63 252 1008]. Both share the day and lab
            % IDs and have the same pair counts per pattern, and the
            % balanced layout is exactly determined, so the pooled
            % components are the averages [10 35 140 560].
            [X,study] = twoMaterialStudy();
            pooled = assess(X,study,Model=[1;0],NumSimulations=40);
            rr = assess(X,study,Model=[1;0],NumSimulations=40,ByMaterial=true);
            v = [2;7;28;112];
            t.verifyEqual(rr.Components.Variance(:,1),[10;35;140;560],AbsTol=1e-8);
            t.verifyEqual(rr.Components,pooled.Components);
            t.verifyEqual(rr.Precision,pooled.Precision);
            t.verifyEqual(rr.Response,pooled.Response);
            t.verifyEqual(rr.Planning,pooled.Planning);
            t.verifyEqual(pooled.ByMaterial.Components,table());
            by = rr.ByMaterial.Components;
            t.verifyEqual(by.Material',[repmat("1",1,4),repmat("2",1,4)]);
            t.verifyEqual(by.Source',repmat(["Scan","Preparation","Day","Lab"],1,2));
            t.verifyEqual(by.Variance(1:4,1),v,AbsTol=1e-9);
            t.verifyEqual(by.Variance(5:8,1),9*v,AbsTol=1e-8);
            t.verifyEqual(by.Variance(5:8,2),36*v,AbsTol=1e-7);
            prec = rr.ByMaterial.Precision;
            rep = prec(prec.Scope=="repeatability" & prec.Scans==1,:);
            t.verifyEqual(rep.Material,["1";"2"]);
            t.verifyEqual(rep.SD(:,1),sqrt([9;81]),AbsTol=1e-9);
            resp = rr.ByMaterial.Response.Components;
            t.verifyEqual(resp.Variance,[v;9*v],AbsTol=1e-8);
            t.verifyEqual(resp.Material(1),"1");
            h = rr.ByMaterial.Homogeneity;
            t.verifyEqual(height(h),8);
            t.verifyEqual(h.Ratio,repmat(9,8,1),RelTol=1e-9);
            t.verifyEqual(h.LargestMaterial,repmat("2",8,1));
            t.verifyEqual(h.SmallestMaterial,repmat("1",8,1));
            t.verifyEqual(h.MedianChannelRatio(1:4),repmat(9,4,1),RelTol=1e-9);
            t.verifyTrue(all(isnan(h.MedianChannelRatio(5:8))));
            t.verifyEqual(h.Check(1:4),repmat("not tested",4,1));
            t.verifyTrue(all(ismember(h.Check(5:8),["consistent","different"])));
            % Without intervals the response check is not made.
            plain = assess(X,study,Model=[1;0],NumSimulations=0,ByMaterial=true);
            t.verifyEqual(plain.ByMaterial.Homogeneity.Check,repmat("not tested",8,1));
        end

        function spectralIntervalsContainTheEstimates(t)
            [X,study] = wideStudy(7);
            before = rng;
            rr = assess(X,study,NumSimulations=50,Seed=5,SpectralIntervals=true);
            t.verifyEqual(rng,before);
            c = rr.Components;
            t.verifyEqual(size(c.Lower),size(c.SD));
            bounded = isfinite(c.Lower);
            t.verifyTrue(any(bounded,'all'));
            t.verifyTrue(all(c.Lower(bounded)<=c.SD(bounded)+1e-12));
            t.verifyTrue(all(c.Upper(bounded)>=c.SD(bounded)-1e-12));
            t.verifyEqual(isfinite(c.Upper),bounded);
            prec = rr.Precision(rr.Precision.Estimable,:);
            bounded = isfinite(prec.Lower);
            t.verifyTrue(any(bounded,'all'));
            t.verifyTrue(all(prec.Lower(bounded)<=prec.SD(bounded)+1e-12));
            t.verifyTrue(all(prec.Upper(bounded)>=prec.SD(bounded)-1e-12));
            % Off by default and without draws: NaN, same layout.
            off = assess(X,study,NumSimulations=50,Seed=5);
            t.verifyTrue(all(isnan(off.Components.Lower),'all'));
            t.verifyEqual(off.Components.SD,c.SD);
            none = assess(X,study,NumSimulations=0,SpectralIntervals=true);
            t.verifyTrue(all(isnan(none.Precision.Upper),'all'));
        end

        function spectralIntervalsReproduceTheResponseBootstrap(t)
            % Model [1;0]: the response is channel 1, so the same seed gives
            % the same draws and the same intervals.
            [X,study] = wideStudy(3);
            rr = assess(X,study,Model=[1;0;0],ScansPerResult=[1 2],NumSimulations=60,Seed=9, ...
                SpectralIntervals=true);
            response = rr.Response.Components;
            t.verifyTrue(all(isfinite(response.Lower)));
            t.verifyEqual(rr.Components.Lower(:,1),response.Lower,AbsTol=1e-10);
            t.verifyEqual(rr.Components.Upper(:,1),response.Upper,AbsTol=1e-10);
            t.verifyEqual(rr.Precision.Lower(:,1),rr.Response.Precision.Lower,AbsTol=1e-10);
            t.verifyEqual(rr.Precision.Upper(:,1),rr.Response.Precision.Upper,AbsTol=1e-10);
            % and therefore assessMethodPerformance on channel 1.
            scalar = table(X(:,1),study.Material,study.Preparation,study.Day,study.Lab, ...
                VariableNames=["Result","Level","Preparation","Day","Lab"]);
            a = patworks.validation.assessMethodPerformance(scalar,NumSimulations=60,Seed=9);
            t.verifyEqual(rr.Components.Upper(:,1),a.Components.Upper,AbsTol=1e-8);
        end

        function spectralIntervalsDoNotDependOnTheBlockSize(t)
            % 16 scans, 8 masks, 4 sources, 16 scope rows and 40 draws:
            % 8*(6*16+2*8+4*4+2*16)*40 = 51200 bytes per channel, so 0.05 MB
            % (52429 bytes) gives one channel per block and 64 MB all seven.
            [X,study] = wideStudy(7);
            small = assess(X,study,NumSimulations=40,Seed=2,SpectralIntervals=true,MaxMemoryMB=0.05);
            large = assess(X,study,NumSimulations=40,Seed=2,SpectralIntervals=true,MaxMemoryMB=64);
            t.verifyEqual(small.Components.Lower,large.Components.Lower,AbsTol=1e-12,RelTol=1e-12);
            t.verifyEqual(small.Components.Upper,large.Components.Upper,AbsTol=1e-12,RelTol=1e-12);
            t.verifyEqual(small.Precision.Lower,large.Precision.Lower,AbsTol=1e-12,RelTol=1e-12);
            t.verifyEqual(small.Precision.Upper,large.Precision.Upper,AbsTol=1e-12,RelTol=1e-12);
            t.verifyTrue(any(isfinite(small.Components.Upper),'all'));
        end

        function reportWritesTablesAndRefusesAFullFolder(t)
            [X,study] = twoMaterialStudy();
            study.Condition = repmat("static",32,1);
            other = study; other.Condition(:) = "moving";
            other.Preparation = other.Preparation+1000;
            rr = assess([X;1.5*X],[study;other],Model=[1;0],NumSimulations=20,ByMaterial=true);
            root = t.applyFixture(matlab.unittest.fixtures.TemporaryFolderFixture).Folder;
            dest = fullfile(root,'precision');
            saved = patworks.validation.writeSpectralPrecisionReport(rr,dest);
            t.verifyTrue(isfile(saved.HTMLFile));
            expected = ["index.html","settings.json","assessment.mat","spectral-precision-1.png", ...
                "spectral-precision-2.png","design-counts.csv","design-sources.csv","exclusions.csv", ...
                "components.csv","precision.csv","sd-spectra.csv","planning.csv","recommendation.csv", ...
                "averaging-check.csv","contrasts.csv","response-components.csv","response-precision.csv", ...
                "response-averaging-check.csv","response-contrasts.csv","material-components.csv", ...
                "homogeneity.csv","material-response-components.csv"];
            for file = expected
                t.verifyTrue(isfile(fullfile(dest,file)),file);
            end
            t.verifyEqual(saved.Figures,["spectral-precision-1.png";"spectral-precision-2.png"]);
            spectra = readtable(fullfile(dest,'sd-spectra.csv'),TextType="string");
            t.verifyEqual(height(spectra),2*4*2);
            t.verifyTrue(contains(fileread(saved.HTMLFile),"Recommendation"));
            loaded = load(fullfile(dest,'assessment.mat'));
            t.verifyEqual(loaded.rr.Components,rr.Components);
            % Spectra only, without plots: no response tables, no figures.
            plain = assess(X,study,NumSimulations=0);
            quick = patworks.validation.writeSpectralPrecisionReport(plain,fullfile(root,'plain'),IncludePlots=false);
            t.verifyEmpty(quick.Figures);
            t.verifyFalse(isfile(fullfile(root,'plain','response-components.csv')));
            t.verifyTrue(isfile(fullfile(root,'plain','components.csv')));
            % A non-empty folder is refused and left as it was.
            note = fullfile(root,'note.txt');
            writelines("retained",note);
            t.verifyError(@() patworks.validation.writeSpectralPrecisionReport(rr,root), ...
                'patworks:validation:OutputExists');
            t.verifyTrue(isfile(note));
            t.verifyError(@() patworks.validation.writeSpectralPrecisionReport(struct('a',1),fullfile(root,'x')), ...
                'patworks:validation:PrecisionResult');
        end

        function aliasedScanAndPreparationDoNotPlanScans(t)
            % 2 materials x 6 preparations x 1 scan: every pair of scans of
            % a material differs in both scan and preparation (A = [1 1]),
            % so only their sum is estimable: the mean of the two sample
            % variances, (3.5 + 5.6)/2 = 4.55 (Python statistics.variance).
            effect = [-2;-1;0;1;2;3;3;-3;1;-1;2;-2];
            y = repelem([10;20],6)+effect;
            study = table(repelem(["A";"B"],6),"P"+(1:12)',VariableNames=["Material","Preparation"]);
            rr = assess([y,2*y],study,Model=[1;0],ScansPerResult=[1 2 4],TargetSD=1,NumSimulations=0);
            plan = rr.Planning;
            one = plan(plan.Preparations==1 & plan.Scans==1,:);
            t.verifyTrue(one.Estimable);
            t.verifyEqual(one.SD,sqrt(4.55),AbsTol=1e-12);
            t.verifyFalse(any(plan.Estimable(plan.Scans>1)));
            t.verifyTrue(all(isnan(plan.FloorSD)));
            t.verifyTrue(all(isnan(plan.ScanShare)));
            advice = rr.Recommendation;
            t.verifyTrue(isnan(advice.FloorSD));
            t.verifyTrue(isnan(advice.ScanShare));
            t.verifyTrue(isnan(advice.RequiredScans));
            t.verifyTrue(contains(advice.Decision,"rescans"));
            t.verifyTrue(contains(advice.Decision,"cannot be separated"));
            rep = rr.Response.Precision(rr.Response.Precision.Scope=="repeatability",:);
            t.verifyEqual(rep.Estimable,[true;false;false]);
            % The plot skips the missing floor.
            f = patworks.validation.plotSpectralPrecision(rr,Visible="off");
            t.addTeardown(@() close(f));
            t.verifyEqual(numel(findall(f,'Type','constantline')),1);
        end

        function reusedNestedLabelsAreRejected(t)
            [X,study] = nestedStudy();
            reused = study;
            reused.Preparation = mod(study.Preparation-1,2)+1;   % 1, 2 on every day
            t.verifyError(@() assess(X,reused,NumSimulations=0),'patworks:validation:NestedIdentity');
            days = study;
            days.Day = mod(study.Day-1,2)+1;                     % 1, 2 in every lab
            t.verifyError(@() assess(X,days,NumSimulations=0),'patworks:validation:NestedIdentity');
            % Preparation labels reused across materials are common and
            % accepted: they denote one preparation per material (counts and
            % intervals: reusedPreparationLabelsAreSeparatePreparations).
            % The days and labs are the same ones for both materials (other
            % days: preparationLabelsMayRepeatOnTheDaysOfOtherMaterials).
            twice = [study;study];
            twice.Material(17:32) = 60;
            rr = assess([X;X+10],twice,NumSimulations=0);
            t.verifyEqual(rr.Components.Variance(:,1),[2;7;28;112],AbsTol=1e-9);
            t.verifyEqual(rr.Design.Counts.Preparations,16);
            t.verifyEqual(rr.Design.Counts.Days,4);
            t.verifyEqual(rr.Design.Counts.Labs,2);
            % Compound IDs restore the closed form.
            fixed = reused;
            fixed.Preparation = "Day"+study.Day+"-"+reused.Preparation;
            rr = assess(X,fixed,NumSimulations=0);
            t.verifyEqual(rr.Components.Variance(:,1),[2;7;28;112],AbsTol=1e-9);
            % A preparation scanned on two instruments is a crossed design.
            crossed = study;
            crossed.Instrument = repmat(["I1";"I2"],8,1);
            rr = assess(X,crossed,NumSimulations=0);
            t.verifyEqual(rr.Components.Source',["Scan","Preparation","Day","Instrument","Lab"]);
            % The scalar estimator only warns, so its results are unchanged.
            scalar = table(X(:,1),study.Material,reused.Preparation,study.Day,study.Lab, ...
                VariableNames=["Result","Level","Preparation","Day","Lab"]);
            t.verifyWarning(@() patworks.validation.assessMethodPerformance(scalar,NumSimulations=0), ...
                'patworks:validation:NestedIdentity');
        end

        function reusedPreparationLabelsAreSeparatePreparations(t)
            % 5 materials x 3 preparations x 2 scans. Labels 1..3 in every
            % material describe the same 15 preparations as the labels
            % "P1-M1".."P3-M5", which sort in the same order and so get the
            % same draws: every estimate, interval and count must agree.
            % (Counted over the study, labels 1..3 were 3 preparations and
            % one simulated effect was shared by five of them.)
            [y,study] = reusedPreparationStudy();
            compound = study;
            compound.Preparation = "P"+study.Preparation+"-M"+study.Material;
            args = {'Model',[1;0],'NumSimulations',60,'Seed',4,'SpectralIntervals',true};
            a = assess([y,2*y+7],study,args{:});
            b = assess([y,2*y+7],compound,args{:});
            t.verifyEqual(a.Design.Counts.Preparations,15);
            t.verifyEqual(a.Design.Counts,b.Design.Counts);
            t.verifyEqual(a.Design.Sources,b.Design.Sources);
            t.verifyEqual(a.Components,b.Components);
            t.verifyEqual(a.Precision,b.Precision);
            t.verifyEqual(a.Response.Components,b.Response.Components);
            t.verifyEqual(a.Response.Precision,b.Response.Precision);
            t.verifyEqual(a.Planning,b.Planning);
            % The point estimates are the balanced ANOVA ones.
            cells = reshape(y,2,3,5);
            prepMeans = squeeze(mean(cells,1));                  % 3 x 5
            msScan = sum((cells-mean(cells,1)).^2,'all')/15;
            msPrep = 2*sum((prepMeans-mean(prepMeans,1)).^2,'all')/10;
            expected = [msScan;(msPrep-msScan)/2];
            t.verifyEqual(a.Response.Components.Variance,expected,RelTol=1e-10);
            t.verifyTrue(all(isfinite(a.Response.Components.Upper)));
            % The scalar estimator applies the same rule.
            scalar = table(y,study.Material,study.Preparation,VariableNames=["Result","Level","Preparation"]);
            s = patworks.validation.assessMethodPerformance(scalar,NumSimulations=60,Seed=4);
            t.verifyEqual(s.Components.Groups,[30;15]);
            t.verifyEqual(a.Response.Components.Lower,s.Components.Lower,AbsTol=1e-8);
            t.verifyEqual(a.Response.Components.Upper,s.Components.Upper,AbsTol=1e-8);
        end

        function preparationLabelsMayRepeatOnTheDaysOfOtherMaterials(t)
            % The balanced nested study at two materials, the second one on
            % its own days (5..8) and in its own labs (3, 4), with the same
            % preparation labels 1..8. Pairs stay within a material, so
            % each material and both together have the ANOVA components
            % 2, 7, 28 and 112 (MethodPerformanceTest).
            [X,study] = nestedStudy();
            other = study;
            other.Material(:) = 60;
            other.Day = study.Day+4;
            other.Lab = study.Lab+2;
            both = [study;other];
            rr = assess([X;X+10],both,NumSimulations=0);
            t.verifyEqual(rr.Components.Source',["Scan","Preparation","Day","Lab"]);
            t.verifyEqual(rr.Components.Variance(:,1),[2;7;28;112],AbsTol=1e-9);
            t.verifyEqual(rr.Design.Counts.Preparations,16);
            t.verifyEqual(rr.Design.Counts.Days,8);
            t.verifyEqual(rr.Design.Counts.Labs,4);
            % The same study with a unique label for each preparation, in
            % the same label order, has the same numbers and intervals.
            unique16 = both;
            unique16.Preparation = "P"+both.Preparation+"-M"+both.Material;
            args = {'Model',[1;0],'NumSimulations',40,'Seed',4};
            a = assess([X;X+10],both,args{:});
            b = assess([X;X+10],unique16,args{:});
            t.verifyEqual(a.Design.Counts,b.Design.Counts);
            t.verifyEqual(a.Components,b.Components);
            t.verifyEqual(a.Precision,b.Precision);
            t.verifyEqual(a.Response.Components,b.Response.Components);
            t.verifyEqual(a.Response.Precision,b.Response.Precision);
            % Within one material a label on two days, or in two labs, is
            % still an error, also when the other material is in order.
            merged = both;
            merged.Preparation(17:32) = mod(study.Preparation-1,2)+1;
            t.verifyError(@() assess([X;X+10],merged,NumSimulations=0), ...
                'patworks:validation:NestedIdentity');
            t.verifyError(@() assess([X;X+10],removevars(merged,"Day"),NumSimulations=0), ...
                'patworks:validation:NestedIdentity');
            % A day belongs to one lab in the whole study.
            sharedDays = both;
            sharedDays.Day(17:32) = study.Day;
            t.verifyError(@() assess([X;X+10],sharedDays,NumSimulations=0), ...
                'patworks:validation:NestedIdentity');
        end
    end
end

function rr = assess(X,varargin)
    rr = patworks.validation.assessSpectralPrecision(X,varargin{:});
end

function [X,study] = nestedStudy()
    % MethodPerformanceTest's balanced nested study: 2 scans x 2
    % preparations x 2 days x 2 labs; channel 2 = 2*channel 1 + 7.
    [scan,prep,day,lab] = ndgrid([-1;1],[-1;1],[-1;1],[-1;1]);
    y = 50+scan(:)+2*prep(:)+4*day(:)+8*lab(:);
    X = [y,2*y+7];
    study = table(repmat(50,16,1),findgroups(lab(:),day(:),prep(:)),findgroups(lab(:),day(:)), ...
        findgroups(lab(:)),VariableNames=["Material","Preparation","Day","Lab"]);
end

function [y,study] = reusedPreparationStudy()
    % 5 materials x 3 preparations x 2 scans with preparation labels 1..3
    % in every material; preparation variation well above scan variation.
    [scan,prep,material] = ndgrid(1:2,1:3,1:5);
    k = (1:30)';
    y = 10*material(:)+2*sin(2.1*ceil(k/2))+0.5*cos(1.3*k);
    study = table(material(:),prep(:),scan(:),VariableNames=["Material","Preparation","AcquisitionOrder"]);
end

function c = referenceCase(name)
    ref = jsondecode(fileread(fullfile(fileparts(mfilename('fullpath')), ...
        'fixtures','spectral_precision_reference.json')));
    cases = ref.Cases;
    if ~iscell(cases), cases = num2cell(cases); end
    for k = 1:numel(cases)
        if string(cases{k}.Name)==name
            c = cases{k};
            if iscell(c.Averaging), c.Averaging = [c.Averaging{:}]; end
            return
        end
    end
    error('SpectralPrecisionTest:Fixture','No reference case %s.',name);
end

function [X,study] = twoMaterialStudy()
    % nestedStudy twice: material 2 = 50 + 3*(material 1 - 50) with new
    % preparation IDs and the same day and lab IDs.
    [X1,study] = nestedStudy();
    X2 = [50+3*(X1(:,1)-50),2*(50+3*(X1(:,1)-50))+7];
    other = study;
    other.Material(:) = 2;
    other.Preparation = other.Preparation+100;
    study.Material = string(study.Material); other.Material = string(other.Material);
    study.Material(:) = "1"; other.Material(:) = "2";
    X = [X1;X2];
    study = [study;other];
end

function [X,study] = wideStudy(p)
    % nestedStudy channel 1 scaled per channel plus a deterministic
    % channel-specific disturbance, so channels differ in their components.
    [X,study] = nestedStudy();
    y = X(:,1);
    X = y*(1+(0:p-1)/p)+.4*sin((1:16)'*(1:p));
    X(:,1) = y;
end
