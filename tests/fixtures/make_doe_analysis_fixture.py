"""Reference values for DOEModelTermsTest, DOEAnalysisTest and DOEPowerTest. Run from the repository root:
    python3 tests/fixtures/make_doe_analysis_fixture.py [output.json]
Needs numpy, scipy, pandas and statsmodels (0.15.0 used), and doe_screening_reference.json in the same folder.
Nothing here comes from PATworks: coefficient tables, sums of squares and PRESS are from statsmodels, partial and
sequential sums from nested statsmodels fits, power from scipy.stats.ncf with the noncentrality obtained as a
difference of residual sums of squares of the true mean."""
import itertools,json,sys,numpy as np,pandas as pd,statsmodels.api as sm
from scipy import stats
from statsmodels.stats.outliers_influence import variance_inflation_factor,OLSInfluence
ssr=lambda X,y: float((y**2).sum()) if X.shape[1]==0 else float(sm.OLS(y,X).fit().ssr)
def case(name,X,groups,y,cells,constant=True,adjust=None,note=''):
    """X: columns in PATworks term order (treatment coding) ; groups: ordered {label: columns in ANOVA coding};
    adjust: {label: labels left out of the comparison model besides itself}"""
    y=np.asarray(y,float);n,q=X.shape;m=sm.OLS(y,X).fit();one=np.ones((n,1)) if constant else np.zeros((n,0))
    full=ssr(np.c_[one,np.hstack(list(groups.values()))],y);assert np.isclose(full,m.ssr) or n==q
    sat=n==q;r=dict(Name=name,Note=note,NumRuns=n,DFE=n-q,Coefficients=m.params.tolist())
    if not sat:
        ci=m.conf_int();r.update(StandardError=m.bse.tolist(),tStatistic=m.tvalues.tolist(),pValue=m.pvalues.tolist(),Lower=ci[:,0].tolist(),Upper=ci[:,1].tolist())
    r['VIF']=[None]+[float(variance_inflation_factor(X,i)) for i in range(1,q)] if constant else None
    rows=[];prev=one;mse=None if sat else m.ssr/(n-q)
    for g,Z in groups.items():
        rest=[v for k,v in groups.items() if k!=g and k not in (adjust or {}).get(g,[])]
        S=np.hstack([one]+rest);partial=ssr(S,y)-ssr(np.c_[S,Z],y);seq=ssr(prev,y)-ssr(np.c_[prev,Z],y);prev=np.c_[prev,Z];d=Z.shape[1]
        w=dict(Source=g,DF=d,Partial=partial,Sequential=seq)
        if not sat:
            for nm,s in (('Partial',partial),('Sequential',seq)): w[nm+'F']=s/d/mse;w[nm+'P']=float(stats.f.sf(s/d/mse,d,n-q))
        rows.append(w)
    r['Terms']=rows;sst=float(((y-(y.mean() if constant else 0))**2).sum());r.update(SSE=float(m.ssr),SST=sst,R2=float(m.rsquared),TotalDF=n-int(constant))
    if not sat:
        press=float((OLSInfluence(m).resid_press**2).sum());r.update(AdjustedR2=float(m.rsquared_adj),PRESS=press,PredictedR2=1-press/sst,ModelF=float(m.fvalue),ModelP=float(m.f_pvalue))
    c=pd.Categorical([str(tuple(v)) for v in np.asarray(cells)]);k=len(c.categories);pe=sum(((y[c.codes==i]-y[c.codes==i].mean())**2).sum() for i in range(k))
    r.update(PureErrorSS=float(pe),PureErrorDF=n-k,LackOfFitDF=k-q)
    if n>k and k>q: f=(m.ssr-pe)/(k-q)/(pe/(n-k));r.update(LackOfFitF=float(f),LackOfFitP=float(stats.f.sf(f,k-q,n-k)))
    return r
