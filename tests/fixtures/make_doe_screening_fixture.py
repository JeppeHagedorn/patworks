"""Reference values for DOEModelTermsTest, DOEScreeningDesignsTest, DOEMixtureRegionTest and
DOEMaximinHypercubeTest. Run from the repository root (numpy only):
    python3 tests/fixtures/make_doe_screening_fixture.py [output.json]
Vertices and faces come from a different algorithm than the toolbox: every set of q-1 active bounds is solved
as a linear system, and faces are found by trying every subset of bounds."""
import itertools,json,sys
import numpy as np
# prime powers: q -> (p, r, reduction coefficients c with x^r = c0 + c1 x + ...)
FIELD = {9:(3,2,(2,0)), 25:(5,2,(2,0)), 27:(3,3,(1,1,0)), 49:(7,2,(6,0))}
def is_prime(q): return q>1 and all(q%d for d in range(2,int(q**.5)+1))
def jacobsthal(q):
    """Q(i,j) = chi(e_i - e_j); elements in base-p digit order, lowest digit first."""
    if is_prime(q): p,r,c = q,1,(0,)
    else: p,r,c = FIELD[q]
    E = np.array([[ (i//p**k)%p for k in range(r)] for i in range(q)])
    sq=set()
    for e in E[1:]:
        prod=[0]*(2*r-1)
        for a in range(r):
            for b in range(r): prod[a+b]+=int(e[a]*e[b])
        for d in range(2*r-2,r-1,-1):           # x^d = x^(d-r) * (c0 + c1 x + ..)
            for k in range(r): prod[d-r+k]+=prod[d]*c[k]
            prod[d]=0
        sq.add(sum((v%p)*p**k for k,v in enumerate(prod[:r])))
    assert len(sq)==(q-1)//2, q
    chi=np.array([0]+[1 if i in sq else -1 for i in range(1,q)])
    w=p**np.arange(r)
    return np.array([[chi[((E[i]-E[j])%p)@w] for j in range(q)] for i in range(q)])
ORDERS=[6,8,10,12,14,16,18,20,24,26,28,30,32,38,40,42,44,48,50]
def conference(m):
    if m in (16,40):
        S=conference(m//2); I=np.eye(m//2,dtype=int); return np.block([[S,S+I],[S-I,-S]])
    q=m-1; Q=jacobsthal(q); e=1 if q%4==1 else -1
    C=np.zeros((m,m),int); C[0,1:]=1; C[1:,0]=e; C[1:,1:]=Q
    return C
def dsd(k,fake=2):
    m=next(o for o in ORDERS if o>=k+fake); C=conference(m)[:,:k]
    D=np.empty((2*m+1,k),int); D[0:2*m:2]=C; D[1:2*m:2]=-C; D[-1]=0
    return D,m
PB=[8,12,16,20,24,28,32,36,40,44,48]
def pb(N):
    """N x (N-1), first rows as in the 1946 table for cyclic sizes; last row all -1."""
    if N==40:                   # doubling, the +1/-1 half column last: only it takes part in full aliasing
        H=pb(20); one=np.ones((20,1),int); return np.block([[H,H,one],[H,-H,-one]])
    v=N-1
    if N==28:
        Q=jacobsthal(27); X=Q+np.eye(27,dtype=int); return np.vstack([X,-np.ones(27,int)])
    g=np.empty(v,int)
    if is_prime(v):
        res={x*x%v for x in range(1,v)}; g[:]=[1 if j==0 or j in res else -1 for j in range(v)]
    else:                       # rows printed in the 1946 table (twin-prime cyclic difference sets)
        g[:]=[1 if ch=='+' else -1 for ch in {15:'++++-+-++--+---',35:'-+-+++---+++++-+++--+----+-+-++--+-'}[v]]
    X=np.array([np.roll(g,i) for i in range(v)]); return np.vstack([X,-np.ones(v,int)])
def dsd_categorical(k,cat,fake=2):
    """cat: 0-based indices of two-level factors. Greedy integer rule: the sign pair with the smallest squared inner products."""
    m=next(o for o in ORDERS if o>=k+fake); C=conference(m)[:,:k].copy(); t=np.zeros(k,int); done=[]
    for j in cat:
        best=None
        for s,c in ((1,1),(1,-1),(-1,1),(-1,-1)):
            v=C[:,j].copy(); v[j]=s
            loss=sum((2*int(v@C[:,i])+2*c*t[i])**2 for i in done)
            if best is None or loss<best[0]: best=(loss,s,c)
        C[j,j]=best[1]; t[j]=best[2]; done.append(j)
    D=np.empty((2*m+(2 if len(cat) else 1),k),int); D[0:2*m:2]=C; D[1:2*m:2]=-C; D[2*m]=t
    if len(cat): D[2*m+1]=-t
    return D,m
def d2min(L):
    D=((L[:,None]-L[None])**2).sum(-1); return D[np.triu_indices(len(L),1)].min()
P=16; TIE=1e-9
def p16(d,scale):
    y=scale/d; y=y*y; y=y*y; return y*y
def descend(L,cap=10**9,log=None):
    n,k=L.shape; L=L.astype(float); D=((L[:,None]-L[None])**2).sum(-1); np.fill_diagonal(D,np.inf); steps=0
    scale=D.min(); W=p16(D,scale)
    r=np.arange(n)
    while True:
        row=W.sum(1); order=np.argsort(-np.round(row/row.max()/TIE),kind='stable'); moved=False   # worst point first
        total=row.sum()/2
        for a in order:
            bg=(-np.inf,0,0)
            for c in range(k):
                x=L[:,c]; ea=(x-x[a])**2; E=(x[:,None]-x[None])**2      # E[b,j]
                newa=(D[a]-ea)[None,:]+E                                  # b,j : distance of a after taking x_b
                newb=(D-E)+ea[None,:]                                     # b,j : distance of b after taking x_a
                newa[r,r]=np.inf; newa[:,a]=np.inf; newb[r,r]=np.inf; newb[:,a]=np.inf
                S=p16(newa,scale).sum(1)+p16(newb,scale).sum(1)
                old=row[a]+row-2*W[a]; g=old-S; g[a]=-np.inf
                b=int(np.flatnonzero(g>=g.max()-TIE*total)[0])
                if g[b]>bg[0]+TIE*total: bg=(g[b],b,c)
            if steps<cap and bg[0]>TIE*total:
                _,b,c=bg; L[[a,b],c]=L[[b,a],c]; D=((L[:,None]-L[None])**2).sum(-1); np.fill_diagonal(D,np.inf)
                scale=D.min(); W=p16(D,scale); moved=True; steps+=1; (log.append(D.min()) if log is not None else None); break
        if not moved: return L.astype(int),steps
def brute(L,U,maxdim):
    L=np.array(L,float);U=np.array(U,float);q=len(L);V=[]
    cons=[(i,L[i]) for i in range(q)]+[(i,U[i]) for i in range(q)]
    for s in itertools.combinations(range(2*q),q-1):
        A=np.ones((q,q));b=np.ones(q);A[1:]=0
        for r,c in enumerate(s): A[r+1,cons[c][0]]=1;b[r+1]=cons[c][1]
        if abs(np.linalg.det(A))<1e-12: continue
        x=np.linalg.solve(A,b)
        if (x>=L-1e-9).all() and (x<=U+1e-9).all(): V.append(x)
    V=np.unique(np.round(V,10),axis=0)
    V=V[np.lexsort(tuple(-V[:,c] for c in reversed(range(q))))]
    T=np.c_[abs(V-L)<1e-8,abs(V-U)<1e-8]; F={}
    for r in range(1,q-1):
        for s in itertools.combinations(range(2*q),r):
            f=tuple(np.flatnonzero(T[:,s].all(1)))
            if len(f)>1: F[f]=np.linalg.matrix_rank(V[list(f)]-V[f[0]],tol=1e-8)
    top=np.linalg.matrix_rank(V-V[0],tol=1e-8);P=[V];D=[0]*len(V)
    for d in range(1,min(maxdim,top-1)+1):
        for f in sorted((k for k,v in F.items() if v==d),key=lambda t:tuple(0 if i in t else 1 for i in range(len(V)))): P.append(V[list(f)].mean(0)[None]);D.append(d)
    P.append(V.mean(0)[None]);D.append(top); return np.vstack(P),D
out=dict(Screening=[],Mixture=[],Hypercube=[])
for k,f,cat in ((6,0,[]),(6,2,[]),(7,2,[]),(9,0,[]),(14,2,[]),(26,2,[]),(6,0,[5]),(6,2,[1,4]),(8,2,[5,6,7])):
    D,m=dsd_categorical(k,cat,f)
    if not cat: assert (D==dsd(k,f)[0]).all()
    out['Screening'].append(dict(NumFactors=k,FakeFactors=f,Categorical=[int(i in cat) for i in range(k)],Order=m,Runs=D.tolist()))
for name,L,U in (('flare',[.40,.10,.10,.03],[.60,.50,.50,.08]),('tablet',[.05,.55,.10,.02,.005],[.15,.80,.30,.08,.015]),('blend',[.21,.13,.05],[.67,.52,.44]),
    ('simplex4',[0]*4,[1]*4),('lowerBounds',[.2,.1,.05],[1,1,1]),('degenerate',[0]*4,[.5]*4),('fiveParts',[.15]*5,[.25]*5),('invertedSimplex',[0]*3,[.5]*3),('dyadic',[1/512,0,0],[.7,1,1])):
    for d in sorted({0,1,2,len(L)-1}):
        P,D=brute(L,U,d)
        out['Mixture'].append(dict(Name=name,Bounds=np.c_[L,U].tolist(),MaxDimension=d,Points=np.round(P,12).tolist(),Dimension=list(map(int,D))))
for n,k,seed in ((6,2,1),(10,3,2),(20,4,3),(30,3,4)):
    S=np.argsort(np.random.RandomState(seed).random_sample((n,k)),0); E,s=descend(S,cap=10*n)
    out['Hypercube'].append(dict(NumRuns=n,NumFactors=k,Start=(S+1).tolist(),Result=(E+1).tolist(),Swaps=s,StartMinDistance2=int(d2min(S)),MinDistance2=int(d2min(E))))
out['ExhaustiveMaximin2']=dict(NumRuns=[4,5,6,7,8],MinDistance2=[max(d2min(np.c_[np.arange(n),np.array(q)]) for q in itertools.permutations(range(n))) for n in (4,5,6,7,8)])
json.dump(out,open(sys.argv[1] if len(sys.argv)>1 else __file__.replace('make_doe_screening_fixture.py','doe_screening_reference.json'),'w'),separators=(',',':'),default=int)
print([ (h['NumRuns'],h['NumFactors'],h['StartMinDistance2'],h['MinDistance2'],h['Swaps']) for h in out['Hypercube']],out['ExhaustiveMaximin2'],[(m['Name'],m['MaxDimension'],len(m['Points'])) for m in out['Mixture']])