out=[]
# 1 Box & Behnken 1960, Table 6
txt='''--00 84.7 +-00 93.3 -+00 84.2 ++00 86.1 00-- 85.7 00+- 96.4 00-+ 88.1 00++ 81.8 0000 93.8 -00- 89.4 +00- 88.7 -00+ 77.8 +00+ 80.9 0--0 80.9 0+-0 79.8 0-+0 86.8 0++0 79.0 0000 87.3
0-0- 86.1 0+0- 87.9 0-0+ 85.1 0+0+ 76.4 -0-0 79.7 +0-0 92.5 -0+0 89.4 +0+0 86.9 0000 90.7'''.split()
R=np.array([[{'-':-1,'0':0,'+':1}[c] for c in s] for s in txt[::2]],float);y=np.array(txt[1::2],float)
G={f'X{i+1}':R[:,[i]] for i in range(4)};G.update({f'X{i+1}:X{j+1}':R[:,[i]]*R[:,[j]] for i,j in itertools.combinations(range(4),2)});G.update({f'X{i+1}^2':R[:,[i]]**2 for i in range(4)})
r=case('boxBehnken1960',np.c_[np.ones(27),np.hstack(list(G.values()))],G,y,R,note='published residual SS 126.71');r.update(Runs=R.tolist(),Response=y.tolist());out.append(r)
# 2 unbalanced dose x three catalysts, replicates, two responses
rs=np.random.RandomState(4);dose=np.array([1,1,2,3,3,1,2,2,3,1,1,2,3,3,2,1.]);cat=np.array([1]*5+[2]*4+[3]*7)
Y=[np.round(5+2*(dose-2)+np.array([0,1.5,-1])[cat-1]+.8*(dose-2)*(cat==3)+rs.randn(16)*.5,2),np.round(1-.3*(dose-2)+rs.randn(16)*.2,2)]
x=dose-2;I=np.c_[cat==2,cat==3]*1.;E=I-(cat==1)[:,None]
for k,yy in enumerate(Y):
    r=case(f'doseCatalyst{k+1}',np.c_[np.ones(16),x,I,x[:,None]*I],{'Dose':x[:,None],'Catalyst':E,'Dose:Catalyst':x[:,None]*E},yy,np.c_[dose,cat]);r.update(Dose=dose.tolist(),Catalyst=cat.tolist(),Response=yy.tolist());out.append(r)
# 3 McLean & Anderson 1966 flare data; Scheffe columns
P=np.array([[.4,.1,.47,.03],[.4,.1,.42,.08],[.6,.1,.27,.03],[.6,.1,.22,.08],[.4,.47,.1,.03],[.4,.42,.1,.08],[.6,.27,.1,.03],[.6,.22,.1,.08],[.5,.1,.345,.055],[.5,.345,.1,.055],[.4,.2725,.2725,.055],[.6,.1725,.1725,.055],[.5,.235,.235,.03],[.5,.21,.21,.08],[.5,.2225,.2225,.055]]);yf=np.array([75,180,195,300,145,230,220,350,220,260,190,310,260,410,425.])
pr=np.array([P[:,i]*P[:,j] for i,j in itertools.combinations(range(4),2)]).T;S1=ssr(P,yf);S2=ssr(np.c_[P,pr],yf);S0=float(((yf-yf.mean())**2).sum())
out.append(dict(Name='flare1966',Runs=P.tolist(),Response=yf.tolist(),MixtureSS=S0-S1,MixtureDF=3,Mixture2SS=S1-S2,Mixture2DF=6,SSE=S2,DFE=5,SST=S0,**{k+v:getattr(sm.OLS(yf,Z).fit(),a).tolist() for k,Z in (('ScheffeLinear',P),('ScheffeQuadratic',np.c_[P,pr])) for v,a in (('','params'),('SE','bse'))}))
# 4 no intercept, 5 saturated
R=np.array([[-1,-1],[1,-1],[-1,1],[1,1],[0,0],[0,0.]]);y=np.array([1,2.5,4,6,3,3.4]);r=case('noIntercept',R,{'A':R[:,[0]],'B':R[:,[1]]},y,R,constant=False);r.update(Runs=R.tolist(),Response=y.tolist());out.append(r)
R=R[:4];y=y[:4];ab=R[:,[0]]*R[:,[1]];r=case('saturated',np.c_[np.ones(4),R,ab],{'A':R[:,[0]],'B':R[:,[1]],'A:B':ab},y,R);r.update(Runs=R.tolist(),Response=y.tolist());out.append(r)
# 6 two fixed blocks (first six runs, other seven): sums of squares from nested fits that all contain the block column;
# pure error is the residual of settings + blocks (Gilmour and Trinca 2000), so repeats in different blocks count
R=np.array(list(itertools.product((-1,1),repeat=2))+[[0,0],[0,0],[-1,0],[1,0],[0,-1],[0,1],[0,0],[0,0],[1,1]],float);bl=np.array([1]*6+[2]*7)
y=np.array([8.18, 5.31, 11.51, 9.66, 9.68, 10.0, 7.7, 11.0, 12.61, 10.44, 10.95, 11.13, 10.9]);w=np.where(bl==1,1.,-1.)[:,None];one=np.ones((13,1))
G={'X1':R[:,[0]],'X2':R[:,[1]],'X1:X2':R[:,[0]]*R[:,[1]],'X1^2':R[:,[0]]**2,'X2^2':R[:,[1]]**2};A=np.c_[one,np.hstack(list(G.values()))];m=sm.OLS(y,np.c_[A,w]).fit();sst=float(((y-y.mean())**2).sum());sb=sst-ssr(np.c_[one,w],y);press=float((OLSInfluence(m).resid_press**2).sum())
key=[str(v) for v in R.tolist()];cells=np.array([[k==u for u in sorted(set(key))] for k in key],float);free=sm.OLS(y,np.c_[cells,w]).fit();pe=free.ssr
out.append(dict(Name='fixedBlocks',Runs=R.tolist(),Blocks=bl.tolist(),Response=y.tolist(),DFE=int(m.df_resid),BlockSS=sb,ModelSS=sst-sb-m.ssr,SSE=float(m.ssr),SST=sst,Coefficients=m.params[:6].tolist(),StandardError=m.bse[:6].tolist(),
 Terms=[dict(Source=g,DF=1,Partial=ssr(np.c_[one,w,np.hstack([v for k,v in G.items() if k!=g])],y)-m.ssr) for g in G],R2=float(1-m.ssr/(sst-sb)),PRESS=press,PredictedR2=1-press/(sst-sb),PureErrorSS=float(pe),PureErrorDF=int(free.df_resid),LackOfFitDF=int(m.df_resid-free.df_resid)))
# power
pw=[]
for d1 in (1,2,3,7):
    for d2 in (1,2,4,9,30,200):
        for lam in (0,.5,2,8,25,100):
            f=stats.f.isf(.05,d1,d2);pw.append([d1,d2,lam,.05,float(f),float(stats.ncf.sf(f,d1,d2,lam)) if lam else .05])
g=np.array([[a,c] for a in (-1,0,1) for c in (1,2,3)]*2,float);x=g[:,0];E=np.c_[g[:,1]==2,g[:,1]==3]*1.-(g[:,1]==1)[:,None]*1.;one=np.ones((18,1))
mu=(g[:,1]==1)*1.-(g[:,1]==2)*1.;lam=ssr(np.c_[one,x],mu)
plans=dict(factorialLinear=float(stats.ncf.sf(stats.f.isf(.05,1,5),1,5,8)),factorialInteractions=float(stats.ncf.sf(stats.f.isf(.05,1,4),1,4,8)),
 dsd17Linear=float(stats.ncf.sf(stats.f.isf(.05,1,10),1,10,14)),pb12Linear=float(stats.ncf.sf(stats.f.isf(.05,1,5),1,5,12)),catalystLambda=lam,catalyst=float(stats.ncf.sf(stats.f.isf(.05,2,12),2,12,lam)))
from scipy.optimize import brentq
plans['factorialLinearDetectable']=2*np.sqrt(brentq(lambda l:stats.ncf.sf(stats.f.isf(.05,1,5),1,5,l)-.8,1,60)/8)
# mixture terms: flare region, all 27 points of the vertex design; smallest lambda over the parts or pairs of parts, effect 2 SD
F=np.array(json.load(open(__file__.replace('make_doe_analysis_fixture.py','doe_screening_reference.json')))['Mixture'][2]['Points']);assert F.shape==(27,4)
ptp=np.ptp;lin=np.c_[np.ones(27),F[:,:3]];quad=np.c_[lin,np.array([F[:,i]*F[:,j] for i in range(3) for j in range(i,3)]).T];L=[]
for i,j in itertools.combinations(range(4),2): r=sm.OLS(F[:,i]*F[:,j],lin).fit().resid;L.append(ssr(lin,2*r/ptp(r))-ssr(quad,2*r/ptp(r)))
lb=[ssr(np.ones((27,1)),2*F[:,i]/ptp(F[:,i])) for i in range(4)]
t=np.repeat([-1.,1.],27);D=np.vstack([F,F]);base=np.c_[np.ones(54),t,D[:,:3]];full=np.c_[base,t[:,None]*D[:,:3]]
K=[ssr(base,2*t*(D[:,i]-(D[:,i].max()+D[:,i].min())/2)/ptp(D[:,i]))-ssr(full,2*t*(D[:,i]-(D[:,i].max()+D[:,i].min())/2)/ptp(D[:,i])) for i in range(4)]
pf=lambda d1,d2,l:float(stats.ncf.sf(stats.f.isf(.05,d1,d2),d1,d2,l))
plans.update(flareMixtureLambda=min(lb),flareMixture=pf(3,17,min(lb)),flareMixture2Lambda=min(L),flareMixture2=pf(6,17,min(L)),flareTemperatureMixtureLambda=min(K),flareTemperatureMixture=pf(3,46,min(K)))
json.dump(dict(Cases=out,NoncentralF=pw,Plans=plans),open(sys.argv[1] if len(sys.argv)>1 else __file__.replace('make_doe_analysis_fixture.py','doe_analysis_reference.json'),'w'),separators=(',',':'),default=float,allow_nan=False)
print(plans);print({r['Name']:(r['SSE'],r.get('PRESS'),r.get('LackOfFitF')) for r in out})
